import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  createPeyQr, readPeyConfirmation, peyPaymentDecision,
} from '../functions/_shared/pey_codi.mjs';

const account = '01JBAVWE4NS5TGXHWGMX3KH23Q';
const keyId = '01M3QMMR6X9CBVDY1SF3G8QWNW';
const event = {
  type: 'codi.qr.payment_received', codiQrId: 'qr_qa_01', amount: 150.25,
  transactionId: '01M3QR8H0RH0XBCKYYD242YXNV', apiKeyId: keyId,
  datePaid: 1790724758, bankAccountId: account, numRef: '12345',
  metadata: { privateFixture: 'never propagate' },
};
const intent = {
  amountCents: 15025, currency: 'MXN', bankAccountId: account,
  numRef: '12345', apiKeyId: keyId, providerQrId: 'qr_qa_01', status: 'pending',
};
const raw = JSON.stringify(event);
const simulatedVerifier = async (input, inputHeaders) => {
  assert.equal(input, raw);
  assert.deepEqual(inputHeaders, { fixture: 'simulated' });
  return JSON.parse(input);
};

test('creates an expiring fixed amount from the sale using a fake transport', async () => {
  const qr = await createPeyQr({ ...intent, patient: 'should not leave' }, {
    apiKey: 'synthetic_fixture', transport: async (url, request) => {
      assert.equal(url, 'https://api.pey.mx/codi/qr');
      assert.equal(request.redirect, 'error');
      assert.deepEqual(JSON.parse(request.body), {
        amount: 150.25, concept: 'Venta 12345', expiration: 600,
        numRef: '12345', bankAccountId: account,
      });
      return new Response(JSON.stringify({ id: event.codiQrId, qrString: 'simulated' }), {
        status: 201,
      });
    },
  });
  assert.deepEqual(qr, { providerQrId: event.codiQrId, qrString: 'simulated', expiresIn: 600 });
});

test('refuses an open amount, other currency and blank account without network', async () => {
  for (const bad of [
    {...intent, amountCents: 0}, {...intent, currency: 'USD'}, {...intent, bankAccountId: ''},
    {...intent, amountCents: 150.25}, {...intent, numRef: '12345678'},
  ]) {
    await assert.rejects(createPeyQr(bad, {
      apiKey: 'synthetic_fixture', transport: async () => assert.fail('no network'),
    }), /pey_invalid_intent/);
  }
});

test('does not auto-retry an uncertain provider response', async () => {
  let requests = 0;
  await assert.rejects(createPeyQr(intent, {
    apiKey: 'synthetic_fixture', transport: async () => {
      requests++;
      return new Response('', {status: 503});
    },
  }), /pey_qr_not_confirmed/);
  assert.equal(requests, 1);
});

test('a signed confirmation is matched without retaining the raw notification', async () => {
  const payment = await readPeyConfirmation(raw, {fixture: 'simulated'}, {
    verifySignature: simulatedVerifier,
  });
  assert.equal(payment.amountCents, 15025);
  assert.equal(payment.metadata, undefined);
  assert.equal(peyPaymentDecision(intent, payment, false), 'match_pending_intent');
  assert.equal(peyPaymentDecision(intent, payment, true), 'duplicate_delivery');
  assert.equal(peyPaymentDecision({...intent, status: 'settled'}, {
    ...payment, transactionId: '01M3QR8H0RH0XBCKYYD242YXNT',
  }, false), 'needs_review');
  for (const wrong of [
    {...intent, numRef: '12344'}, {...intent, providerQrId: 'another_qr'},
    {...intent, amountCents: 15026}, {...intent, currency: 'USD'},
    {...intent, bankAccountId: keyId}, {...intent, apiKeyId: account}, null,
  ]) assert.equal(peyPaymentDecision(wrong, payment, false), 'needs_review');
});

test('rejects a verifier failure and amounts with excess precision', async () => {
  await assert.rejects(readPeyConfirmation(raw, {}, {
    verifySignature: async () => { throw new Error('invalid signature'); },
  }), /invalid signature/);
  await assert.rejects(readPeyConfirmation(raw, {}, {
    verifySignature: async () => ({...event, amount: 150.251}),
  }), /pey_invalid_notification_amount/);
  assert.equal(await readPeyConfirmation(raw, {}, {
    verifySignature: async () => ({...event, type: 'other'}),
  }), null);
});
