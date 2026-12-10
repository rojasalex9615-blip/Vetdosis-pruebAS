// Server-side operational tool cycle.
//
// Covers the gateway's authorization -> prepare (draft) -> explicit
// confirmation -> re-authorization -> idempotent commit path. No network, no
// real Supabase and no payment provider: `authorize`, `readPatientRecord` and
// `commit` are injected. The only committable effect is the observational
// payment reference; there is no capture, reconcile or charge path.
//
// The confirmation is server-issued (HMAC + single-use nonce), so these tests
// also cover client fabrication, replay, concurrency and scope changes.
import test from "node:test";
import assert from "node:assert/strict";
import {
  canonicalJson,
  commitOperationalDraft,
  createOperationalConfirmation,
  createOperationalConfirmationStore,
  createOperationalReceiptStore,
  dispatchOperationalTool,
  operationalToolRegistry,
  payloadFingerprint,
  validatePaymentPrefill,
  verifyOperationalConfirmation,
} from "../functions/_shared/ai_operational_dispatch.mjs";
import { providerToolCalls } from "../functions/_shared/ai_providers.mjs";

const actor = "actor-synthetic";
const clinic = "clinic-synthetic";
const operation = "0123456789abcdef0123456789abcdef0123456789abcdef";
const now = 1_800_000_000_000;
const secret = "synthetic-confirmation-secret-0123456789abcdef";
const otherSecret = "another-confirmation-secret-fedcba9876543210";
const draft = Object.freeze({
  direction: "ingreso",
  method: "transferencia",
  amount: "250.00",
  provider: "Banco sintético",
  external_reference: "referencia-sintética",
  occurred_at: "2026-12-05T16:30:00-06:00",
  notes: "",
});
const allow = async () => true;
const deny = async () => false;

async function prepare({
  confirmations = createOperationalConfirmationStore(),
  ...overrides
} = {}) {
  const effect = await dispatchOperationalTool({
    call: { name: "payment.reference.prefill", arguments: draft },
    actorId: actor,
    clinicId: clinic,
    operationId: operation,
    authorize: allow,
    confirmations,
    confirmationSecret: secret,
    now,
    ...overrides,
  });
  return { effect, confirmations };
}

function commit(effect, confirmations, overrides = {}) {
  return commitOperationalDraft({
    confirmation: effect.confirmation,
    tool: "payment.reference.prefill",
    payload: effect.draft,
    actorId: actor,
    clinicId: clinic,
    operationId: operation,
    explicitlyConfirmed: true,
    authorize: allow,
    receipts: createOperationalReceiptStore(),
    confirmations,
    confirmationSecret: secret,
    commit: async () => "receipt-1",
    now,
    ...overrides,
  });
}

test("prepare returns a typed draft and a signed confirmation without writing", async () => {
  const { effect } = await prepare();
  assert.equal(effect.kind, "draft");
  assert.equal(effect.draft.provider, "Banco sintético");
  assert.equal(effect.draft.occurred_at, "2026-12-05T22:30:00.000Z");
  assert.equal(effect.confirmation.actorId, actor);
  assert.equal(effect.confirmation.clinicId, clinic);
  assert.equal(effect.confirmation.tool, "payment.reference.prefill");
  assert.equal(effect.confirmation.fingerprint, payloadFingerprint(effect.draft));
  assert.match(effect.confirmation.nonce, /^[a-f0-9]{48}$/);
  assert.match(effect.confirmation.signature, /^[a-f0-9]{64}$/);
  assert.notEqual(effect.confirmation.signature, "0".repeat(64));
});

test("prepare is denied before producing a draft", async () => {
  await assert.rejects(prepare({ authorize: deny }), /tool_denied/);
});

test("an async confirmation store is awaited on issue and consume", async () => {
  const issued = [];
  const consumed = [];
  const asyncStore = {
    async issue(confirmation) {
      await new Promise((resolve) => setTimeout(resolve, 1));
      issued.push(confirmation.nonce);
      return confirmation;
    },
    async consume(confirmation) {
      await new Promise((resolve) => setTimeout(resolve, 1));
      consumed.push(confirmation.nonce);
      return true;
    },
  };
  const { effect } = await prepare({ confirmations: asyncStore });
  assert.equal(issued.length, 1);
  const result = await commit(effect, asyncStore);
  assert.equal(result.status, "committed");
  assert.deepEqual(consumed, issued);
});

