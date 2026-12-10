// Server-side operational tool cycle for the AI gateway.
//
// This module is the executable half of the closed contract in
// ai_providers.mjs: it authorizes a tool call, separates a proposal (draft)
// from its effect, binds an explicit human confirmation to actor/clinic/
// operation/payload/expiry, re-checks authorization at commit time and keeps
// an idempotency ledger so a retry cannot duplicate a receipt.
//
// The confirmation is server-issued: it carries a random single-use nonce and
// an HMAC-SHA256 signature computed with a secret that never leaves the
// gateway. The client cannot build an acceptable confirmation on its own and
// the nonce is consumed atomically at commit, so a replay is refused. The
// signature only proves the server issued that exact binding; it does not
// prove a human looked at the screen, so the UI still asks for the explicit
// confirmation and `pay_report` still enforces the financial permission.
//
// It is pure: the caller injects `authorize`, `readPatientRecord` and `commit`.
// The gateway wires them to the session, the patient repository and the
// existing authorized RPCs. There is no charge path here: the only committable
// tool is `payment.reference.prefill`, which maps to the observational
// `pay_report` ledger. `payment.capture`, `pay_reconcile`, sales, prescriptions
// and permission changes are not dispatchable.

export const operationalToolRegistry = Object.freeze({
  "patient.record.read": Object.freeze({
    providerName: "patient_record_read",
    toolClass: "read",
    capability: "patient.read",
  }),
  "payment.reference.prefill": Object.freeze({
    providerName: "payment_reference_prefill",
    toolClass: "prepare",
    capability: "payments.report",
  }),
});

const paymentFields = Object.freeze([
  "direction",
  "method",
  "amount",
  "provider",
  "external_reference",
  "occurred_at",
  "notes",
]);
const paymentRequired = Object.freeze([
  "direction",
  "method",
  "amount",
  "provider",
  "occurred_at",
]);
const cardPattern = /(?<!\d)(?:\d[ -]?){12,19}(?!\d)/;
const securityCodePattern = /\b(?:cvv|cvc|código de seguridad)\b/i;

// Deterministic JSON: object keys are sorted at every depth so a fingerprint
// does not depend on insertion order.
export function canonicalJson(value) {
  const canonical = (item) => {
    if (Array.isArray(item)) return item.map(canonical);
    if (item && typeof item === "object") {
      return Object.fromEntries(
        Object.keys(item).sort().map((key) => [key, canonical(item[key])]),
      );
    }
    return item;
  };
  return JSON.stringify(canonical(value ?? {}));
}

// Stable 64-bit FNV-1a fingerprint. Not a cryptographic signature; it binds a
// payload to a confirmation so an altered payload is rejected.
export function payloadFingerprint(payload) {
  const bytes = new TextEncoder().encode(canonicalJson(payload));
  let hash = 0xcbf29ce484222325n;
  const prime = 0x100000001b3n;
  for (const byte of bytes) {
    hash ^= BigInt(byte);
    hash = (hash * prime) & 0xffffffffffffffffn;
  }
  return hash.toString(16).padStart(16, "0");
}

