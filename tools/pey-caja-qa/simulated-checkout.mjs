// Local tests only. No Supabase URL, bank connection, or real provider key.
import { createPeyQr, readPeyConfirmation } from '../../supabase/functions/_shared/pey_codi.mjs';

const fixtures = Object.freeze({
  apiKeyId: '00000000000000000000000002',
  bankAccountId: '00000000000000000000000001',
});

export async function prepareMockCheckout(db, intent, numRef) {
  if (intent?.state !== 'pending' || intent.currency !== 'MXN' ||
      !/^[a-f0-9-]{36}$/.test(intent.id) ||
      !/^[0-9]{1,9}\.[0-9]{2}$/.test(intent.total)) throw new Error('qa_intent_required');
  const qr = await createPeyQr({
    amountCents: Number(intent.total.replace('.', '')), currency: 'MXN',
    numRef, bankAccountId: fixtures.bankAccountId,
  }, {
    apiKey: 'local-synthetic-only',
    transport: async () => new Response(JSON.stringify({
      id: 'qr_qa_' + intent.id, qrString: 'VETDOSIS-QA:NO-VALIDO-PARA-COBRO',
    }), {status: 201}),
  });
  await db.query(
    `insert into private.pey_qa_qr
      select i.id, $2, $3 from private.cash_pending_qa_intents i
      join private.cash_pending_qa_scope c on c.clinic_id=i.clinic_id and c.service_id=i.service_id
      join public.inventory_cash_shifts sh on sh.id=i.shift_id and sh.closed_at is null
      where i.id=$1 and i.amount=$4 and i.expires_at>clock_timestamp()
        and not exists(select 1 from private.pey_qa_sales sold where sold.intent_id=i.id)
      on conflict (intent_id) do nothing`,
    [intent.id, qr.providerQrId, numRef, intent.total],
  );
  const existing = await db.query(`
    select q.num_ref from private.pey_qa_qr q
    join private.cash_pending_qa_intents i on i.id=q.intent_id
    join private.cash_pending_qa_scope c on c.clinic_id=i.clinic_id and c.service_id=i.service_id
    join public.inventory_cash_shifts sh on sh.id=i.shift_id and sh.closed_at is null
    where i.id=$1 and i.amount=$2 and i.expires_at>clock_timestamp()
      and not exists(select 1 from private.pey_qa_sales sold where sold.intent_id=i.id)`,[intent.id,intent.total]);
  if (!existing.rows[0]) throw new Error('qa_pending_checkout_unavailable');
  if (existing.rows[0].num_ref !== numRef) throw new Error('qa_qr_reference_changed');
  return { ...fixtures, ...qr, numRef };
}

export async function processMockConfirmation(db, rawBody, headers, verifyFixture) {
  const payment = await readPeyConfirmation(rawBody, headers, {verifySignature: verifyFixture});
  if (!payment) return 'ignored';
  const r = await db.query('select private.pey_qa_finalize($1,$2,$3,$4,$5,$6,$7) as verdict', [
    payment.providerQrId, payment.transactionId, payment.apiKeyId, payment.bankAccountId,
    payment.numRef, payment.amountCents, payment.paidAtEpochSec,
  ]);
  return r.rows[0].verdict;
}
