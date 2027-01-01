// Local browser and database fixture; no network or real users.
import assert from 'node:assert/strict';
import {readFileSync,statSync} from 'node:fs';
import {createServer} from 'node:http';
import {resolve,join,extname} from 'node:path';
const {PGlite}=await import(process.env.COMMUNITY_PGLITE_MODULE||'@electric-sql/pglite');
const {chromium}=await import(process.env.COMMUNITY_PLAYWRIGHT_MODULE||'playwright-core');
const db=new PGlite(), u='00000000-0000-0000-0000-000000000001';
await db.exec(`create role anon; create role authenticated; create schema auth;
create table auth.users(id uuid primary key,email_confirmed_at timestamptz,is_anonymous boolean);
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
grant usage on schema auth to anon, authenticated;
insert into auth.users values('${u}',now(),false);`);
await db.exec(readFileSync(new URL('../../supabase/proposed/20261231_community_feedback_qa.sql',import.meta.url),'utf8'));
await db.exec(`update vetdosis_community_internal.settings set enabled=true;insert into vetdosis_community_internal.qa_allowlist values('${u}',now()+interval '1 hour')`);
const base=resolve(new URL('../dist',import.meta.url).pathname);
const server=createServer((req,res)=>{try{let f=join(base,new URL(req.url,'http://127.0.0.1').pathname);if(statSync(f).isDirectory())f=join(f,'index.html');res.setHeader('content-type',({'.js':'text/javascript','.css':'text/css','.html':'text/html','.webp':'image/webp','.png':'image/png'})[extname(f)]||'application/octet-stream');res.end(readFileSync(f))}catch{res.writeHead(404);res.end()}});
await new Promise(r=>server.listen(0,'127.0.0.1',r));const url='http://127.0.0.1:'+server.address().port;
const browser=await chromium.launch({executablePath:process.env.COMMUNITY_CHROMIUM||undefined,args:['--no-sandbox']});
const context=await browser.newContext({viewport:{width:320,height:800}});
const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
let calls=0;
const rpc={
 community_board:['select public.community_board() result',[]],
 community_post:['select public.community_post($1,$2,$3,$4) result',['category','title','body','acknowledged']],
 community_reply:['select public.community_reply($1,$2,$3) result',['post_id','body','acknowledged']],
 community_vote:['select public.community_vote($1,$2) result',['post_id','desired']],
 community_rate:['select public.community_rate($1) result',['stars']]
};
await context.route('https://wtrelwtztkddfktrfdpb.supabase.co/rest/v1/rpc/**',async route=>{
 const req=route.request(), headers={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*','Access-Control-Allow-Methods':'POST,OPTIONS'};
 if(req.method()==='OPTIONS'){await route.fulfill({status:200,headers});return}
 try{
  calls++;const signed=req.headers().authorization==='Bearer fictional-qa';
  await db.exec(`reset role;select set_config('request.jwt.claim.sub','${signed?u:''}',false);set role ${signed?'authenticated':'anon'}`);
  const [sql,keys]=rpc[new URL(req.url()).pathname.split('/').pop()], payload=req.postDataJSON();
  const result=(await db.query(sql,keys.map(k=>payload[k]))).rows[0].result;
  await route.fulfill({status:200,headers,contentType:'application/json',body:JSON.stringify(result)})
 }catch(e){await route.fulfill({status:400,headers,contentType:'application/json',body:JSON.stringify({message:e.message})})}
});
await page.goto(url+'/');await page.locator('.more-menu summary').click();await page.locator('.more-links a[href="/comunidad/"]').click();
await page.waitForFunction(()=>document.querySelector('[data-message]').textContent.includes('Publicaciones revisadas'));
assert.equal(await page.locator('[data-post] fieldset').evaluate(f=>f.disabled),true);
assert.equal(await page.locator('[data-posts]').innerText(),'Aún no hay publicaciones en esta categoría.');
assert.ok((await page.locator('.community-support').getAttribute('href')).startsWith('mailto:'));
assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
await page.evaluate(()=>localStorage.setItem('flutter.sb-wtrelwtztkddfktrfdpb-auth-token',JSON.stringify(JSON.stringify({access_token:'fictional-qa',expires_at:Date.now()/1000+3600}))));
await page.reload();await page.waitForFunction(()=>!document.querySelector('[data-post] fieldset').disabled);
await page.locator('[name=title]').fill('Fictional QA');await page.locator('[name=body]').fill('Synthetic report from local browser.');await page.locator('[name=acknowledged]').check();await page.locator('[data-post] button').click();
await page.waitForFunction(()=>document.querySelector('[data-posts]').textContent.includes('Pendiente de moderación'));assert.ok((await page.locator('[data-message]').innerText()).includes('revisión'));
await page.evaluate(()=>localStorage.removeItem('flutter.sb-wtrelwtztkddfktrfdpb-auth-token'));await page.reload();
await page.waitForFunction(()=>document.querySelector('[data-posts]').textContent.includes('Aún no hay'));assert.equal(await page.locator('.community-post').count(),0);
await db.exec("reset role;update vetdosis_community_internal.posts set moderation='published',status='review'");
await page.reload();await page.waitForFunction(()=>document.querySelector('[data-posts]').textContent.includes('Fictional QA'));
assert.equal(await page.locator('.community-post button').isDisabled(),true);
await page.evaluate(()=>localStorage.setItem('sb-wtrelwtztkddfktrfdpb-auth-token',JSON.stringify({access_token:'fictional-qa',expires_at:Date.now()/1000+3600})));
await page.reload();await page.waitForFunction(()=>!document.querySelector('[data-post] fieldset').disabled);
await page.locator('.community-post button[aria-pressed]').click();await page.waitForFunction(()=>document.querySelector('.community-post button[aria-pressed]').textContent.includes('1'));
await page.locator('[name=stars][value="4"]').check();await page.locator('[data-rate] button').click();await page.waitForFunction(()=>document.querySelector('[data-rating]').textContent.includes('4'));
await page.locator('.community-reply-form textarea').fill('Synthetic answer');await page.locator('.community-reply-form input').check();await page.locator('.community-reply-form button').click();await page.waitForFunction(()=>document.querySelector('.community-reply')?.textContent.includes('Synthetic answer'));
await page.locator('[data-filter=idea]').click();assert.equal(await page.locator('.community-post').count(),0);
await page.locator('[data-filter=all]').click();await page.locator('a[lang="en"]').click();await page.waitForFunction(()=>document.querySelector('[data-message]').textContent.includes('Reviewed posts'));
assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
await page.setViewportSize({width:1440,height:900});assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
assert.deepEqual(errors,[]);assert.ok(calls>8);
console.log('Browser flow passed: home navigation, mobile 320px and desktop 1440px, anonymous read, pending private, admin approval, votes, stars, replies, filters, locale. Local DB only.');
await browser.close();await db.close();server.close();