// Mirrors the client-side parsePaymentPrefill: allowlist, positive decimal
// amount, timezone-bearing date and no full card data. Returns a normalized,
// frozen draft or throws `invalid_payment_prefill`.
export function validatePaymentPrefill(payload) {
  if (!payload || typeof payload !== "object" || Array.isArray(payload)) {
    throw new Error("invalid_payment_prefill");
  }
  const keys = Object.keys(payload);
  if (
    keys.some((key) => !paymentFields.includes(key)) ||
    paymentRequired.some((key) => !Object.hasOwn(payload, key))
  ) {
    throw new Error("invalid_payment_prefill");
  }
  if (keys.some((key) => typeof payload[key] !== "string")) {
    throw new Error("invalid_payment_prefill");
  }
  const direction = payload.direction.trim();
  const method = payload.method.trim();
  if (!["ingreso", "egreso"].includes(direction)) {
    throw new Error("invalid_payment_prefill");
  }
  if (!["efectivo", "transferencia", "tarjeta"].includes(method)) {
    throw new Error("invalid_payment_prefill");
  }
  const amount = payload.amount.trim();
  if (!/^\d{1,15}(?:\.\d{1,2})?$/.test(amount) || Number(amount) <= 0) {
    throw new Error("invalid_payment_prefill");
  }
  const provider = method === "efectivo"
    ? "caja"
    : (payload.provider ?? "").trim();
  if (!provider || provider.length > 120) throw new Error("invalid_payment_prefill");
  const externalReference = (payload.external_reference ?? "").trim();
  if (externalReference.length > 240) throw new Error("invalid_payment_prefill");
  if (method !== "efectivo" && externalReference.length < 1) {
    throw new Error("invalid_payment_prefill");
  }
  const occurredAt = (payload.occurred_at ?? "").trim();
  const instant = Date.parse(occurredAt);
  if (
    !/^\d{4}-\d{2}-\d{2}T/.test(occurredAt) ||
    !/(?:Z|[+-]\d{2}:\d{2})$/.test(occurredAt) ||
    Number.isNaN(instant)
  ) {
    throw new Error("invalid_payment_prefill");
  }
  const notes = (payload.notes ?? "").trim();
  if (notes.length > 1000) throw new Error("invalid_payment_prefill");
  const combined = `${provider} ${externalReference} ${notes}`;
  if (securityCodePattern.test(combined) || cardPattern.test(combined)) {
    throw new Error("invalid_payment_prefill");
  }
  return Object.freeze({
    direction,
    method,
    amount,
    provider,
    external_reference: externalReference,
    occurred_at: new Date(instant).toISOString(),
    notes,
  });
}

// --- Server-issued confirmations -------------------------------------------
//
// A confirmation is an HMAC-SHA256 signed record plus a random nonce that the
// gateway keeps until it is consumed. `secret` is a server-only environment
// value (`OPERATIONAL_CONFIRMATION_SECRET`); it is never sent to the client,
// so the client cannot forge a confirmation and `confirmed: true` alone is not
// enough to commit.

const noncePattern = /^[a-f0-9]{48}$/;
const signaturePattern = /^[a-f0-9]{64}$/;
const payloadHashPattern = /^[a-f0-9]{64}$/;
const minimumSecretLength = 32;
const encoder = new TextEncoder();

function requireConfirmationSecret(secret) {
  if (typeof secret !== "string" || secret.length < minimumSecretLength) {
    throw new Error("confirmation_secret_required");
  }
}

export function randomConfirmationNonce() {
  const bytes = new Uint8Array(24);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

async function hmacHex(secret, message) {
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "HMAC",
    key,
    encoder.encode(message),
  );
  return Array.from(
    new Uint8Array(signature),
    (byte) => byte.toString(16).padStart(2, "0"),
  ).join("");
}

// SHA-256 of the canonical payload. The HMAC binds this digest instead of
// relying only on the 64-bit FNV-1a fingerprint, so a collision in the
// non-cryptographic fingerprint cannot substitute another payload.
async function payloadHashHex(payload) {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    encoder.encode(canonicalJson(payload)),
  );
  return Array.from(
    new Uint8Array(digest),
    (byte) => byte.toString(16).padStart(2, "0"),
  ).join("");
}

function signaturesMatch(left, right) {
  if (
    typeof left !== "string" || typeof right !== "string" ||
    left.length !== right.length
  ) return false;
  let difference = 0;
  for (let index = 0; index < left.length; index++) {
    difference |= left.charCodeAt(index) ^ right.charCodeAt(index);
  }
  return difference === 0;
}

