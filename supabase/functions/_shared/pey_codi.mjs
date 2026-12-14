// Server-only contract. This module has no environment lookup, listener or
// default network transport; loading it cannot generate a payment.
const qrEndpoint = 'https://api.pey.mx/codi/qr';
const qrLifetimeSeconds = 600;
const ulid = /^[0-7][0-9A-HJKMNP-TV-Z]{25}$/;
const providerQrId = /^[A-Za-z0-9_-]{1,64}$/;
const ref = /^[0-9]{1,7}$/;

function centsFromMxn(value) {
  if (typeof value !== 'number' || !Number.isFinite(value)) return null;
  const match = /^(\d{1,9})(?:\.(\d{1,2}))?$/.exec(String(value));
  if (!match) return null;
  return Number(match[1]) * 100 + Number((match[2] ?? '').padEnd(2, '0'));
}

// The only accepted amount is the immutable, server-authorized intent's
// balance in MXN cents. No customer name, contact, concept or arbitrary
// metadata is copied from the sale into the provider call.
export async function createPeyQr(intent, { apiKey, transport }) {
  if (typeof apiKey !== 'string' || !apiKey || typeof transport !== 'function') {
    throw new Error('pey_not_configured');
  }
  if (!Number.isSafeInteger(intent?.amountCents) || intent.amountCents <= 0 ||
      intent.amountCents > 99_999_999_999 || intent.currency !== 'MXN' ||
      typeof intent.bankAccountId !== 'string' || !ulid.test(intent.bankAccountId) ||
      typeof intent.numRef !== 'string' || !ref.test(intent.numRef)) {
    throw new Error('pey_invalid_intent');
  }
  // No automatic retry: a timeout does not mean the QR was not created.
  const response = await transport(qrEndpoint, {
    method: 'POST',
    redirect: 'error',
    signal: AbortSignal.timeout(10_000),
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      amount: intent.amountCents / 100,
      concept: `Venta ${intent.numRef}`,
      expiration: qrLifetimeSeconds,
      numRef: intent.numRef,
      bankAccountId: intent.bankAccountId,
    }),
  });
  if (response.status !== 201) throw new Error('pey_qr_not_confirmed');
  const data = await response.json();
  if (typeof data?.id !== 'string' || !providerQrId.test(data.id) ||
      typeof data.qrString !== 'string' || !data.qrString ||
      data.qrString.length > 8192) {
    throw new Error('pey_invalid_qr');
  }
  return { providerQrId: data.id, qrString: data.qrString, expiresIn: qrLifetimeSeconds };
}

// verifySignature is the server's Standard Webhooks SDK verifier. It must
// verify the raw body and return the decoded event or throw. This function
// does not mark a sale paid. A later atomic store must enforce transaction
// uniqueness and protect settled or reversed sales.
export async function readPeyConfirmation(rawBody, headers, { verifySignature }) {
  if (typeof rawBody !== 'string' || !rawBody ||
      new TextEncoder().encode(rawBody).length > 16_384 ||
      typeof verifySignature !== 'function') {
    throw new Error('pey_invalid_notification');
  }
  const event = await verifySignature(rawBody, headers);
  if (event?.type !== 'codi.qr.payment_received') return null;
  if (typeof event.codiQrId !== 'string' || !providerQrId.test(event.codiQrId) ||
      typeof event.transactionId !== 'string' || !ulid.test(event.transactionId) ||
      typeof event.apiKeyId !== 'string' || !ulid.test(event.apiKeyId) ||
      typeof event.bankAccountId !== 'string' || !ulid.test(event.bankAccountId) ||
      typeof event.numRef !== 'string' || !ref.test(event.numRef) ||
      !Number.isSafeInteger(event.datePaid) || event.datePaid <= 0) {
    throw new Error('pey_invalid_notification_fields');
  }
  const amountCents = centsFromMxn(event.amount);
  if (amountCents == null || amountCents <= 0) {
    throw new Error('pey_invalid_notification_amount');
  }
  return {
    providerQrId: event.codiQrId,
    transactionId: event.transactionId,
    apiKeyId: event.apiKeyId,
    bankAccountId: event.bankAccountId,
    numRef: event.numRef,
    paidAtEpochSec: event.datePaid,
    amountCents,
    currency: 'MXN',
  };
}

export function peyPaymentDecision(intent, payment, alreadySeenTransaction) {
  if (payment == null) return 'ignore';
  if (alreadySeenTransaction) return 'duplicate_delivery';
  if (intent == null ||
      intent.providerQrId !== payment.providerQrId ||
      intent.numRef !== payment.numRef ||
      intent.apiKeyId !== payment.apiKeyId ||
      intent.bankAccountId !== payment.bankAccountId ||
      intent.currency !== payment.currency ||
      intent.amountCents !== payment.amountCents) {
    return 'needs_review';
  }
  if (intent.status !== 'pending') return 'needs_review';
  // A second actual transfer, even for the exact same QR, has its own
  // transaction ID. It must enter review, not count as a repeated webhook.
  return 'match_pending_intent';
}