test("prepare refuses to issue a confirmation without a server secret", async () => {
  await assert.rejects(
    prepare({ confirmationSecret: "short" }),
    /confirmation_secret_required/,
  );
});

test("every prepare gets a fresh nonce", async () => {
  const { effect: first, confirmations } = await prepare();
  const { effect: second } = await prepare({ confirmations });
  assert.notEqual(first.confirmation.nonce, second.confirmation.nonce);
});

test("unknown and charge tools are rejected before dispatch", async () => {
  for (
    const name of [
      "payment.capture",
      "pay_report",
      "pay_reconcile",
      "arbitrary.sql",
    ]
  ) {
    await assert.rejects(
      dispatchOperationalTool({
        call: { name, arguments: draft },
        actorId: actor,
        clinicId: clinic,
        operationId: operation,
        authorize: allow,
        confirmations: createOperationalConfirmationStore(),
        confirmationSecret: secret,
        now,
      }),
      /unknown_operational_tool/,
    );
  }
  assert.equal(operationalToolRegistry["payment.capture"], undefined);
  assert.equal(operationalToolRegistry["pay_reconcile"], undefined);
});

test("provider adapters reject unknown tools and tampered fields before dispatch", () => {
  assert.throws(
    () =>
      providerToolCalls("openai", {
        output: [{ type: "function_call", name: "payment.capture", arguments: "{}" }],
      }),
    /unknown_operational_tool/,
  );
  assert.throws(
    () =>
      providerToolCalls("google", {
        candidates: [{
          content: {
            parts: [{
              functionCall: {
                name: "payment_reference_prefill",
                args: { ...draft, cvv: "123" },
              },
            }],
          },
        }],
      }),
    /invalid_operational_tool_arguments/,
  );
});

test("commit requires an explicit human confirmation", async () => {
  const { effect, confirmations } = await prepare();
  await assert.rejects(
    commit(effect, confirmations, { explicitlyConfirmed: false }),
    /confirmation_required/,
  );
  await assert.rejects(
    commit(effect, confirmations, { explicitlyConfirmed: undefined }),
    /confirmation_required/,
  );
});

test("confirmed:true alone is not a confirmation", async () => {
  const { effect, confirmations } = await prepare();
  await assert.rejects(
    commit(effect, confirmations, { confirmation: null }),
    /confirmation_missing/,
  );
});

test("commit rejects an altered payload", async () => {
  const { effect, confirmations } = await prepare();
  await assert.rejects(
    commit(effect, confirmations, { payload: { ...effect.draft, amount: "999.00" } }),
    /confirmation_payload_mismatch/,
  );
});

test("commit rejects a confirmation from another actor, clinic or operation", async () => {
  const { effect, confirmations } = await prepare();
  await assert.rejects(
    commit(effect, confirmations, { actorId: "other-actor" }),
    /confirmation_actor_mismatch/,
  );
  await assert.rejects(
    commit(effect, confirmations, { clinicId: "other-clinic" }),
    /confirmation_clinic_mismatch/,
  );
  await assert.rejects(
    commit(effect, confirmations, {
      operationId: "fedcba9876543210fedcba9876543210fedcba9876543210",
    }),
    /confirmation_operation_mismatch/,
  );
});

test("commit rejects a confirmation issued for another actor with a valid signature", async () => {
  const confirmations = createOperationalConfirmationStore();
  const confirmation = await createOperationalConfirmation({
    actorId: "other-actor",
    clinicId: clinic,
    operationId: operation,
    tool: "payment.reference.prefill",
    payload: draft,
    secret,
    now,
  });
  confirmations.issue(confirmation, now);
  await assert.rejects(
    commit({ draft, confirmation }, confirmations),
    /confirmation_actor_mismatch/,
  );
});

test("commit rejects an expired confirmation", async () => {
  const { effect, confirmations } = await prepare({ ttlMs: 1000 });
  await assert.rejects(
    commit(effect, confirmations, { now: now + 1001 }),
    /confirmation_expired/,
  );
});

test("commit denies when authorization is revoked after prepare", async () => {
  const { effect, confirmations } = await prepare();
  const authorize = async ({ phase }) => phase === "prepare";
  await assert.rejects(commit(effect, confirmations, { authorize }), /tool_denied/);
});

