import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {mayLoadPublicAnalytics,PUBLIC_ANALYTICS_ORIGIN} from '../src/public-analytics.mjs';
const read=p=>readFileSync(new URL('../dist'+p+'index.html',import.meta.url),'utf8');
for(const [p,l,other] of [['/comunidad/moderacion/','es-MX','/en/community/moderation/'],['/en/community/moderation/','en','/comunidad/moderacion/']]){
 const h=read(p);assert.ok(h.includes('<html lang="'+l+'"'));assert.ok(h.includes('href="'+other+'"'));assert.ok(h.includes('noindex,nofollow'));assert.ok(h.includes('data-moderation-panel hidden'));assert.ok(!mayLoadPublicAnalytics(PUBLIC_ANALYTICS_ORIGIN+p,null,false));assert.ok(!h.includes('checkout.stripe.com'));
}
assert.ok(read('/comunidad/').includes('href="/comunidad/moderacion/"'));assert.ok(read('/en/community/').includes('href="/en/community/moderation/"'));
console.log('Moderator: localized restricted navigation, hidden queue and analytics exclusion verified.');
