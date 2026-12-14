import assert from 'node:assert/strict';
import { once } from 'node:events';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { openPilot } from '../../tools/pey-caja-qa/pilot.mjs';
import { makeServer } from '../../tools/pey-caja-qa/server.mjs';

test('Caja HTTP: pending → mismatched → paid → replay → distinct second transfer', async t => {
  const pilot = openPilot();
  const server = makeServer(pilot);
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    await new Promise(resolve => server.close(resolve));
    pilot.close();
  });
  const origin = `http://127.0.0.1:${server.address().port}`;
  const post = (path) => fetch(origin + path, { method: 'POST', headers: { 'x-vetdosis-qa': 'fixture' } });
  async function fixtureAction(path) {
    const response = await post(path);
    assert.equal(response.status, 200);
    return response.json();
  }
  const html = await (await fetch(origin)).text();
  assert.match(html, /Simulación local/);
  const svg = await (await fetch(origin + '/fixture-qr.svg')).text();
  assert.match(svg, /<svg/);
  assert.equal((await fetch(origin + '/qa/confirm', { method: 'POST' })).status, 403);
  assert.equal((await post('/qa/replay')).status, 409);
  const opened = await fixtureAction('/qa/qr');
  assert.deepEqual([opened.status, opened.paymentCount, opened.reviewCount], ['pending', 0, 0]);
  assert.match(opened.qrText, /^VETDOSIS-QA:/);
  const wrong = await fixtureAction('/qa/wrong-amount');
  assert.deepEqual([wrong.verdict, wrong.status, wrong.paymentCount, wrong.reviewCount], ['review', 'pending', 0, 1]);
  // Independent requests can arrive together.
  const burst = await Promise.all(Array.from({length: 8}, () => fixtureAction('/qa/confirm')));
  assert.equal(burst.filter(x => x.verdict === 'paid').length, 1);
  assert.equal(burst.filter(x => x.verdict === 'duplicate_delivery').length, 7);
  const replay = await fixtureAction('/qa/replay');
  assert.deepEqual([replay.verdict, replay.status, replay.paymentCount, replay.reviewCount], ['duplicate_delivery', 'paid', 1, 1]);
  const second = await fixtureAction('/qa/second-transfer');
  assert.deepEqual([second.verdict, second.status, second.paymentCount, second.reviewCount], ['review', 'paid', 1, 2]);
});

test('tampered verification never touches the ledger; reversed sale never becomes paid', async t => {
  const pilot = openPilot();
  t.after(() => pilot.close());
  await pilot.issueQr();
  const [raw, proof] = pilot.signedFixture('exact');
  await assert.rejects(pilot.ingest(raw + ' ', proof), /fixture_signature_rejected/);
  assert.deepEqual([pilot.snapshot().paymentCount, pilot.snapshot().reviewCount], [0, 0]);
  assert.equal(pilot.reverseFixture(), true);
  const outcome = await pilot.ingest(raw, proof);
  assert.deepEqual([outcome.verdict, outcome.status, outcome.paymentCount, outcome.reviewCount],
    ['review', 'reversed', 0, 1]);
});

test('deduplication persists across closing and reopening the isolated database', async t => {
  const work = mkdtempSync(join(tmpdir(), 'vetdosis-fixture-'));
  const file = join(work, 'qa.sqlite');
  t.after(() => rmSync(work, { recursive: true, force: true }));
  const first = openPilot({file});
  try {
    await first.issueQr();
    assert.equal((await first.ingest(...first.signedFixture('exact'))).verdict, 'paid');
  } finally {
    first.close();
  }
  const other = openPilot({file});
  try {
    const outcome = await other.ingest(...other.signedFixture('exact'));
    assert.deepEqual([outcome.verdict, outcome.status, outcome.paymentCount],
      ['duplicate_delivery', 'paid', 1]);
  } finally {
    other.close();
  }
});

test('an expired fixture receives no replacement QR; late second transfer goes to review', async t => {
  let time = 1800000000;
  const pilot = openPilot({now: () => time});
  t.after(() => pilot.close());
  await pilot.issueQr();
  time += 601;
  await assert.rejects(pilot.issueQr(), /fixture_qr_expired/);
  const late = await pilot.ingest(...pilot.signedFixture('second'));
  assert.deepEqual([late.verdict, late.status, late.paymentCount], ['review', 'pending', 0]);
});

