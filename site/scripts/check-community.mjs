import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {mayLoadPublicAnalytics,PUBLIC_ANALYTICS_ORIGIN} from '../src/public-analytics.mjs';
const read=p=>readFileSync(new URL('../dist'+p+'index.html',import.meta.url),'utf8');
for(const [path,locale,other] of [['/comunidad/','es-MX','/en/community/'],['/en/community/','en','/comunidad/']]){
 const page=read(path);
 assert.ok(page.includes('<html lang="'+locale+'"'));
 assert.ok(page.includes('href="'+other+'"'));
 assert.ok(page.includes('mailto:provetdosis@gmail.com'));
 assert.ok(page.includes('data-post')&&page.includes('data-rate')&&page.includes('data-posts'));
 assert.ok(page.includes('disabled data-requires-account'));
 assert.ok(page.includes('noindex,nofollow'));
 assert.ok(!mayLoadPublicAnalytics(PUBLIC_ANALYTICS_ORIGIN+path,null,false));
 assert.ok(!page.includes('checkout.stripe.com'));
 assert.ok(page.includes('data-theme-toggle'));
}
assert.ok(read('/').includes('href="/comunidad/"'));
assert.ok(read('/en/').includes('href="/en/community/"'));
assert.ok(read('/bienvenida/registro/').includes('href="/comunidad/"'));
assert.ok(read('/en/welcome/registration/').includes('href="/en/community/"'));
console.log('Community: two localized routes, registration recovery, QA-only default forms, public privacy exclusion, no purchase links.');
