import assert from 'node:assert/strict';
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { prepareMockCheckout, processMockConfirmation } from './simulated-checkout.mjs';

// Pin this dependency in the test sandbox only; the app does not ship it.
const {PGlite} = await import(process.env.VETDOSIS_PGLITE_MODULE || '@electric-sql/pglite');
const clinic = '00000000-0000-0000-0000-000000000011';
const shift = '00000000-0000-0000-0000-000000000021';
const service = '00000000-0000-0000-0000-000000000031';
const actor = '00000000-0000-0000-0000-000000000001';
const cannedFiles = [
  '../../supabase/tests/cash_pending_qa_fixture.sql',
  '../../supabase/proposed/14Q_caja_pending_payment_qa.sql',
  '../../supabase/proposed/14R_pey_caja_mock_finalize.sql',
];

async function setup(t, units) {
  const db = new PGlite();
  t.after(() => db.close());
  for (const name of cannedFiles) {
    await db.exec(readFileSync(new URL(name, import.meta.url), 'utf8'));
  }
  await db.query('insert into auth.users values ($1)', [actor]);
  await db.query('insert into public.clinics values ($1)', [clinic]);
  await db.query('insert into public.inventory_cash_shifts values ($1,$2,$3,null)', [shift, clinic, actor]);
  await db.query('insert into public.clinic_services values ($1,$2,150.25,4,true)', [service, clinic]);
  await db.query('insert into private.cash_pending_qa_scope values ($1,$2)', [clinic, service]);
  await db.query("insert into private.pey_qa_stock values ($1,'QA-PRODUCTO-001',$2)", [clinic, units]);
  await db.query("select set_config('qa.actor',$1,false), set_config('qa.permit','on',false)", [actor]);
  await db.exec('set role authenticated');
  const quoted = await db.query('select public.inv_cash_pending_qa($1,$2,4,$3,$4) as q',
    [shift, service, '150.25', 'a'.repeat(48)]);
  assert.equal(quoted.rows[0].q.state,'pending');
  await assert.rejects(db.query('select private.pey_qa_finalize(null,null,null,null,null,null,null)'),
    /permission denied/);
  await db.exec('reset role');
  const quote = quoted.rows[0].q;
  const qr = await prepareMockCheckout(db, quote, '9000001');
  assert.match(qr.qrString, /NO-VALIDO-PARA-COBRO/);
  const secret = randomBytes(32);
  const mac = body => createHmac('sha256',secret).update(body).digest();
  function verify(body, headers) {
    if (!headers.signature || headers.signature.length !== 32 ||
        !timingSafeEqual(mac(body), headers.signature)) throw new Error('qa_signature');
    return JSON.parse(body);
  }
  function confirm(tx, amount = 150.25, overrides = {}) {
    const raw = JSON.stringify({
      type:'codi.qr.payment_received', codiQrId:qr.providerQrId,
      bankAccountId:qr.bankAccountId, apiKeyId:qr.apiKeyId, numRef:qr.numRef,
      amount, transactionId:String(tx).padStart(26,'0'),
      datePaid:Math.floor(Date.now()/1000), ...overrides,
    });
    return processMockConfirmation(db, raw, {signature:mac(raw)},verify);
  }
  async function state() {
    const res = await db.query(`select units,
      (select count(*)::int from private.pey_qa_sales) as sales,
      (select count(*)::int from public.inventory_sales) as posted,
      (select count(*)::int from public.payment_transactions) as real_payments,
      (select count(*)::int from public.inventory_stock_movements) as real_stock
      from private.pey_qa_stock where clinic_id=$1`, [clinic]);
    return res.rows[0];
  }
  return {db, quote, qr, confirm, state, verify};
}

test('Caja pending → simulated QR → exact confirmation posts only one QA sale and decrements one QA item', async t => {
  const {confirm,state,db,quote,verify} = await setup(t,2);
  await assert.rejects(prepareMockCheckout(db,quote,'9000002'), /qa_qr_reference_changed/);
  assert.deepEqual(await state(),{units:2,sales:0,posted:0,real_payments:0,real_stock:0});
  await assert.rejects(processMockConfirmation(db,'{}',{},verify), /qa_signature/);
  assert.equal(await confirm(1,150.24), 'wrong_amount');
  assert.equal(await confirm(2), 'paid');
  assert.equal(await confirm(2), 'duplicate');
  assert.equal(await confirm(3), 'already_paid');
  await assert.rejects(prepareMockCheckout(db,quote,'9000001'), /qa_pending_checkout_unavailable/);
  assert.deepEqual(await state(),{units:1,sales:1,posted:0,real_payments:0,real_stock:0});
});

test('Stock disappears after QR: verified payment is held for review, no sale and no negative stock', async t => {
  const {db,confirm,state} = await setup(t,1);
  await db.query('update private.pey_qa_stock set units=0 where clinic_id=$1',[clinic]);
  assert.equal(await confirm(4),'out_of_stock');
  assert.equal(await confirm(4),'duplicate');
  assert.deepEqual(await state(),{units:0,sales:0,posted:0,real_payments:0,real_stock:0});
  const {rows} = await db.query("select verdict from private.pey_qa_receipts");
  assert.deepEqual(rows,[{verdict:'out_of_stock'}]);
});

test('Expiry, a closed shift and unrelated QR cannot allocate stock', async t => {
  const {db,confirm,state} = await setup(t,1);
  assert.equal(await confirm(5,150.25,{datePaid:Math.floor(Date.now()/1000)+660}),'expired');
  await db.query('update public.inventory_cash_shifts set closed_at=clock_timestamp() where id=$1',[shift]);
  assert.equal(await confirm(6),'shift_closed');
  assert.equal(await confirm(7,150.25,{numRef:'7654321'}),'unknown_qr');
  assert.deepEqual(await state(),{units:1,sales:0,posted:0,real_payments:0,real_stock:0});
});

test('If posting fails, inventory and receipt roll back; a safe retry can post once', async t => {
  const {db,confirm,state} = await setup(t,1);
  await db.exec(`
    create function private.fail_qa_sale() returns trigger language plpgsql
    as $$ begin raise exception 'synthetic_post_failure'; end $$;
    create trigger fail_qa_sale before insert on private.pey_qa_sales
      for each row execute function private.fail_qa_sale();
  `);
  await assert.rejects(confirm(8),/synthetic_post_failure/);
  assert.deepEqual(await state(),{units:1,sales:0,posted:0,real_payments:0,real_stock:0});
  assert.equal((await db.query('select count(*)::int as n from private.pey_qa_receipts')).rows[0].n,0);
  await db.exec('drop trigger fail_qa_sale on private.pey_qa_sales');
  assert.equal(await confirm(8),'paid');
  assert.equal(await confirm(8),'duplicate');
  assert.deepEqual(await state(),{units:0,sales:1,posted:0,real_payments:0,real_stock:0});
});