const confirmationBinding = (confirmation) => ({
  actorId: confirmation.actorId,
  clinicId: confirmation.clinicId,
  operationId: confirmation.operationId,
  tool: confirmation.tool,
  fingerprint: confirmation.fingerprint,
  payloadHash: confirmation.payloadHash,
  nonce: confirmation.nonce,
  issuedAt: confirmation.issuedAt,
  expiresAt: confirmation.expiresAt,
});

export async function createOperationalConfirmation({
  actorId,
  clinicId,
  operationId,
  tool,
  payload,
  secret,
  now = Date.now(),
  ttlMs = 120000,
  nonce = randomConfirmationNonce(),
}) {
  if (!operationalToolRegistry[tool]) throw new Error("unknown_operational_tool");
  requireConfirmationSecret(secret);
  if (typeof actorId !== "string" || !actorId) {
    throw new Error("invalid_operational_context");
  }
  if (typeof clinicId !== "string" || !clinicId) {
    throw new Error("invalid_operational_context");
  }
  if (typeof operationId !== "string" || operationId.length < 16) {
    throw new Error("invalid_operation_id");
  }
  if (typeof ttlMs !== "number" || ttlMs <= 0) {
    throw new Error("invalid_confirmation_ttl");
  }
  if (typeof nonce !== "string" || !noncePattern.test(nonce)) {
    throw new Error("invalid_confirmation_nonce");
  }
  const binding = {
    actorId,
    clinicId,
    operationId,
    tool,
    fingerprint: payloadFingerprint(payload),
    payloadHash: await payloadHashHex(payload),
    nonce,
    issuedAt: now,
    expiresAt: now + ttlMs,
  };
  const signature = await hmacHex(secret, canonicalJson(binding));
  return Object.freeze({ ...binding, signature });
}

// Verifies the scope binding, the expiry and the server signature. Throws a
// structured error code so the gateway can answer without leaking details.
export async function verifyOperationalConfirmation({
  confirmation,
  actorId,
  clinicId,
  operationId,
  tool,
  payload,
  secret,
  now = Date.now(),
}) {
  if (!confirmation || typeof confirmation !== "object") {
    throw new Error("confirmation_missing");
  }
  requireConfirmationSecret(secret);
  if (confirmation.actorId !== actorId) {
    throw new Error("confirmation_actor_mismatch");
  }
  if (confirmation.clinicId !== clinicId) {
    throw new Error("confirmation_clinic_mismatch");
  }
  if (confirmation.operationId !== operationId) {
    throw new Error("confirmation_operation_mismatch");
  }
  if (confirmation.tool !== tool) {
    throw new Error("confirmation_tool_mismatch");
  }
  if (typeof confirmation.expiresAt !== "number" || now >= confirmation.expiresAt) {
    throw new Error("confirmation_expired");
  }
  if (confirmation.fingerprint !== payloadFingerprint(payload)) {
    throw new Error("confirmation_payload_mismatch");
  }
  const expectedPayloadHash = await payloadHashHex(payload);
  if (
    typeof confirmation.payloadHash !== "string" ||
    !payloadHashPattern.test(confirmation.payloadHash) ||
    typeof confirmation.nonce !== "string" ||
    !noncePattern.test(confirmation.nonce) ||
    typeof confirmation.issuedAt !== "number" ||
    typeof confirmation.signature !== "string" ||
    !signaturePattern.test(confirmation.signature)
  ) {
    throw new Error("confirmation_malformed");
  }
  if (confirmation.payloadHash !== expectedPayloadHash) {
    throw new Error("confirmation_payload_mismatch");
  }
  const expected = await hmacHex(
    secret,
    canonicalJson(confirmationBinding(confirmation)),
  );
  if (!signaturesMatch(confirmation.signature, expected)) {
    throw new Error("confirmation_signature_invalid");
  }
  return true;
}

