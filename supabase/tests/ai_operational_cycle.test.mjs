// Server-side operational tool cycle.
//
// Covers the gateway's authorization -> prepare (draft) -> explicit
// confirmation -> re-authorization -> idempotent commit path. No network, no
// real Supabase and no payment provider: `authorize`, `readPatientRecord` and
// `commit` are injected. The only committable effect is the observational
// payment reference; there is no capture, reconcile or charge path.
import test from "node:test";
import assert from "node:assert/strict";
import {
  canonicalJson,
  commitOperationalDraft,
  createOperationalConfirmation,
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

async function prepare(overrides = {}) {
  return dispatchOperationalTool({
    call: { name: "payment.reference.prefill", arguments: draft },
    actorId: actor,
    clinicId: clinic,
    operationId: operation,
    authorize: allow,
    now,
    ...overrides,
  });
}

function commit(effect, overrides = {}) {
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
    commit: async () => "receipt-1",
    now,
    ...overrides,
  });
}

test("prepare returns a typed draft and confirmation without writing", async () => {
  const effect = await prepare();
  assert.equal(effect.kind, "draft");
  assert.equal(effect.draft.provider, "Banco sintético");
  assert.equal(effect.draft.occurred_at, "2026-12-05T22:30:00.000Z");
  assert.equal(effect.confirmation.actorId, actor);
  assert.equal(effect.confirmation.clinicId, clinic);
  assert.equal(effect.confirmation.tool, "payment.reference.prefill");
  assert.equal(effect.confirmation.fingerprint, payloadFingerprint(effect.draft));
});

test("prepare is denied before producing a draft", async () => {
  await assert.rejects(prepare({ authorize: deny }), /tool_denied/);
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
  const effect = await prepare();
  await assert.rejects(
    commit(effect, { explicitlyConfirmed: false }),
    /confirmation_required/,
  );
  await assert.rejects(
    commit(effect, { explicitlyConfirmed: undefined }),
    /confirmation_required/,
  );
});

test("commit rejects an altered payload", async () => {
  const effect = await prepare();
  await assert.rejects(
    commit(effect, { payload: { ...effect.draft, amount: "999.00" } }),
    /confirmation_payload_mismatch/,
  );
});

test("commit rejects a confirmation from another actor, clinic or operation", async () => {
  const effect = await prepare();
  await assert.rejects(
    commit(effect, { actorId: "other-actor" }),
    /confirmation_actor_mismatch/,
  );
  await assert.rejects(
    commit(effect, { clinicId: "other-clinic" }),
    /confirmation_clinic_mismatch/,
  );
  await assert.rejects(
    commit(effect, { operationId: "fedcba9876543210fedcba9876543210fedcba9876543210" }),
    /confirmation_operation_mismatch/,
  );
});

test("commit rejects an expired confirmation", async () => {
  const effect = await prepare({ ttlMs: 1000 });
  await assert.rejects(
    commit(effect, { now: now + 1001 }),
    /confirmation_expired/,
  );
});

test("commit denies when authorization is revoked after prepare", async () => {
  const effect = await prepare();
  const authorize = async ({ phase }) => phase === "prepare";
  await assert.rejects(commit(effect, { authorize }), /tool_denied/);
});

test("repeating the same operation returns the original receipt once", async () => {
  const effect = await prepare();
  const receipts = createOperationalReceiptStore();
  let calls = 0;
  const commitFn = async () => {
    calls++;
    return "receipt-1";
  };
  const first = await commit(effect, { receipts, commit: commitFn });
  const second = await commit(effect, { receipts, commit: commitFn });
  assert.equal(first.status, "committed");
  assert.equal(first.result, "receipt-1");
  assert.equal(second.status, "committed");
  assert.equal(second.result, "receipt-1");
  assert.equal(calls, 1);
});

test("the same operation with a different payload is rejected", async () => {
  const effect = await prepare();
  const receipts = createOperationalReceiptStore();
  await commit(effect, { receipts });
  const altered = validatePaymentPrefill({ ...draft, amount: "300.00" });
  const confirmation = createOperationalConfirmation({
    actorId: actor,
    clinicId: clinic,
    operationId: operation,
    tool: "payment.reference.prefill",
    payload: altered,
    now,
  });
  await assert.rejects(
    commit(effect, { receipts, confirmation, payload: altered }),
    /operation_id_conflict/,
  );
});

test("a commit timeout is pending, not duplicated, until the receipt resolves", async () => {
  const effect = await prepare();
  const receipts = createOperationalReceiptStore();
  let calls = 0;
  const timeout = async () => {
    calls++;
    const error = new Error("commit_timeout");
    error.code = "commit_timeout";
    throw error;
  };
  const first = await commit(effect, { receipts, commit: timeout });
  const second = await commit(effect, { receipts, commit: timeout });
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
  const third = await commit(effect, { receipts, commit: timeout });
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
  const effect = await prepare();
  assert.equal(
    verifyOperationalConfirmation({
      confirmation: effect.confirmation,
      actorId: actor,
      clinicId: clinic,
      operationId: operation,
      tool: "payment.reference.prefill",
      payload: effect.draft,
      now,
    }),
    true,
  );
});
