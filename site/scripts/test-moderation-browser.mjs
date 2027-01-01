import assert from 'node:assert/strict';
import {readFileSync,statSync} from 'node:fs';
import {createServer} from 'node:http';
import {resolve,join,extname} from 'node:path';
const {PGlite}=await import(process.env.COMMUNITY_PGLITE_MODULE||'@electric-sql/pglite');
const {chromium}=await import(process.env.COMMUNITY_PLAYWRIGHT_MODULE||'playwright-core');
const db=new PGlite(),author='00000000-0000-0000-0000-000000000001',mod='00000000-0000-0000-0000-000000000002';
await db.exec(`create role anon;create role authenticated;create schema auth;create table auth.users(id uuid primary key,email_confirmed_at timestamptz,is_anonymous boolean);create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to anon,authenticated;insert into auth.users values('${author}',now(),false),('${mod}',now(),false);`);
for(const file of ['20261231_community_feedback_qa.sql','20261231_community_moderator_qa.sql'])await db.exec(readFileSync(new URL('../../supabase/proposed/'+file,import.meta.url),'utf8'));
await db.exec(`update vetdosis_community_internal.settings set enabled=true,moderation_enabled=true;insert into vetdosis_community_internal.qa_allowlist values('${author}',now()+interval '30 minutes');insert into vetdosis_community_internal.moderator_allowlist values('${mod}',now()+interval '30 minutes',null);insert into vetdosis_community_internal.posts(author_id,category,title,body) values('${author}','idea','Synthetic browser fixture','Fictitious post for local test only.')`);
const post=(await db.query('select id from vetdosis_community_internal.posts')).rows[0].id;
const base=resolve(new URL('../dist',import.meta.url).pathname);
const server=createServer((req,res)=>{try{let f=join(base,new URL(req.url,'http://127.0.0.1').pathname);if(statSync(f).isDirectory())f=join(f,'index.html');res.setHeader('content-type',({'.js':'text/javascript','.css':'text/css','.html':'text/html','.webp':'image/webp','.png':'image/png'})[extname(f)]||'application/octet-stream');res.end(readFileSync(f))}catch{res.writeHead(404);res.end()}});
await new Promise(r=>server.listen(0,'127.0.0.1',r));const url='http://127.0.0.1:'+server.address().port;
const browser=await chromium.launch({executablePath:process.env.COMMUNITY_CHROMIUM||undefined,args:['--no-sandbox']});
const context=await browser.newContext({viewport:{width:320,height:800}});
const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
const rpc={community_board:['select public.community_board() result',[]],
 community_moderation_queue:['select public.community_moderation_queue() result',[]],
 community_moderate:['select public.community_moderate($1,$2,$3,$4,$5,$6,$7) result',['kind','target_id','expected_moderation','expected_status','new_moderation','new_status','reason']]};
await context.route('https://wtrelwtztkddfktrfdpb.supabase.co/rest/v1/rpc/**',async route=>{
 const req=route.request(),headers={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*','Access-Control-Allow-Methods':'POST,OPTIONS'};
 if(req.method()==='OPTIONS'){await route.fulfill({status:200,headers});return}
 try{
  const token=req.headers().authorization,uid=token==='Bearer fictional-mod'?mod:token==='Bearer fictional-author'?author:'';
  await db.exec(`reset role;select set_config('request.jwt.claim.sub','${uid}',false);set role ${uid?'authenticated':'anon'}`);
  const [sql,keys]=rpc[new URL(req.url()).pathname.split('/').pop()],payload=req.postDataJSON();
  const result=(await db.query(sql,keys.map(k=>payload[k]))).rows[0].result;
  await route.fulfill({status:200,headers,contentType:'application/json',body:JSON.stringify(result)})
 }catch(e){await route.fulfill({status:400,headers,contentType:'application/json',body:JSON.stringify({message:e.message})})}
});
await page.goto(url+'/comunidad/');await page.locator('a[href="/comunidad/moderacion/"]').click();
await page.waitForFunction(()=>document.querySelector('[data-moderation-message]')?.textContent.includes('Inicia sesión'));
assert.equal(await page.locator('[data-moderation-panel]').isHidden(),true);
await page.evaluate(()=>localStorage.setItem('sb-wtrelwtztkddfktrfdpb-auth-token',JSON.stringify({access_token:'fictional-author',expires_at:Date.now()/1000+3600})));
await page.reload();await page.waitForFunction(()=>document.querySelector('[data-moderation-message]')?.textContent.includes('no tiene acceso'));assert.equal(await page.locator('[data-moderation-panel]').isHidden(),true);
await page.evaluate(()=>localStorage.setItem('sb-wtrelwtztkddfktrfdpb-auth-token',JSON.stringify({access_token:'fictional-mod',expires_at:Date.now()/1000+3600})));
await page.reload();await page.waitForFunction(()=>document.querySelector('[data-moderation-counts]').textContent.includes('1 publicaciones'));
assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
let form=page.locator('[data-moderation-kind=post] form');
await form.locator('select').nth(0).selectOption('published');await form.locator('select').nth(1).selectOption('review');await form.locator('input[type=checkbox]').check();await form.locator('button').click();await page.waitForFunction(()=>document.querySelector('[data-moderation-message]')?.textContent.includes('auditoría'));
await db.exec(`reset role;insert into vetdosis_community_internal.replies(post_id,author_id,body) values('${post}','${author}','Synthetic reply fixture')`);
await page.locator('[data-moderation-refresh]').click();await page.waitForFunction(()=>document.querySelector('[data-moderation-replies]').textContent.includes('Synthetic reply fixture'));
form=page.locator('[data-moderation-kind=reply] form');await form.locator('select').nth(0).selectOption('rejected');await form.locator('select').nth(1).selectOption('privacy');await form.locator('input[type=checkbox]').check();await form.locator('button').click();await page.waitForFunction(()=>document.querySelector('[data-moderation-message]')?.textContent.includes('auditoría')&&document.querySelector('[data-moderation-counts]').textContent.includes('0 respuestas'));
await page.locator('[data-moderation-filter=all]').click();assert.ok((await page.locator('[data-moderation-replies]').innerText()).includes('Rechazado'));
await page.locator('a[lang="en"]').click();await page.waitForFunction(()=>document.querySelector('[data-moderation-message]')?.textContent.includes('verified.'));
assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
await page.setViewportSize({width:1440,height:900});assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
await db.exec(`reset role;update vetdosis_community_internal.moderator_allowlist set revoked_at=now() where author_id='${mod}'`);
await page.locator('[data-moderation-refresh]').click();await page.waitForFunction(()=>document.querySelector('[data-moderation-message]')?.textContent.includes('does not have active'));assert.equal(await page.locator('[data-moderation-panel]').isHidden(),true);assert.equal(await page.locator('[data-moderation-posts]').innerText(),'');
await db.exec('reset role');assert.equal((await db.query('select count(*)::int n from vetdosis_community_internal.moderation_audit')).rows[0].n,2);
assert.deepEqual(errors,[]);console.log('Moderator browser passed: mobile 320px / desktop 1440px ES+EN, guest/ordinary denial, approve/status, reject reason, audit, revocation clears queue, local SQL only.');
await browser.close();await db.close();server.close();