// Server-side registry of issued confirmations. `consume` is synchronous on
// purpose: the check-and-mark runs in one event-loop turn, so two concurrent
// commits of the same nonce cannot both pass. Entries are pruned once expired
// so the registry stays bounded.
export function createOperationalConfirmationStore() {
  const issued = new Map();
  const prune = (now = Date.now()) => {
    for (const [nonce, entry] of issued) {
      if (now >= entry.expiresAt) issued.delete(nonce);
    }
  };
  return {
    issue(confirmation, now = Date.now()) {
      if (!confirmation || typeof confirmation.nonce !== "string") {
        throw new Error("invalid_confirmation_nonce");
      }
      prune(now);
      if (issued.has(confirmation.nonce)) {
        throw new Error("confirmation_nonce_conflict");
      }
      issued.set(confirmation.nonce, {
        fingerprint: confirmation.fingerprint,
        expiresAt: confirmation.expiresAt,
        used: false,
      });
      return confirmation;
    },
    consume(confirmation, now = Date.now()) {
      if (!confirmation || typeof confirmation.nonce !== "string") {
        throw new Error("confirmation_missing");
      }
      const entry = issued.get(confirmation.nonce);
      if (!entry) throw new Error("confirmation_unknown");
      if (entry.used) throw new Error("confirmation_already_used");
      if (now >= entry.expiresAt) throw new Error("confirmation_expired");
      if (entry.fingerprint !== confirmation.fingerprint) {
        throw new Error("confirmation_payload_mismatch");
      }
      entry.used = true;
      return true;
    },
    prune,
    get size() {
      return issued.size;
    },
  };
}

// Per-process idempotency ledger. Durable idempotency lives in the RPC
// (`pay_report` returns the original receipt for the same operation and
// fingerprint); this ledger is a fast path and tracks an in-flight timeout so
// a retry returns "pending" instead of committing twice.
export function createOperationalReceiptStore() {
  const completed = new Map();
  const pending = new Map();
  const keyOf = (actorId, clinicId, operationId) =>
    `${actorId}\u0000${clinicId}\u0000${operationId}`;
  return {
    lookup(actorId, clinicId, operationId, fingerprint) {
      const key = keyOf(actorId, clinicId, operationId);
      if (completed.has(key)) {
        const entry = completed.get(key);
        if (entry.fingerprint !== fingerprint) throw new Error("operation_id_conflict");
        return { status: "committed", result: entry.result };
      }
      if (pending.has(key)) {
        if (pending.get(key) !== fingerprint) throw new Error("operation_id_conflict");
        return { status: "pending" };
      }
      return null;
    },
    begin(actorId, clinicId, operationId, fingerprint) {
      const key = keyOf(actorId, clinicId, operationId);
      if (completed.has(key) || pending.has(key)) {
        throw new Error("operation_in_progress");
      }
      pending.set(key, fingerprint);
    },
    complete(actorId, clinicId, operationId, fingerprint, result) {
      const key = keyOf(actorId, clinicId, operationId);
      pending.delete(key);
      completed.set(key, { fingerprint, result });
    },
    markPending(actorId, clinicId, operationId, fingerprint) {
      pending.set(keyOf(actorId, clinicId, operationId), fingerprint);
    },
    fail(actorId, clinicId, operationId) {
      pending.delete(keyOf(actorId, clinicId, operationId));
    },
    get size() {
      return completed.size;
    },
  };
}

