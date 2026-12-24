import test from 'node:test';
import assert from 'node:assert/strict';
import { PLANS, EXTENSIONS, GIB, OFFER_FIRST_CUSTOMERS, compatibleWorkspace, offerPrice, projectOffer } from '../functions/_shared/subscription_catalog.mjs';
import { checkoutParameters } from '../functions/_shared/subscription_billing.mjs';

test('Muse public prices and plans preserve distinct codes, no implied eligibility', () => {
  assert.equal(OFFER_FIRST_CUSTOMERS, 100);
  assert.deepEqual(Object.keys(PLANS), ['individual', 'individual_complete', 'clinic']);
  for (const [code, launch, regular] of [
    ['individual', 5000, 9900], ['individual_complete', 10000, 19900], ['clinic', 30000, 49900],
  ]) {
    assert.equal(offerPrice(code, 'monthly', 'launch'), launch);
    assert.equal(offerPrice(code, 'monthly'), regular);
    assert.equal(offerPrice(code, 'annual'), regular * 10);
  }
  assert.equal(EXTENSIONS.individual_plus.price, null);
  assert.throws(() => offerPrice('free', 'monthly'));
});
test('personal plans are never clinic/team plans', () => {
  for (const code of ['individual', 'individual_complete']) {
    assert.equal(compatibleWorkspace(code, 'personal'), true);
    assert.equal(compatibleWorkspace(code, 'clinic'), false);
    assert.equal(projectOffer(code).team, false);
  }
  assert.equal(compatibleWorkspace('clinic', 'personal'), false);
  assert.equal(compatibleWorkspace('clinic', 'clinic'), true);
  assert.equal(projectOffer('clinic').team, true);
});
test('individual chooses one area or exactly two with extra, never three', () => {
  assert.deepEqual(projectOffer('individual', [], ['small']), {
    maxAreas: 1, patientLimit: 500, storageBytes: GIB, team: false, areas: ['small'],
  });
  assert.throws(() => projectOffer('individual', [], ['small','exotic']), /practice_limit/);
  for (const second of ['exotic','production']) {
    assert.deepEqual(projectOffer('individual', ['extra_area'], ['small',second]).areas, ['small',second]);
  }
  assert.throws(() => projectOffer('individual', ['extra_area'], ['small','production','exotic']), /practice_limit/);
  assert.throws(() => projectOffer('individual', ['extra_area','extra_area']), /invalid_offer/);
  assert.throws(() => projectOffer('individual', ['extra_area'], ['small','small']), /invalid_offer/);
  assert.throws(() => projectOffer('individual', ['extra_area'], ['small','unknown']), /practice_limit/);
});
test('bundle and separate components give identical allowance, not duplicate grants', () => {
  const areas = ['small','production'];
  assert.deepEqual(projectOffer('individual', ['individual_plus'], areas),
    projectOffer('individual', ['extra_area','storage_1gb'], areas));
  assert.equal(projectOffer('individual', ['individual_plus'], areas).storageBytes, 2*GIB);
  assert.throws(() => projectOffer('individual', ['individual_plus','extra_area']), /overlapping_extension/);
  assert.throws(() => projectOffer('individual', ['individual_plus','storage_1gb']), /overlapping_extension/);
  assert.equal(projectOffer('individual', ['patients_500']).patientLimit,1000);
});
test('complete gets all three areas and can expand storage only', () => {
  assert.deepEqual(projectOffer('individual_complete').areas,['small','exotic','production']);
  assert.equal(projectOffer('individual_complete', ['storage_1gb']).storageBytes,3*GIB);
  assert.throws(() => projectOffer('individual_complete', ['extra_area']), /incompatible_extension/);
  assert.throws(() => projectOffer('individual_complete', ['individual_plus']), /incompatible_extension/);
  assert.throws(() => projectOffer('clinic', ['storage_1gb']), /incompatible_extension/);
});
test('checkout distinguishes full personal plan, never accepts an extension as base', () => {
  const request={id:'synthetic-request',plan_code:'individual_complete',period:'monthly',price_cents:19900};
  const params=checkoutParameters(request, 'https://example.test');
  assert.equal(params.get('line_items[0][price_data][unit_amount]'), '19900');
  assert.equal(params.get('line_items[0][price_data][product_data][name]'), 'VetDosis Pro · Individual Completo');
  assert.throws(() => checkoutParameters({...request,plan_code:'individual_plus'}, 'https://example.test'));
});
