import assert from 'node:assert/strict';
import { readFileSync, existsSync } from 'node:fs';
import { campaignLanguage, campaignSlugs, cleanPublicAnalyticsUrl, mayLoadPublicAnalytics, PUBLIC_ANALYTICS_ORIGIN as origin } from '../src/public-analytics.mjs';

assert.deepEqual(campaignSlugs, ['product-hunt', 'reddit', 'fb-pagina', ...Array.from({length:8}, (_, i) => `fb-grupo-${String(i + 1).padStart(2, '0')}`)]);
assert.equal(campaignLanguage('product-hunt'), 'en');
assert.equal(campaignLanguage('reddit'), 'es');
assert.equal(campaignLanguage('fb-pagina'), 'es');
const productHunt = origin + '/campana/product-hunt/';
assert.equal(cleanPublicAnalyticsUrl(productHunt+'?ref=producthunt&utm_source=synthetic',null,false),productHunt);
assert.equal(mayLoadPublicAnalytics(productHunt+'?ref=producthunt',null,false),false);
for (const suffix of ['?ref=unknown','?ref=producthunt&ref=producthunt','?ref=producthunt&email=synthetic','?ref=producthunt#token']) assert.equal(cleanPublicAnalyticsUrl(productHunt+suffix,null,false),null);
assert.equal(cleanPublicAnalyticsUrl(origin+'/campana/reddit/?ref=producthunt',null,false),null);
assert.equal(new Set(campaignSlugs).size, campaignSlugs.length);
for (const path of ['/', '/en/', '/mapa/', '/en/mapa/', '/herramientas/', '/planes/', '/ayuda/', '/demo/', '/en/features/', '/en/plans/', '/en/help/', '/en/demo/', ...campaignSlugs.map(s=>'/campana/'+s+'/')]) {
  const base = origin + path;
  assert.equal(mayLoadPublicAnalytics(base, null, false), true);
  const noisy = base + '?fbclid=synthetic&utm_source=facebook&utm_campaign=synthetic';
  assert.equal(cleanPublicAnalyticsUrl(noisy, null, false), base);
  assert.equal(mayLoadPublicAnalytics(noisy, null, false), false, 'strip before loading');
  for (const suffix of ['?code=synthetic','?subscription=review','?fbclid=synthetic&email=synthetic','?#access_token=synthetic','#descargas']) {
    assert.equal(cleanPublicAnalyticsUrl(base + suffix, null, false), null, suffix);
  }
  assert.equal(cleanPublicAnalyticsUrl(base, '1', false), null);
  assert.equal(cleanPublicAnalyticsUrl(base, null, true), null);
}
for(const url of [origin+'/app/', origin+'/bienvenida/registro/', origin+'/en/welcome/review/', origin+'/campana/unknown/', origin+'/demo/patient/', origin+'/en/plans/checkout/', 'https://preview.vetdosis-pro.pages.dev/']) assert.equal(cleanPublicAnalyticsUrl(url,null,false),null,url);
// Parse the attributes of the actual generated tags; do not mistake an
// alternate-language link or a pricing CTA for the canonical/closing CTA.
function decodeAttribute(value) {
  return value.replace(/&(?:amp|#0*38|#x0*26);/gi, '&');
}
function attribute(tag, name) {
  const match = tag.match(new RegExp('\\s' + name + '\\s*=\\s*(?:"([^"]*)"|\\\'([^\\\']*)\\\')', 'i'));
  return match ? decodeAttribute(match[1] ?? match[2]) : null;
}
function registrationLinks(html, label) {
  return [...html.matchAll(/<a\b[^>]*>([\s\S]*?)<\/a>/gi)]
    .filter(match => match[1].replace(/<[^>]*>/g, '').trim() === label)
    .map(match => attribute(match[0].match(/^<a\b[^>]*>/i)[0], 'href'));
}
function checkEnglishCampaign(html) {
  const canonical = [...html.matchAll(/<link\b[^>]*>/gi)]
    .map(match => match[0])
    .filter(tag => attribute(tag, 'rel') === 'canonical');
  assert.equal(canonical.length, 1, 'Exactly one canonical element');
  assert.equal(attribute(canonical[0], 'href'), origin + '/en/', 'EN canonical');
  const closing = [...html.matchAll(/<section\b[^>]*>[\s\S]*?<\/section>/gi)]
    .filter(match => attribute(match[0].match(/^<section\b[^>]*>/i)[0], 'id') === 'acceso');
  assert.equal(closing.length, 1, 'Exactly one closing access section');
  const expected = '/app/?acceso=registro&lang=en';
  assert.deepEqual(registrationLinks(closing[0][0], 'Create account'), [expected], 'EN closing registration');
  const pricing = registrationLinks(html, 'Create a free account →');
  assert.ok(pricing.length > 0, 'Pricing registration links exist');
  for (const href of pricing) assert.equal(href, expected, 'EN pricing registration');
}

// Regression fixtures: unrelated correct links must not conceal broken targets.
const fixture = '<link rel="alternate" href="' + origin + '/en/">' +
  '<link rel="canonical" href="' + origin + '/en/">' +
  '<a href="/app/?acceso=registro&amp;lang=en">Create a free account →</a>' +
  '<section id="acceso"><a href="/app/?acceso=registro&#38;lang=en">Create account</a></section>';
checkEnglishCampaign(fixture);
assert.throws(() => checkEnglishCampaign(fixture.replace('<link rel="canonical" href="' + origin + '/en/">', '')));
assert.throws(() => checkEnglishCampaign(fixture.replace('rel="canonical" href="' + origin + '/en/"', 'rel="canonical" href="' + origin + '/"')));
assert.throws(() => checkEnglishCampaign(fixture.replace('registro&#38;lang=en', 'registro')));
assert.throws(() => checkEnglishCampaign(fixture.replace('registro&amp;lang=en', 'registro')));
checkEnglishCampaign(fixture.replace('registro&#38;lang=en', 'registro&#x26;lang=en'));

if (existsSync(new URL('../dist/index.html',import.meta.url))) for (const slug of campaignSlugs) {
  const html = readFileSync(new URL('../dist/campana/'+slug+'/index.html',import.meta.url),'utf8');
  assert.ok(html.includes('name="robots" content="noindex, follow"'),slug);
  assert.ok(html.includes('name="referrer" content="no-referrer"'),slug);
  assert.ok(html.includes('/app/?acceso=registro'),slug);
  if (slug === 'product-hunt') {
    assert.ok(/<html[^>]*\blang="en"/.test(html), 'Product Hunt uses English landing');
    checkEnglishCampaign(html);
  }
  assert.ok(html.includes('static.cloudflareinsights.com/beacon.min.js'),slug);
}
console.log('Campaign analytics: eleven fixed landing routes, strip known parameters, privacy, fail closed.');