test("a confirmation fabricated by the client is rejected", async () => {
  const { effect, confirmations } = await prepare();
  const forged = { ...effect.confirmation, signature: "0".repeat(64) };
  await assert.rejects(
    commit({ draft: effect.draft, confirmation: forged }, confirmations),
    /confirmation_signature_invalid/,
  );
  const unsigned = { ...effect.confirmation, signature: undefined };
  await assert.rejects(
    commit({ draft: effect.draft, confirmation: unsigned }, confirmations),
    /confirmation_malformed/,
  );
});

test("a confirmation signed with another secret is rejected", async () => {
  const { effect, confirmations } = await prepare();
  const forged = await createOperationalConfirmation({
    actorId: actor,
    clinicId: clinic,
    operationId: operation,
    tool: "payment.reference.prefill",
    payload: effect.draft,
    secret: otherSecret,
    now,
    nonce: effect.confirmation.nonce,
  });
  await assert.rejects(
    commit({ draft: effect.draft, confirmation: forged }, confirmations),
    /confirmation_signature_invalid/,
  );
});

test("a tampered signed field invalidates the signature", async () => {
  const { effect, confirmations } = await prepare();
  const tampered = { ...effect.confirmation, expiresAt: now + 10_000_000 };
  await assert.rejects(
    commit({ draft: effect.draft, confirmation: tampered }, confirmations),
    /confirmation_signature_invalid/,
  );
});

test("the confirmation binds a SHA-256 payload hash", async () => {
  const { effect, confirmations } = await prepare();
  assert.match(effect.confirmation.payloadHash, /^[a-f0-9]{64}$/);
  const tampered = { ...effect.confirmation, payloadHash: "0".repeat(64) };
  await assert.rejects(
    commit({ draft: effect.draft, confirmation: tampered }, confirmations),
    /confirmation_payload_mismatch|confirmation_signature_invalid/,
  );
  const missing = { ...effect.confirmation, payloadHash: undefined };
  await assert.rejects(
    commit({ draft: effect.draft, confirmation: missing }, confirmations),
    /confirmation_malformed/,
  );
});

test("a valid signature for another payload is rejected", async () => {
  const { effect, confirmations } = await prepare();
  const otherDraft = { ...effect.draft, amount: "999.00" };
  const otherConfirmation = await createOperationalConfirmation({
    actorId: actor,
    clinicId: clinic,
    operationId: operation,
    tool: "payment.reference.prefill",
    payload: otherDraft,
    secret,
    now,
  });
  confirmations.issue(otherConfirmation, now);
  await assert.rejects(
    commit({ draft: effect.draft, confirmation: otherConfirmation }, confirmations),
    /confirmation_payload_mismatch|confirmation_signature_invalid/,
  );
});

test("a confirmation that the server never issued is rejected", async () => {
  const { effect } = await prepare();
  await assert.rejects(
    commit(effect, createOperationalConfirmationStore()),
    /confirmation_unknown/,
  );
});

test("a nonce cannot be replayed after a failed commit", async () => {
  const { effect, confirmations } = await prepare();
  const failing = async () => {
    throw new Error("rpc_failed");
  };
  await assert.rejects(
    commit(effect, confirmations, { commit: failing }),
    /rpc_failed/,
  );
  await assert.rejects(
    commit(effect, confirmations, { receipts: createOperationalReceiptStore() }),
    /confirmation_already_used/,
  );
});

test("a replayed confirmation returns the original receipt without a second write", async () => {
  const { effect, confirmations } = await prepare();
  const receipts = createOperationalReceiptStore();
  let calls = 0;
  const commitFn = async () => {
    calls++;
    return "receipt-1";
  };
  const first = await commit(effect, confirmations, { receipts, commit: commitFn });
  const replay = await commit(effect, confirmations, { receipts, commit: commitFn });
  assert.equal(first.status, "committed");
  assert.equal(replay.status, "committed");
  assert.equal(replay.result, "receipt-1");
  assert.equal(calls, 1);
});

test("concurrent commits with one confirmation produce a single effect", async () => {
  const { effect, confirmations } = await prepare();
  const receipts = createOperationalReceiptStore();
  let calls = 0;
  const commitFn = async () => {
    calls++;
    await new Promise((resolve) => setTimeout(resolve, 5));
    return "receipt-1";
  };
  const results = await Promise.allSettled([
    commit(effect, confirmations, { receipts, commit: commitFn }),
    commit(effect, confirmations, { receipts, commit: commitFn }),
  ]);
  const committed = results.filter(
    (result) => result.status === "fulfilled" && result.value.status === "committed",
  );
  assert.ok(committed.length >= 1);
  for (const result of results) {
    if (result.status === "rejected") {
      assert.match(
        result.reason.message,
        /confirmation_already_used|operation_in_progress/,
      );
    }
  }
  assert.equal(calls, 1);
});

