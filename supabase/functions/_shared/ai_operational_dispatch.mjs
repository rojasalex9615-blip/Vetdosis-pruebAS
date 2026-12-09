// Server-side operational tool cycle for the AI gateway.
//
// This module is the executable half of the closed contract in
// ai_providers.mjs: it authorizes a tool call, separates a proposal (draft)
// from its effect, binds an explicit human confirmation to actor/clinic/
// operation/payload/expiry, re-checks authorization at commit time and keeps
// an idempotency ledger so a retry cannot duplicate a receipt.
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

export function createOperationalConfirmation({
  actorId,
  clinicId,
  operationId,
  tool,
  payload,
  now = Date.now(),
  ttlMs = 120000,
}) {
  if (!operationalToolRegistry[tool]) throw new Error("unknown_operational_tool");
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
  return Object.freeze({
    actorId,
    clinicId,
    operationId,
    tool,
    fingerprint: payloadFingerprint(payload),
    issuedAt: now,
    expiresAt: now + ttlMs,
  });
}

export function verifyOperationalConfirmation({
  confirmation,
  actorId,
  clinicId,
  operationId,
  tool,
  payload,
  now = Date.now(),
}) {
  if (!confirmation || typeof confirmation !== "object") {
    throw new Error("confirmation_missing");
  }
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
  return true;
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

// A model tool call becomes at most a bounded read or an unsigned draft plus a
// confirmation. Authorization runs before any read or draft is produced.
export async function dispatchOperationalTool({
  call,
  actorId,
  clinicId,
  operationId,
  authorize,
  readPatientRecord = null,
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
  const draft = validatePaymentPrefill(call.arguments);
  const confirmation = createOperationalConfirmation({
    actorId,
    clinicId,
    operationId,
    tool: call.name,
    payload: draft,
    now,
    ttlMs,
  });
  return { kind: "draft", draft, confirmation };
}

// Verifies the human confirmation, re-authorizes (a permission revoked after
// the draft was prepared denies here), then commits exactly once through the
// injected handler. Only the payment-reference prepare tool is committable.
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
  if (typeof commit !== "function") throw new Error("commit_handler_required");
  verifyOperationalConfirmation({
    confirmation,
    actorId,
    clinicId,
    operationId,
    tool,
    payload,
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
