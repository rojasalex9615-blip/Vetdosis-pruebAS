import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {marketingRoutes} from '../src/marketing-routes.mjs';
import {mayLoadPublicAnalytics,cleanPublicAnalyticsUrl,PUBLIC_ANALYTICS_ORIGIN} from '../src/public-analytics.mjs';
const read=path=>readFileSync(new URL('../dist'+path+'index.html',import.meta.url),'utf8');
for(const [key,urls] of Object.entries(marketingRoutes)){
  if(key==='map'||key==='home'||key==='community-moderation'||key==='journal'||key==='journal-editor')continue;
  for(const [lang,path] of Object.entries(urls)){
    const html=read(path);
    assert.ok(html.includes('data-view="'+key+'"'),path);
    assert.ok(html.includes('<html lang="'+(lang==='en'?'en':'es-MX')+'"'),path);
    for(const [l,p] of Object.entries(urls))assert.ok(html.includes('hreflang="'+(l==='en'?'en':'es-MX')+'" href="'+PUBLIC_ANALYTICS_ORIGIN+p+'"'),path);
    assert.ok(html.includes('/app/?acceso=registro'),path);
    assert.ok(!html.includes('checkout.stripe.com'),path);
    assert.ok(html.includes('data-theme-toggle'),path);
    assert.equal(mayLoadPublicAnalytics(PUBLIC_ANALYTICS_ORIGIN+path,null,false),!['community','downloads'].includes(key),path);
    for(const suffix of ['?code=secret','?email=synthetic','?subscription=review','#access_token=synthetic'])
      assert.equal(cleanPublicAnalyticsUrl(PUBLIC_ANALYTICS_ORIGIN+path+suffix,null,false),null,path+suffix);
    assert.equal(mayLoadPublicAnalytics(PUBLIC_ANALYTICS_ORIGIN+path,'1',false),false,path);
    assert.equal(mayLoadPublicAnalytics(PUBLIC_ANALYTICS_ORIGIN+path,null,true),false,path);
    if(key==='demo'){assert.equal((html.match(/data-stage="[0-4]"/g)??[]).length,5);assert.ok(html.includes('data-restart'));assert.ok(html.includes('abstract')||html.includes('abstractas'));}
    if(key==='help'){assert.ok(html.includes('faq-list'));assert.ok(html.includes('mailto:provetdosis@gmail.com'));}
    if(key==='features'){assert.equal((html.match(/data-tool-group="/g)??[]).length,12);assert.ok(html.includes('data-category="review"'));}
    if(key==='plans'){assert.ok(html.includes('compare-grid'));assert.ok(html.includes('Crear cuenta gratis')||html.includes('Create a free account'));}
  }
}
const es=read('/'),en=read('/en/');
for(const html of [es,en,read('/campana/fb-grupo-01/')]){
  assert.ok(html.includes('data-carousel') || (html.includes('id="pigment-negative"') && html.includes('class="liquid-intro"')));
  assert.ok(html.includes('id="demo"')&&html.includes('id="ayuda"'));
  assert.ok(html.includes('/media/vetdosis-pro-comercial.mp4'));
  assert.ok(html.includes('data-abi="arm64-v8a"')||html.includes('data-abi="arm64"'));
  assert.ok(html.includes('data-theme-toggle'));
}
assert.deepEqual(read('/planes/').match(/\$[0-9,]+/g),read('/en/plans/').match(/\$[0-9,]+/g));
console.log('Redesign: eight static views EN/ES, navigation, demo, tools, plans, privacy and campaign compatibility.');

for (const [lang, path] of [['es','/'],['en','/en/']]) {
  const landing = read(path);
  assert.ok(landing.includes('data-carousel') && landing.includes('data-paw-frame'));
  assert.ok(landing.includes('id="areas"'));
  assert.ok(landing.includes('15') && landing.includes('30') && landing.includes('50') && landing.includes('100'));
  assert.ok(landing.includes('$0'));
  assert.ok(!landing.includes('checkout.stripe.com'));
  const plans=read(lang==='es'?'/planes/':'/en/plans/');
  for (const id of ['gratis','individual','completo','clinica','comparacion']) assert.ok(plans.includes('id="'+id+'"'));
}

for (const [lang,path,plan] of [['es','/','/planes/'],['en','/en/','/en/plans/']]) {
  const hero=read(path).match(/<section class="hero vd-hero"[\s\S]*?<\/section>/)?.[0];
  assert.ok(hero,lang+' has revised launch hero');
  assert.ok(hero.includes('class="vd-offer"') && hero.includes('class="vd-free"') && hero.includes('$0'),lang+' free offer shown in first section');
  assert.ok(hero.includes('class="vd-trial-preview"') && hero.includes(plan+'#completo'),lang+' trial information links to localized plan');
  assert.ok(hero.includes(lang==='es'?'PRÓXIMAMENTE':'COMING SOON') && hero.includes('15') && hero.includes('30') && hero.includes('50'),lang+' upcoming trial accurately labeled');
  assert.ok(hero.includes('class="vd-offer-status"') && hero.includes(lang==='es'?'todavía no están activos':'are not active yet'),lang+' no claim of active paid plans');
  assert.ok(hero.includes('class="button vd-reg"') && hero.includes('/app/?acceso=registro'),lang+' no-card signup CTA');
  assert.equal((hero.match(/data-slide="/g)??[]).length,3,lang+' three visible manual slide choices');
  assert.ok(hero.includes('data-carousel-prev') && hero.includes('data-carousel-next') && hero.includes('data-toggle'),lang+' accessible carousel controls');
  assert.ok(!hero.includes('checkout.stripe.com'),lang+' no checkout from hero');
}
console.log('Launch hero: bilingual free offer, marked preview, accessible carousel controls and unchanged auth routes.');