test("concurrent commits consume the nonce atomically", async () => {
  const { effect, confirmations } = await prepare();
  let calls = 0;
  const commitFn = async () => {
    calls++;
    await new Promise((resolve) => setTimeout(resolve, 5));
    return "receipt-1";
  };
  // Independent idempotency ledgers: the nonce registry is the only shared
  // state, so this isolates the atomic consume.
  const results = await Promise.allSettled([
    commit(effect, confirmations, {
      receipts: createOperationalReceiptStore(),
      commit: commitFn,
    }),
    commit(effect, confirmations, {
      receipts: createOperationalReceiptStore(),
      commit: commitFn,
    }),
  ]);
  const fulfilled = results.filter((result) => result.status === "fulfilled");
  const rejected = results.filter((result) => result.status === "rejected");
  assert.equal(fulfilled.length, 1);
  assert.equal(rejected.length, 1);
  assert.match(rejected[0].reason.message, /confirmation_already_used/);
  assert.equal(calls, 1);
});

test("the confirmation store refuses a nonce bound to another payload", async () => {
  const confirmations = createOperationalConfirmationStore();
  const { effect } = await prepare({ confirmations });
  assert.throws(
    () =>
      confirmations.consume(
        { ...effect.confirmation, fingerprint: "deadbeefdeadbeef" },
        now,
      ),
    /confirmation_payload_mismatch/,
  );
  assert.equal(confirmations.consume(effect.confirmation, now), true);
  assert.throws(
    () => confirmations.consume(effect.confirmation, now),
    /confirmation_already_used/,
  );
});

test("the confirmation store expires and prunes issued nonces", async () => {
  const confirmations = createOperationalConfirmationStore();
  const { effect } = await prepare({ confirmations, ttlMs: 1000 });
  assert.equal(confirmations.size, 1);
  confirmations.prune(now + 1001);
  assert.equal(confirmations.size, 0);
  assert.throws(
    () => confirmations.consume(effect.confirmation, now + 1001),
    /confirmation_unknown/,
  );
});

test("repeating the same operation returns the original receipt once", async () => {
  const { effect, confirmations } = await prepare();
  const receipts = createOperationalReceiptStore();
  let calls = 0;
  const commitFn = async () => {
    calls++;
    return "receipt-1";
  };
  const first = await commit(effect, confirmations, { receipts, commit: commitFn });
  const second = await commit(effect, confirmations, { receipts, commit: commitFn });
  assert.equal(first.status, "committed");
  assert.equal(first.result, "receipt-1");
  assert.equal(second.status, "committed");
  assert.equal(second.result, "receipt-1");
  assert.equal(calls, 1);
});

test("the same operation with a different payload is rejected", async () => {
  const confirmations = createOperationalConfirmationStore();
  const { effect } = await prepare({ confirmations });
  const receipts = createOperationalReceiptStore();
  await commit(effect, confirmations, { receipts });
  const altered = validatePaymentPrefill({ ...draft, amount: "300.00" });
  const confirmation = await createOperationalConfirmation({
    actorId: actor,
    clinicId: clinic,
    operationId: operation,
    tool: "payment.reference.prefill",
    payload: altered,
    secret,
    now,
  });
  confirmations.issue(confirmation, now);
  await assert.rejects(
    commit(effect, confirmations, { receipts, confirmation, payload: altered }),
    /operation_id_conflict/,
  );
});

test("a commit timeout is pending, not duplicated, until the receipt resolves", async () => {
  const { effect, confirmations } = await prepare();
  const receipts = createOperationalReceiptStore();
  let calls = 0;
  const timeout = async () => {
    calls++;
    const error = new Error("commit_timeout");
    error.code = "commit_timeout";
    throw error;
  };
  const first = await commit(effect, confirmations, { receipts, commit: timeout });
  const second = await commit(effect, confirmations, { receipts, commit: timeout });
  assert.equal(first.status, "pending");
  assert.equal(second.status, "pending");
  assert.equal(calls, 1);
  receipts.complete(
    actor,
    clinic,
    operation,
    payloadFingerprint(effect.draft),
    "receipt-late",
  );
  const third = await commit(effect, confirmations, { receipts, commit: timeout });
  assert.equal(third.status, "committed");
  assert.equal(third.result, "receipt-late");
  assert.equal(calls, 1);
});

