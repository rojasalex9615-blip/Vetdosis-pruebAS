import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { continuationStates, continuationPath, legacyCheckoutPath } from '../src/continuation.mjs';
import { mayLoadPublicAnalytics, PUBLIC_ANALYTICS_TOKEN } from '../src/public-analytics.mjs';
import { checkoutParameters, paidInvoice } from '../../supabase/functions/_shared/subscription_billing.mjs';

const states = ['registration', 'interest', 'review', 'cancelled'];
assert.deepEqual(continuationStates, states);
const origin = 'https://vetdosis-pro.pages.dev';
for (const lang of ['es', 'en']) {
  for (const state of states) {
    const path = continuationPath(state, lang);
    const html = readFileSync(new URL('../dist' + path + 'index.html', import.meta.url), 'utf8');
    assert.ok(html.includes('lang="' + (lang === 'en' ? 'en' : 'es-MX') + '"'), path);
    assert.ok(html.includes('name="robots" content="noindex, nofollow"'), path);
    assert.ok(html.includes('name="referrer" content="no-referrer"'), path);
    assert.ok(html.includes('href="' + continuationPath(state, 'en') + '"'), path);
    assert.ok(html.includes('href="' + continuationPath(state, 'es') + '"'), path);
    assert.ok(html.includes('/app/?acceso=ingresar'), path);
    assert.ok(html.includes('mailto:provetdosis@gmail.com'), path);
    assert.ok(!html.includes('checkout.stripe.com') && !html.includes('supabase.co'), path);
    assert.ok(!html.includes('static.cloudflareinsights.com'), 'no beacon on continuation pages');
    if (state === 'review') assert.ok(html.includes(lang === 'en' ? 'does not confirm a charge' : 'no confirma un cargo'));
  }
}
const request = {id:'synthetic', plan_code:'individual', period:'monthly', price_cents:19900};
const checkout = checkoutParameters(request, origin);
for (const [key, state] of [['success_url','review'],['cancel_url','cancelled']]) {
  const url = new URL(checkout.get(key));
  assert.equal(url.origin, origin);
  assert.equal(legacyCheckoutPath(url.search), continuationPath(state));
}
assert.equal(paidInvoice({type:'checkout.session.completed'}), null);
for (const bad of ['', '?subscription=paid', '?subscription=review&subscription=cancelled',
  '?subscription=review&code=secret', '?subscription=https%3A%2F%2Fother.test',
  '?error=access_denied&subscription=review']) {
  assert.equal(legacyCheckoutPath(bad), null, bad);
}
assert.throws(() => continuationPath('https://example.test'));
assert.match(PUBLIC_ANALYTICS_TOKEN, /^[a-f0-9]{32}$/i);
for (const path of ['/', '/en/', '/mapa/', '/en/mapa/']) {
  assert.equal(mayLoadPublicAnalytics(origin + path, null, false), true);
  assert.equal(mayLoadPublicAnalytics(origin + path, '1', false), false);
  assert.equal(mayLoadPublicAnalytics(origin + path, null, true), false);
}
for (const url of [
  origin + '/app/', origin + '/bienvenida/registro/', origin + '/en/welcome/review/',
  origin + '/?subscription=review', origin + '/?code=synthetic', origin + '/#access_token=synthetic',
  'https://preview.vetdosis-pro.pages.dev/', 'http://localhost:4321/', 'https://other.test/',
]) assert.equal(mayLoadPublicAnalytics(url, null, false), false, url);
console.log('Eight continuation routes, locale, safe navigation, old checkout returns, no activation, and public-only analytics verified.');