// A model tool call becomes at most a bounded read or a signed draft plus a
// server-issued confirmation. Authorization runs before any read or draft is
// produced, and the confirmation is registered in the server store before it
// leaves the gateway.
export async function dispatchOperationalTool({
  call,
  actorId,
  clinicId,
  operationId,
  authorize,
  readPatientRecord = null,
  confirmations,
  confirmationSecret,
  now = Date.now(),
  ttlMs = 120000,
}) {
  if (!call || typeof call !== "object" || typeof call.name !== "string") {
    throw new Error("invalid_operational_call");
  }
  const definition = operationalToolRegistry[call.name];
  if (!definition) throw new Error("unknown_operational_tool");
  if (typeof authorize !== "function") throw new Error("authorization_required");
  if (
    typeof actorId !== "string" || !actorId ||
    typeof clinicId !== "string" || !clinicId
  ) {
    throw new Error("invalid_operational_context");
  }
  const allowed = await authorize({
    tool: call.name,
    toolClass: definition.toolClass,
    capability: definition.capability,
    actorId,
    clinicId,
    phase: "prepare",
  });
  if (!allowed) throw new Error("tool_denied");
  if (definition.toolClass === "read") {
    if (
      typeof call.arguments?.patient_id !== "string" ||
      !call.arguments.patient_id.trim()
    ) {
      throw new Error("invalid_operational_call");
    }
    if (typeof readPatientRecord !== "function") throw new Error("tool_not_available");
    const result = await readPatientRecord({
      tool: call.name,
      arguments: call.arguments,
      actorId,
      clinicId,
    });
    return { kind: "read", result };
  }
  if (!confirmations || typeof confirmations.issue !== "function") {
    throw new Error("confirmation_store_required");
  }
  const draft = validatePaymentPrefill(call.arguments);
  const confirmation = await createOperationalConfirmation({
    actorId,
    clinicId,
    operationId,
    tool: call.name,
    payload: draft,
    secret: confirmationSecret,
    now,
    ttlMs,
  });
  await confirmations.issue(confirmation, now);
  return { kind: "draft", draft, confirmation };
}

// Verifies the server-issued confirmation (signature, scope, expiry), consumes
// its nonce atomically, re-authorizes (a permission revoked after the draft was
// prepared denies here), then commits exactly once through the injected
// handler. Only the payment-reference prepare tool is committable.
export async function commitOperationalDraft({
  confirmation,
  tool,
  payload,
  actorId,
  clinicId,
  operationId,
  explicitlyConfirmed,
  authorize,
  receipts,
  confirmations,
  confirmationSecret,
  commit,
  now = Date.now(),
}) {
  if (explicitlyConfirmed !== true) throw new Error("confirmation_required");
  const definition = operationalToolRegistry[tool];
  if (!definition || definition.toolClass !== "prepare") {
    throw new Error("tool_not_committable");
  }
  if (tool !== "payment.reference.prefill") {
    throw new Error("tool_not_committable");
  }
  if (typeof authorize !== "function") throw new Error("authorization_required");
  if (!receipts || typeof receipts.lookup !== "function") {
    throw new Error("receipt_store_required");
  }
  if (!confirmations || typeof confirmations.consume !== "function") {
    throw new Error("confirmation_store_required");
  }
  if (typeof commit !== "function") throw new Error("commit_handler_required");
  await verifyOperationalConfirmation({
    confirmation,
    actorId,
    clinicId,
    operationId,
    tool,
    payload,
    secret: confirmationSecret,
    now,
  });
  const normalized = validatePaymentPrefill(payload);
  const fingerprint = payloadFingerprint(normalized);
  const allowed = await authorize({
    tool,
    toolClass: definition.toolClass,
    capability: definition.capability,
    actorId,
    clinicId,
    phase: "commit",
  });
  if (!allowed) throw new Error("tool_denied");
  const existing = receipts.lookup(actorId, clinicId, operationId, fingerprint);
  if (existing) return existing;
  // Single-use nonce: consumed before the first write. A retry that finds a
  // completed receipt above is idempotent; any other reuse is refused.
  await confirmations.consume(confirmation, now);
  receipts.begin(actorId, clinicId, operationId, fingerprint);
  try {
    const result = await commit({
      tool,
      payload: normalized,
      actorId,
      clinicId,
      operationId,
    });
    receipts.complete(actorId, clinicId, operationId, fingerprint, result);
    return { status: "committed", result };
  } catch (error) {
    if (
      error &&
      (error.code === "commit_timeout" || error.message === "commit_timeout")
    ) {
      receipts.markPending(actorId, clinicId, operationId, fingerprint);
      return { status: "pending" };
    }
    receipts.fail(actorId, clinicId, operationId);
    throw error;
  }
}