test("only the payment prefill tool is committable", async () => {
  for (
    const tool of [
      "patient.record.read",
      "payment.capture",
      "pay_report",
      "pay_reconcile",
    ]
  ) {
    await assert.rejects(
      commitOperationalDraft({
        confirmation: {},
        tool,
        payload: draft,
        actorId: actor,
        clinicId: clinic,
        operationId: operation,
        explicitlyConfirmed: true,
        authorize: allow,
        receipts: createOperationalReceiptStore(),
        confirmations: createOperationalConfirmationStore(),
        confirmationSecret: secret,
        commit: async () => "receipt",
        now,
      }),
      /tool_not_committable/,
    );
  }
});

test("card data, unknown fields and malformed amounts are rejected", () => {
  assert.throws(
    () => validatePaymentPrefill({ ...draft, cvv: "123" }),
    /invalid_payment_prefill/,
  );
  assert.throws(
    () => validatePaymentPrefill({ ...draft, notes: "4111 1111 1111 1111" }),
    /invalid_payment_prefill/,
  );
  assert.throws(
    () => validatePaymentPrefill({ ...draft, amount: "-5" }),
    /invalid_payment_prefill/,
  );
  assert.throws(
    () => validatePaymentPrefill({ ...draft, amount: 250 }),
    /invalid_payment_prefill/,
  );
  assert.throws(
    () => validatePaymentPrefill({ ...draft, occurred_at: "2026-12-05 16:30" }),
    /invalid_payment_prefill/,
  );
  assert.equal(
    validatePaymentPrefill({ ...draft, method: "efectivo", provider: "" }).provider,
    "caja",
  );
});

test("read tool returns a bounded read only after authorization", async () => {
  const readPatientRecord = async ({ arguments: args }) => ({
    id: args.patient_id,
    name: "Paciente sintético",
  });
  const call = {
    name: "patient.record.read",
    arguments: { patient_id: "patient-synthetic" },
  };
  const effect = await dispatchOperationalTool({
    call,
    actorId: actor,
    clinicId: clinic,
    operationId: operation,
    authorize: allow,
    readPatientRecord,
    now,
  });
  assert.equal(effect.kind, "read");
  assert.equal(effect.result.id, "patient-synthetic");
  await assert.rejects(
    dispatchOperationalTool({
      call,
      actorId: actor,
      clinicId: clinic,
      operationId: operation,
      authorize: deny,
      readPatientRecord,
      now,
    }),
    /tool_denied/,
  );
  await assert.rejects(
    dispatchOperationalTool({
      call: { name: "patient.record.read", arguments: { patient_id: " " } },
      actorId: actor,
      clinicId: clinic,
      operationId: operation,
      authorize: allow,
      readPatientRecord,
      now,
    }),
    /invalid_operational_call/,
  );
});

test("payload fingerprints are independent of key order", () => {
  assert.equal(
    canonicalJson({ b: 1, a: 2 }),
    canonicalJson({ a: 2, b: 1 }),
  );
  assert.equal(
    payloadFingerprint({ b: 1, a: 2 }),
    payloadFingerprint({ a: 2, b: 1 }),
  );
  assert.notEqual(
    payloadFingerprint({ a: 2, b: 1 }),
    payloadFingerprint({ a: 2, b: 2 }),
  );
});

test("verification accepts the exact issued confirmation", async () => {
  const { effect } = await prepare();
  assert.equal(
    await verifyOperationalConfirmation({
      confirmation: effect.confirmation,
      actorId: actor,
      clinicId: clinic,
      operationId: operation,
      tool: "payment.reference.prefill",
      payload: effect.draft,
      secret,
      now,
    }),
    true,
  );
  await assert.rejects(
    verifyOperationalConfirmation({
      confirmation: effect.confirmation,
      actorId: actor,
      clinicId: clinic,
      operationId: operation,
      tool: "payment.reference.prefill",
      payload: effect.draft,
      secret: "short",
      now,
    }),
    /confirmation_secret_required/,
  );
});
