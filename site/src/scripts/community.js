const root=document.querySelector('[data-community]');
if (root) {
const en=document.documentElement.lang==='en', t=(es,english)=>en?english:es;
const q=s=>root.querySelector(s), msg=(s)=>q('[data-message]').textContent=s;
const endpoint=root.dataset.project, key=root.dataset.key;
const allowed=location.hostname==='vetdosis-registro-qa.pages.dev'||['localhost','127.0.0.1'].includes(location.hostname);
const configured=allowed && endpoint==='https://wtrelwtztkddfktrfdpb.supabase.co' && key && (key.startsWith('sb_publishable_')||key.split('.').length===3);
const category={bug:t('🐛 Error','🐛 Bug'),idea:t('💡 Idea','💡 Idea'),opinion:t('💬 Opinión','💬 Feedback')};
const status={received:t('Recibido','Received'),review:t('En revisión','In review'),resolved:t('Resuelto','Resolved')};
const moderation={pending:t('Pendiente de moderación · solo tú','Awaiting moderation · only you'),rejected:t('No publicado · solo tú','Not published · only you')};
let board=null, filter='all', busy=false;
function sessionToken(){
 if (!configured) return null;
 for(const name of ['sb-wtrelwtztkddfktrfdpb-auth-token','flutter.sb-wtrelwtztkddfktrfdpb-auth-token']){
  try{
   let s=JSON.parse(localStorage.getItem(name)||'null');
   if(typeof s==='string')s=JSON.parse(s);
   if(s?.access_token && Number(s.expires_at)*1000>Date.now()+10000)return s.access_token;
  }catch{}
 }
 return null;
}
async function rpc(name,payload,write=false){
 if(!configured)throw new Error('disabled');
 const token=sessionToken();
 if(write&&!token)throw new Error('login');
 const headers={'apikey':key,'Content-Type':'application/json'};
 if(token)headers.Authorization='Bearer '+token;
 const res=await fetch(endpoint+'/rest/v1/rpc/'+name,{method:'POST',headers,body:JSON.stringify(payload),referrerPolicy:'no-referrer',cache:'no-store'});
 if(!res.ok){const out=await res.json().catch(()=>({}));if(res.status===401||res.status===403)throw new Error('login');if(out.message==='community_rate_limited')throw new Error('rate');throw new Error('unavailable');}
 return res.json();
}
function el(tag,content){const x=document.createElement(tag);if(content!==undefined)x.textContent=content;return x}
function render(){
 const enabled=board?.enabled===true, signed=enabled&&board?.signed_in===true;
 for(const f of root.querySelectorAll('[data-requires-account]'))f.disabled=!signed;
 q('[data-session]').textContent=signed?t('Sesión QA de VetDosis reconocida.','VetDosis QA session recognized.'):t('Entra en VetDosis y vuelve aquí en esta misma ventana. El acceso de escritura está limitado a QA. No necesitas una cuenta para leer.','Sign in to VetDosis and return here in the same browser. Writing is limited to QA. No account needed to read.');
 const n=Number(board?.rating_count||0), average=board?.rating_average;
 q('[data-rating]').textContent=n?String(average)+' / 5 ★':'—';
 q('[data-rating-count]').textContent=n?String(n)+' '+t('valoraciones','ratings'):t('Aún no hay valoraciones.','No ratings yet.');
 for(const radio of root.querySelectorAll('[name=stars]'))radio.checked=Number(radio.value)===Number(board?.my_rating);
 const list=q('[data-posts]'); list.replaceChildren();
 if(!enabled)return;
 const posts=(board.posts||[]).filter(p=>filter==='all'||p.category===filter);
 if(!posts.length){list.append(el('p',t('Aún no hay publicaciones en esta categoría.','No posts in this category yet.')));return}
 for(const p of posts){
  const card=el('article');card.className='community-post';
  const meta=el('div');meta.className='community-post-meta';meta.append(el('span',category[p.category]||''),el('span',status[p.status]||''));
  if(p.moderation!=='published')meta.append(el('span',moderation[p.moderation]||''));
  card.append(meta,el('h3',p.title),el('p',p.body));
  const time=el('small',new Date(p.created_at).toLocaleDateString(en?'en-US':'es-MX'));card.append(time,el('br'));
  if(p.moderation==='published'){
   const vote=el('button',t('▲ Votos: ','▲ Votes: ')+p.votes);vote.type='button';vote.disabled=!signed;vote.setAttribute('aria-pressed',String(p.voted));vote.addEventListener('click',()=>mutate('community_vote',{post_id:p.id,desired:!p.voted}));card.append(vote);
  }
  for(const r of (p.replies||[])){const reply=el('div');reply.className='community-reply';reply.append(el('p',r.body));if(r.moderation!=='published')reply.append(el('small',moderation[r.moderation]||''));card.append(reply)}
  if(signed&&p.moderation==='published'){
   const form=el('form');form.className='community-reply-form';
   const label=el('label',t('Responder','Reply'));const body=el('textarea');body.required=true;body.minLength=4;body.maxLength=1000;body.rows=2;label.append(body);
   const check=el('input');check.type='checkbox';check.required=true;const ack=el('label',t(' Sin información clínica o personal',' No clinical or personal information'));ack.prepend(check);
   const submit=el('button',t('Enviar respuesta para revisión','Submit reply for review'));submit.type='submit';form.append(label,ack,submit);
   form.addEventListener('submit',async e=>{e.preventDefault();await mutate('community_reply',{post_id:p.id,body:body.value,acknowledged:check.checked},form)});card.append(form);
  }
  list.append(card);
 }
}
async function load(notice=''){
 try{board=await rpc('community_board',{});render();msg(board.enabled?(notice||t('Publicaciones revisadas. Puedes filtrar por categoría.','Reviewed posts. Filter by category.')):t('Comunidad en preparación. Aún no está habilitada.','Community in preparation. Not enabled yet.'));}
 catch(e){board=null;render();msg(e.message==='login'?t('Tu sesión caducó. Vuelve a iniciar sesión.','Your session expired. Sign in again.'):t('Comunidad en preparación o temporalmente no disponible.','Community in preparation or temporarily unavailable.'));}
}
async function mutate(name,payload,form){
 if(busy)return;busy=true;
 try{await rpc(name,payload,true);form?.reset();await load(name==='community_post'||name==='community_reply'?t('Enviado para revisión. Aún no es público.','Submitted for review. Not public yet.'):t('Guardado.','Saved.'));}
 catch(e){msg(e.message==='rate'?t('Alcanzaste el límite temporal. Intenta más tarde.','Temporary limit reached. Try later.'):e.message==='login'?t('Tu sesión caducó. Inicia sesión y conserva tu texto.','Session expired. Sign in again and keep your text.'):t('No se guardó. Revisa los campos y vuelve a intentar.','Not saved. Check the fields and try again.'));}
 finally{busy=false}
}
q('[data-post]').addEventListener('submit',e=>{e.preventDefault();const f=e.currentTarget,d=new FormData(f);mutate('community_post',{category:d.get('category'),title:d.get('title'),body:d.get('body'),acknowledged:d.has('acknowledged')},f)});
q('[data-rate]').addEventListener('submit',e=>{e.preventDefault();const f=e.currentTarget,d=new FormData(f);mutate('community_rate',{stars:Number(d.get('stars'))})});
q('[data-reload]').addEventListener('click',()=>load());
for(const button of root.querySelectorAll('[data-filter]'))button.addEventListener('click',()=>{filter=button.dataset.filter;for(const b of root.querySelectorAll('[data-filter]'))b.setAttribute('aria-pressed',String(b===button));render()});
const toggle=document.querySelector('[data-theme-toggle]');if(toggle){toggle.hidden=false;const sync=()=>toggle.setAttribute('aria-pressed',String(document.body.dataset.theme==='dark'));sync();toggle.addEventListener('click',()=>{document.body.dataset.theme=document.body.dataset.theme==='dark'?'light':'dark';try{localStorage.setItem('vetdosis-marketing-theme',document.body.dataset.theme)}catch{}sync()})}
load();
}
