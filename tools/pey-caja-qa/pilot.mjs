// QA only. No Supabase connection, network transport, or provider credentials.
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';
import {
  createPeyQr, readPeyConfirmation, peyPaymentDecision,
} from '../../supabase/functions/_shared/pey_codi.mjs';

const fixture = Object.freeze({
  saleId: 'QA-CAJA-001', amountCents: 15025, currency: 'MXN', numRef: '9000001',
  bankAccountId: '00000000000000000000000001', apiKeyId: '00000000000000000000000002',
});
const transaction = (n) => String(n).padStart(26, '0');

export function openPilot({ file = ':memory:', now = () => Math.floor(Date.now() / 1000) } = {}) {
  const db = new DatabaseSync(file);
  db.exec(`
    PRAGMA foreign_keys = ON;
    PRAGMA busy_timeout = 3000;
    CREATE TABLE IF NOT EXISTS sale (id TEXT PRIMARY KEY,
      status TEXT NOT NULL CHECK (status IN ('pending','paid','reversed')));
    CREATE TABLE IF NOT EXISTS qr (id TEXT PRIMARY KEY, sale_id TEXT UNIQUE NOT NULL REFERENCES sale(id),
      created_at INTEGER NOT NULL, expires_at INTEGER NOT NULL,
      payload TEXT NOT NULL CHECK (payload LIKE 'VETDOSIS-QA:%'));
    CREATE TABLE IF NOT EXISTS receipt (account TEXT NOT NULL, transaction_id TEXT NOT NULL,
      qr_id TEXT NOT NULL, amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
      verdict TEXT NOT NULL CHECK (verdict IN ('paid','review')), sale_id TEXT REFERENCES sale(id),
      PRIMARY KEY (account, transaction_id));
    CREATE UNIQUE INDEX IF NOT EXISTS one_applied_pay_per_sale ON receipt(sale_id)
      WHERE verdict = 'paid';
  `);
  db.prepare("INSERT OR IGNORE INTO sale VALUES (?, 'pending')").run(fixture.saleId);
  const secret = randomBytes(32); // ephemeral, fixture-only; never a Pey secret
  const mac = raw => createHmac('sha256', secret).update(raw).digest();
  const findQr = () => db.prepare('SELECT * FROM qr WHERE sale_id=?').get(fixture.saleId);
  const status = () => db.prepare('SELECT status FROM sale WHERE id=?').get(fixture.saleId).status;
  const atomic = work => {
    db.exec('BEGIN IMMEDIATE');
    try {
      const result = work();
      db.exec('COMMIT');
      return result;
    } catch (e) {
      db.exec('ROLLBACK');
      throw e;
    }
  };
  const snapshot = () => {
    const row = findQr();
    const counts = db.prepare("SELECT count(*) FILTER (WHERE verdict='paid') paid, count(*) FILTER (WHERE verdict='review') review FROM receipt").get();
    return {
      saleId: fixture.saleId, amountCents: fixture.amountCents, status: status(),
      qrText: row?.payload ?? null, paymentCount: counts.paid, reviewCount: counts.review,
    };
  };
  async function issueQr() {
    const issuedAt = now();
    const qr = await createPeyQr(fixture, {
      apiKey: 'fixture-only',
      // This is the only transport. It never uses fetch and never reads env.
      transport: async (_url, req) => {
        const { amount, numRef } = JSON.parse(req.body);
        if (Math.round(amount * 100) !== fixture.amountCents || numRef !== fixture.numRef) {
          throw new Error('fixture_request_mismatch');
        }
        return new Response(JSON.stringify({
          id: 'qr_qa_caja_001', qrString: 'VETDOSIS-QA:QA-CAJA-001:NO-VALIDO-PARA-COBRO',
        }), { status: 201 });
      },
    });
    return atomic(() => {
      if (status() !== 'pending') throw new Error('sale_not_pending');
      db.prepare('INSERT OR IGNORE INTO qr VALUES (?, ?, ?, ?, ?)')
        .run(qr.providerQrId, fixture.saleId, issuedAt, issuedAt + qr.expiresIn, qr.qrString);
      if (findQr().expires_at <= now()) throw new Error('fixture_qr_expired');
      return snapshot();
    });
  }
  function signedFixture(scenario) {
    const row = findQr();
    if (!row) throw new Error('fixture_qr_required');
    const cases = { exact: [1, 15025], mismatch: [2, 15024], second: [3, 15025] };
    if (!Object.hasOwn(cases, scenario)) throw new Error('unknown_fixture');
    const [n, amountCents] = cases[scenario];
    // The exact fixture and its redelivery represent the same transaction.
    const raw = JSON.stringify({
      type: 'codi.qr.payment_received', codiQrId: row.id,
      transactionId: transaction(n), apiKeyId: fixture.apiKeyId,
      bankAccountId: fixture.bankAccountId, numRef: fixture.numRef,
      datePaid: n === 1 ? row.created_at : now(), amount: amountCents / 100,
    });
    return [raw, { signature: mac(raw).toString('hex') }];
  }
  async function ingest(raw, headers) {
    const payment = await readPeyConfirmation(raw, headers, {
      verifySignature: (body, proof) => {
        // Local fixture integrity check only; not the Standard Webhooks SDK.
        if (!/^[0-9a-f]{64}$/.test(proof?.signature ?? '') ||
            !timingSafeEqual(mac(body), Buffer.from(proof.signature, 'hex'))) {
          throw new Error('fixture_signature_rejected');
        }
        return JSON.parse(body);
      },
    });
    if (!payment) return { verdict: 'ignore', ...snapshot() };
    return atomic(() => {
      const qr = findQr();
      const alreadySeen = db.prepare('SELECT 1 FROM receipt WHERE account=? AND transaction_id=?')
        .get(payment.bankAccountId, payment.transactionId) != null;
      const decision = peyPaymentDecision(qr && {
        ...fixture, providerQrId: qr.id, status: status(),
      }, payment, alreadySeen);
      if (decision === 'duplicate_delivery') return { verdict: decision, ...snapshot() };
      const withinWindow = qr && payment.paidAtEpochSec >= qr.created_at &&
        payment.paidAtEpochSec < qr.expires_at;
      const verdict = decision === 'match_pending_intent' && withinWindow ? 'paid' : 'review';
      const linkedSale = qr?.id === payment.providerQrId ? fixture.saleId : null;
      db.prepare('INSERT INTO receipt VALUES (?, ?, ?, ?, ?, ?)').run(
        payment.bankAccountId, payment.transactionId, payment.providerQrId,
        payment.amountCents, verdict, linkedSale);
      if (verdict === 'paid') {
        const { changes } = db.prepare("UPDATE sale SET status='paid' WHERE id=? AND status='pending'")
          .run(fixture.saleId);
        if (changes !== 1) throw new Error('fixture_sale_changed');
      }
      return { verdict, ...snapshot() };
    });
  }
  return {
    snapshot, issueQr, signedFixture, ingest,
    reverseFixture() {
      return atomic(() => db.prepare("UPDATE sale SET status='reversed' WHERE id=? AND status='pending'")
        .run(fixture.saleId).changes === 1);
    },
    close: () => db.close(),
  };
}
