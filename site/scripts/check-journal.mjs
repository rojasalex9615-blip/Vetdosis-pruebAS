import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {mayLoadPublicAnalytics,PUBLIC_ANALYTICS_ORIGIN} from '../src/public-analytics.mjs';
const read=p=>readFileSync(new URL('../dist'+p+'index.html',import.meta.url),'utf8');
for(const [p,locale,other,editorial] of [['/revista/','es-MX','/en/journal/',false],['/en/journal/','en','/revista/',false],['/revista/editorial/','es-MX','/en/journal/editorial/',true],['/en/journal/editorial/','en','/revista/editorial/',true]]){
 const page=read(p);assert.ok(page.includes('<html lang="'+locale+'"'));assert.ok(page.includes('href="'+other+'"'));assert.ok(page.includes('noindex,nofollow'));assert.ok(page.includes('data-editorial="'+editorial+'"'));assert.ok(page.includes('data-journal-content'));assert.ok(!mayLoadPublicAnalytics(PUBLIC_ANALYTICS_ORIGIN+p,null,false));if(editorial)assert.ok(page.includes('data-journal-create hidden'));
}
assert.ok(read('/').includes('href="/revista/"'));assert.ok(read('/en/').includes('href="/en/journal/"'));
for (const p of ['/comunidad/','/en/community/']) assert.ok(read(p).includes('value="debate"')&&read(p).includes('data-filter="debate"'));
console.log('Journal: four localized routes, restricted editorial, no analytics, Debate category and navigation checked.');
