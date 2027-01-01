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
if (existsSync(new URL('../dist/index.html',import.meta.url))) for (const slug of campaignSlugs) {
  const html = readFileSync(new URL('../dist/campana/'+slug+'/index.html',import.meta.url),'utf8');
  assert.ok(html.includes('name="robots" content="noindex, follow"'),slug);
  assert.ok(html.includes('name="referrer" content="no-referrer"'),slug);
  assert.ok(html.includes('/app/?acceso=registro'),slug);
  if (slug === 'product-hunt') {
    assert.ok(/<html[^>]*\blang="en"/.test(html), 'Product Hunt uses English landing');
    assert.ok(html.includes('https://vetdosis-pro.pages.dev/en/'), 'EN canonical');
    assert.ok(/\/app\/\?acceso=registro(?:&amp;|&)lang=en/.test(html), 'EN registration');
  }
  assert.ok(html.includes('static.cloudflareinsights.com/beacon.min.js'),slug);
}
console.log('Campaign analytics: eleven fixed landing routes, strip known parameters, privacy, fail closed.');
