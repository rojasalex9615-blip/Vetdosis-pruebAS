// Build using PUBLIC_RELEASE=1 and assemble these marketing files over the
// verified deployed production manifest, preserving /app and /android.
// Never include the editorial/moderation routes or their backend client JS.
import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
const src=path.resolve('dist'), out=path.resolve('dist-public');
assert.ok(!fs.existsSync(out), 'Use an empty dist-public directory');
const deny=/^\/(?:revista\/editorial|en\/journal\/editorial|comunidad\/moderacion|en\/community\/moderation)\//;
const privateScript=/^\/_astro\/(?:CommunityModeration|Community\.astro|Journal\.astro|community-auth)/;
function copy(dir){for(const item of fs.readdirSync(dir,{withFileTypes:true})){
 const f=path.join(dir,item.name), rel='/'+path.relative(src,f);
 if(item.isDirectory()){copy(f);continue;}
 if(deny.test(rel)||privateScript.test(rel))continue;
 const dest=path.join(out,rel);fs.mkdirSync(path.dirname(dest),{recursive:true});fs.copyFileSync(f,dest);
}}
assert.ok(fs.readFileSync(path.join(src,'comunidad/index.html'),'utf8').includes('EN PREPARACIÓN'),'Build with PUBLIC_RELEASE=1 first');
copy(src);
for(const file of ['comunidad/index.html','revista/index.html','en/community/index.html','en/journal/index.html']){
 const html=fs.readFileSync(path.join(out,file),'utf8');
 assert.ok(!/data-project|data-journal-create|data-community|checkout.stripe.com/.test(html),file);
}
console.log('Public marketing files prepared. Preserve existing app and APK manifest entries when deploying.');
