import assert from 'node:assert/strict';
import {readFileSync,statSync} from 'node:fs';
import {createServer} from 'node:http';
import {resolve,join,extname} from 'node:path';
const {PGlite}=await import(process.env.COMMUNITY_PGLITE_MODULE||'@electric-sql/pglite');
const {chromium}=await import(process.env.COMMUNITY_PLAYWRIGHT_MODULE||'playwright-core');
const db=new PGlite(),author='00000000-0000-0000-0000-000000000001',editor='00000000-0000-0000-0000-000000000002',reviewer='00000000-0000-0000-0000-000000000003';
await db.exec(`create role anon;create role authenticated;create schema auth;create table auth.users(id uuid primary key,email_confirmed_at timestamptz,is_anonymous boolean);create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to anon,authenticated;insert into auth.users values('${author}',now(),false),('${editor}',now(),false),('${reviewer}',now(),false);`);
for(const file of ['20261231_community_feedback_qa.sql','20261231_community_moderator_qa.sql','20261231_revista_debate_qa.sql'])await db.exec(readFileSync(new URL('../../supabase/proposed/'+file,import.meta.url),'utf8'));
await db.exec('update vetdosis_community_internal.settings set enabled=true, moderation_enabled=true,journal_enabled=true');
const [c1,c2,c3,c4]=(await db.query("insert into vetdosis_community_internal.journal_credits(display_name,credit_kind,evidence) values ('QA Contributor','human','Fictional identity'),('QA Editor','human','Fictional identity'),('QA Reviewer','human','Fictional credentials'),('QA Model','model','Local synthetic credit') returning id")).rows.map(x=>x.id);
await db.exec(`insert into vetdosis_community_internal.journal_allowlist values('${author}','contributor','${c1}',now()+interval '1 hour',null),('${editor}','editor','${c2}',now()+interval '1 hour',null),('${reviewer}','clinical_reviewer','${c3}',now()+interval '1 hour',null);insert into vetdosis_community_internal.qa_allowlist values('${author}',now()+interval '1 hour');`);
const base=resolve(new URL('../dist',import.meta.url).pathname);
const server=createServer((req,res)=>{try{let f=join(base,new URL(req.url,'http://127.0.0.1').pathname);if(statSync(f).isDirectory())f=join(f,'index.html');res.setHeader('content-type',({'.js':'text/javascript','.css':'text/css','.html':'text/html','.webp':'image/webp','.png':'image/png'})[extname(f)]||'application/octet-stream');res.end(readFileSync(f))}catch{res.writeHead(404);res.end()}});
await new Promise(r=>server.listen(0,'127.0.0.1',r));const url='http://127.0.0.1:'+server.address().port;
const browser=await chromium.launch({executablePath:process.env.COMMUNITY_CHROMIUM||undefined,args:['--no-sandbox']});
const context=await browser.newContext({viewport:{width:320,height:800}});const page=await context.newPage();const errors=[];page.on('pageerror',e=>errors.push(e.message));
const rpc={journal_public:['select public.journal_public($1) result',['article_id']],journal_workspace:['select public.journal_workspace() result',[]],journal_create:['select public.journal_create($1,$2,$3,$4,$5,$6,$7,$8) result',['role','credit_id','origin_url','lang','title','body','sources','editorial_edit']],journal_transition:['select public.journal_transition($1,$2,$3,$4,$5) result',['role','article_id','expected_revision','action','acknowledged']],journal_note:['select public.journal_note($1,$2,$3,$4) result',['role','article_id','body','acknowledged']],community_reply:['select public.community_reply($1,$2,$3) result',['post_id','body','acknowledged']],community_board:['select public.community_board() result',[]]};
await context.route('https://wtrelwtztkddfktrfdpb.supabase.co/rest/v1/rpc/**',async route=>{
 const req=route.request(),headers={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*','Access-Control-Allow-Methods':'POST,OPTIONS'};
 if(req.method()==='OPTIONS'){await route.fulfill({status:200,headers});return}
 try{
  const token=req.headers().authorization,uid=token==='Bearer fictional-editor'?editor:token==='Bearer fictional-author'?author:token==='Bearer fictional-reviewer'?reviewer:'';
  await db.exec(`reset role;select set_config('request.jwt.claim.sub','${uid}',false);set role ${uid?'authenticated':'anon'}`);
  const [sql,keys]=rpc[new URL(req.url()).pathname.split('/').pop()],payload=req.postDataJSON();const result=(await db.query(sql,keys.map(k=>payload[k]))).rows[0].result;
  await route.fulfill({status:200,headers,contentType:'application/json',body:JSON.stringify(result)})
 }catch(e){await route.fulfill({status:400,headers,contentType:'application/json',body:JSON.stringify({message:e.message})})}
});
async function token(role){await page.evaluate(r=>{const key='sb-wtrelwtztkddfktrfdpb-auth-token';if(r)localStorage.setItem(key,JSON.stringify({access_token:'fictional-'+r,expires_at:Date.now()/1000+3600}));else localStorage.removeItem(key)},role)}
async function message(str){await page.waitForFunction(s=>document.querySelector('[data-journal-message]')?.textContent.includes(s),str)}
async function content(str){await page.waitForFunction(s=>document.querySelector('[data-journal-content]')?.textContent.includes(s),str)}
await page.goto(url+'/');await page.locator('.more-menu summary').click();await page.locator('.more-links a[href="/revista/"]').click();
await content('Aún no hay artículos');assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
await page.locator('a[href="/revista/editorial/"]').click();await message('Inicia sesión');assert.equal(await page.locator('[data-journal-create]').isHidden(),true);
await token('editor');await page.reload();await message('verificado');
let f=page.locator('[data-journal-create] form');await f.locator('[name=credit_id]').selectOption(c4);await f.locator('[name=origin_url]').fill('https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/issues/31#issuecomment-123');await f.locator('[name=editorial_edit]').check();await f.locator('[name=title]').fill('Synthetic veterinary article');await f.locator('[name=body]').fill('Fictional article for local test only. No clinical claims.');await f.locator('[name=sources]').fill('Synthetic source https://example.invalid/reference');await f.locator('[name=ack]').check();await f.locator('button').click();await content('Synthetic veterinary article');
assert.ok((await page.locator('[data-journal-content]').innerText()).includes('QA Model'));
let card=page.locator('[data-journal-content] article');let action=card.locator('form').filter({has:page.locator('[name=action]')});
await action.locator('[name=ack]').check();await action.locator('button').click();await content('En revisión');
action=card.locator('form').filter({has:page.locator('[name=action]')});await action.locator('[name=action]').selectOption({label:'Verificar autoría, fuentes y contenido'});await action.locator('[name=ack]').check();await action.locator('button').click();await content('Verificación editorial: ✓');
let note=card.locator('form').filter({has:page.locator('[name=role]')});await note.locator('[name=body]').fill('Fictional private editorial note');await note.locator('[name=ack]').check();await note.locator('button').click();await content('Fictional private editorial note');
await token(null);await page.goto(url+'/revista/');await content('Aún no hay artículos');
await token('reviewer');await page.goto(url+'/revista/editorial/');await content('Synthetic veterinary article');card=page.locator('[data-journal-content] article');action=card.locator('form').filter({has:page.locator('[name=action]')});await action.locator('[name=ack]').check();await action.locator('button').click();await content('Revisión clínica: ✓ QA Reviewer');
await token('editor');await page.reload();await content('Revisión clínica: ✓ QA Reviewer');card=page.locator('[data-journal-content] article');action=card.locator('form').filter({has:page.locator('[name=action]')});await action.locator('[name=action]').selectOption({label:'Publicar artículo revisado'});await action.locator('[name=ack]').check();await action.locator('button').click();await content('Publicado');
await token(null);await page.goto(url+'/revista/');await content('Synthetic veterinary article');await page.locator('[data-journal-content] a').click();await content('Revisión clínica: QA Reviewer');const publicText=await page.locator('[data-journal-content]').innerText();assert.ok(publicText.includes('QA Model')&&publicText.includes('QA Editor')&&publicText.includes('Con edición editorial')&&publicText.includes('https://example.invalid/reference'));assert.ok(!publicText.includes('Fictional private')&&!publicText.includes('issuecomment-123'));
await token('author');await page.reload();await content('Comentarios públicos');f=page.locator('[data-journal-content] form');await f.locator('[name=body]').fill('Synthetic pending public reply');await f.locator('[name=ack]').check();await f.locator('button').click();await content('Synthetic pending public reply');
await token(null);await page.reload();await content('Aún no hay comentarios');assert.ok(!(await page.locator('[data-journal-content]').innerText()).includes('Synthetic pending'));
await page.locator('a[lang="en"]').click();await content('Clinical review: QA Reviewer');assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));await page.setViewportSize({width:1440,height:900});assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
await page.goto(url+'/en/community/');await page.locator('[data-filter=debate]').click();await page.waitForFunction(()=>document.querySelector('[data-posts]')?.textContent.includes('Synthetic veterinary article'));
assert.deepEqual(errors,[]);console.log('Journal browser: home -> empty public list, restricted editorial, credited imported draft/recognized edits, editorial verification, private note, independent review, publication, public references/credits, moderated pending comment, Debate, ES/EN mobile 320px and desktop 1440px passed; local SQL only.');
await browser.close();await db.close();server.close();
