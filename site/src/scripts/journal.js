import {communityClient} from './community-auth.js';
const root=document.querySelector('[data-journal]');
if(root){
const en=document.documentElement.lang==='en',t=(es,eng)=>en?eng:es,q=s=>root.querySelector(s),{rpc}=communityClient(root),editorial=root.dataset.editorial==='true';
const label={draft:t('Borrador privado','Private draft'),review:t('En revisión','Under review'),published:t('Publicado','Published'),withdrawn:t('Retirado','Withdrawn'),contributor:t('Colaborador','Contributor'),editor:t('Editor','Editor'),clinical_reviewer:t('Revisor clínico','Clinical reviewer')};
const alert=s=>q('[data-journal-message]').textContent=s;
const content=q('[data-journal-content]');let busy=false;
let articleId=new URLSearchParams(location.search).get('article');
if(!articleId||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(articleId))articleId=null;
if(articleId&&!editorial)for(const link of document.querySelectorAll('.language-selector a'))link.href=link.getAttribute('href')+'?article='+articleId;
function el(tag,txt){const n=document.createElement(tag);if(txt!==undefined)n.textContent=txt;return n}
function button(txt){const b=el('button',txt);b.type='submit';b.className='button';return b}
function field(form,title,name,type,max,min,value=''){const l=el('label',title),i=el(type==='textarea'?'textarea':'input');if(type!=='textarea')i.type=type;i.name=name;i.maxLength=max;if(min)i.minLength=min;i.value=value;i.required=true;if(type==='textarea')i.rows=name==='body'?6:3;l.append(i);form.append(l);return i}
function choice(form,title,name,values,val){const l=el('label',title),s=el('select');s.name=name;for(const [v,text]of Object.entries(values)){const o=el('option',text);o.value=v;s.append(o)}if(val)s.value=val;s.required=true;l.append(s);form.append(l);return s}
function acknowledge(form,txt){const l=el('label',txt),c=el('input');c.type='checkbox';c.required=true;c.name='ack';l.className='community-check';l.prepend(c);form.append(l);return c}
function clear(){content.replaceChildren();const c=q('[data-journal-create]');if(c){c.hidden=true;c.replaceChildren()}}
function err(e){return ({
 forbidden:t('Esta cuenta no tiene acceso editorial vigente.','This account has no active editorial access.'),
 login:t('Inicia sesión en VetDosis y vuelve en esta ventana.','Sign into VetDosis and return in this browser.'),
 review:t('Falta la revisión clínica independiente o la verificación editorial vigente.','Current independent clinical or editorial review is missing.'),
 independent:t('La revisión clínica debe ser independiente del autor/editor que verificó.','Clinical review must be independent from the uploader and verifying editor.'),
 origin:t('Se necesita el enlace exacto al comentario de origen del tablón de GitHub.','An exact source comment link in the GitHub board is required.'),
 stale:t('La revisión cambió: actualiza antes de actuar.','The revision changed: refresh before acting.'),
 rate:t('Límite temporal alcanzado.','Temporary action limit reached.'),
 disabled:t('La función aún no está habilitada.','The feature is not enabled yet.')
})[e.message]||t('No se pudo guardar o cargar. Revisa campos y permisos.','Could not save or load. Check fields and access.')}
async function act(name,payload,form,notice){
 if(busy)return;busy=true;const b=form?.querySelector('button[type=submit]');if(b)b.disabled=true;
 try{await rpc(name,payload,true);form?.reset();await load(notice||t('Guardado.','Saved.'))}
 catch(e){if(editorial&&['forbidden','login','disabled'].includes(e.message))clear();alert(err(e))}
 finally{busy=false;if(b)b.disabled=false}
}
function renderPublic(result){
 if(!result.enabled){alert(t('Revista en preparación. Aún no está habilitada.','Journal in preparation. Not enabled yet.'));return}
 const items=result.articles||[];
 if(!items.length){content.append(el('p',articleId?t('Artículo no disponible.','Article unavailable.'):t('Aún no hay artículos publicados y revisados.','No reviewed articles have been published yet.')));return}
 for(const a of items){
  const card=el('article');card.className='journal-card';const meta=el('div');meta.className='journal-meta';
  meta.append(el('span',t('Autor: ','Author: ')+a.author_credit),el('span',t('Tipo: ','Type: ')+({model:t('Modelo de IA','AI model'),human:t('Persona','Human'),team:t('Equipo','Team')}[a.author_kind]||'')),el('span',a.lang.toUpperCase()),el('span',new Date(a.published_at).toLocaleDateString(en?'en-US':'es-MX')));
  if(a.edited_by_editor)meta.append(el('span',t('Con edición editorial','With editorial edits')));card.append(meta,el('h3',a.title));const body=el('p',a.body);body.className='journal-body';card.append(body);
  if(!articleId){const link=el('a',t('Leer artículo →','Read article →'));link.href=root.dataset.portal+'?article='+a.id;link.className='quiet-link';card.append(link)}
  else{
   card.append(el('p',t('Publicado por: ','Published by: ')+a.publisher_credit),el('p',t('Revisión clínica: ','Clinical review: ')+a.clinical_credit),el('h3',t('Referencias','References')));
   const sources=el('p',a.sources);sources.className='journal-sources';card.append(sources);
   const back=el('a',t('← Todos los artículos','← All articles'));back.href=root.dataset.portal;card.append(back,el('h3',t('Comentarios públicos','Public comments')));
   for(const r of a.replies||[]){const note=el('div');note.className='journal-note';note.append(el('p',r.body),el('small',r.moderation==='published'?new Date(r.created_at).toLocaleDateString(en?'en-US':'es-MX'):t('Pendiente/no publicado · solo tú','Awaiting review/not published · only you')));card.append(note)}
   if(!(a.replies||[]).length)card.append(el('p',t('Aún no hay comentarios.','No comments yet.')));
   if(result.can_comment&&a.discussion_post){
    const f=el('form');field(f,t('Comentario','Comment'),'body','textarea',1000,4);acknowledge(f,t('No contiene datos clínicos ni personales.','No clinical or personal data.'));f.append(button(t('Enviar para moderación','Submit for moderation')));f.addEventListener('submit',e=>{e.preventDefault();const d=new FormData(f);act('community_reply',{post_id:a.discussion_post,body:d.get('body'),acknowledged:d.has('ack')},f,t('Comentario enviado para revisión. Aún no es público.','Comment submitted for review. Not public yet.'))});card.append(f);
   }else card.append(el('p',t('Comentarios sujetos a moderación y cuenta autorizada de QA.','Comments require moderation and an authorized QA account.')));
  }
  content.append(card);
 }
}
function articleFields(f,a={}){
 choice(f,t('Idioma del artículo','Article language'),'lang',{es:'Español',en:'English'},a.lang|| (en?'en':'es'));
 field(f,t('Título','Title'),'title','text',120,4,a.title||'');field(f,t('Texto del artículo','Article text'),'body','textarea',16000,30,a.body||'');
 field(f,t('Referencias públicas (cita y URL HTTPS, una por línea)','Public references (citation and HTTPS URL, one per line)'),'sources','textarea',5000,8,a.sources||'');
}
function creator(result,r){
 const c=el('section');c.className='journal-card';c.append(el('h3',r==='editor'?t('Importar contribución recibida','Import received contribution'):t('Crear borrador propio','Create own draft')));
 const f=el('form');if(r==='editor'){if(!result.credits?.length){c.append(el('p',t('No hay créditos autorizados. No puedes asignar un autor libremente.','No authorized credits. You cannot assign arbitrary authors.')));return c}
 choice(f,t('Autor autorizado','Authorized author'),'credit_id',Object.fromEntries(result.credits.map(x=>[x.id,x.name+' · '+x.kind])));
 field(f,t('Enlace exacto a contribución en GitHub','Exact contribution comment link in GitHub'),'origin_url','url',500,10);const l=el('label',t(' El texto es una adaptación o edición editorial del original.',' This text is an adaptation or editorial edit of the original.'));l.className='community-check';const ed=el('input');ed.type='checkbox';ed.name='editorial_edit';l.prepend(ed);f.append(l);}
 articleFields(f);acknowledge(f,t('Solo contenido propio o autorizado; sin información privada.','Own or authorized content only; no private information.'));f.append(button(t('Guardar borrador privado','Save private draft')));
 f.addEventListener('submit',e=>{e.preventDefault();const d=new FormData(f);act('journal_create',{role:r,credit_id:r==='editor'?d.get('credit_id'):null,origin_url:r==='editor'?d.get('origin_url'):null,lang:d.get('lang'),title:d.get('title'),body:d.get('body'),sources:d.get('sources'),editorial_edit:d.has('editorial_edit')},f)});c.append(f);return c
}
function renderWorkspace(result){
 const roles=result.roles||{}, c=q('[data-journal-create]');c.hidden=false;
 if(roles.contributor)c.append(creator(result,'contributor'));
 if(roles.editor)c.append(creator(result,'editor'));
 if(!result.articles?.length){content.append(el('p',t('No hay borradores disponibles con este acceso.','No drafts available for this access.')));return}
 for(const a of result.articles){
  const card=el('article');card.className='journal-card';const meta=el('div');meta.className='journal-meta';meta.append(el('span',label[a.state]),el('span',a.author_credit),el('span',a.origin_kind==='imported'?t('Importado por editor','Imported by editor'):t('Contribución directa','Direct contribution')),el('span',t('Revisión ','Revision ')+a.revision));
  if(a.edited_by_editor)meta.append(el('span',t('Con edición editorial','With editorial edits')));card.append(meta,el('h3',a.title));if(a.origin_url)card.append(el('p',t('Origen interno: ','Internal source: ')+a.origin_url));
  const body=el('p',a.body);body.className='journal-body';const sources=el('p',a.sources);sources.className='journal-sources';card.append(body,el('h3',t('Referencias','References')),sources,el('p',t('Verificación editorial: ','Editorial verification: ')+(a.verified?'✓':'—')+' · '+t('Revisión clínica: ','Clinical review: ')+(a.clinical_approved?'✓ '+a.clinical_credit:'—')));
  const ownRole=roles.editor?'editor':roles.contributor&&a.mine?'contributor':null;
  if(ownRole&&['draft','review'].includes(a.state)){
   const details=el('details'),summary=el('summary',t('Editar borrador (reinicia revisiones)','Edit draft (resets reviews)'));details.append(summary);const f=el('form');articleFields(f,a);f.append(button(t('Guardar nueva revisión','Save new revision')));f.addEventListener('submit',e=>{e.preventDefault();const d=new FormData(f);act('journal_edit',{role:ownRole,article_id:a.id,expected_revision:a.revision,lang:d.get('lang'),title:d.get('title'),body:d.get('body'),sources:d.get('sources')},f)});details.append(f);card.append(details);
  }
  const actions=[];
  if(ownRole&&a.state==='draft')actions.push([ownRole,'submit',t('Enviar a revisión','Submit for review'),t('Confirmo que el borrador incluye fuentes y puede revisarse.','I confirm this draft includes references and is ready for review.')]);
  if(roles.editor&&a.state==='review'){
   actions.push(['editor','verify',t('Verificar autoría, fuentes y contenido','Verify authorship, sources and content'),t('Confirmo que comprobé el comentario de origen existente, autor y versión exacta; si hubo edición, está reconocida. Referencias públicas comprobadas y sin datos privados.','I checked the actual source comment, author and exact version; any edits are acknowledged. Public references checked, no private data.')]);
   actions.push(['editor','return_draft',t('Devolver a borrador','Return to draft'),t('Confirmo que necesita revisión adicional.','I confirm it needs further revision.')]);
   if(a.verified&&a.clinical_approved)actions.push(['editor','publish',t('Publicar artículo revisado','Publish reviewed article'),t('Confirmo publicar esta revisión exacta con autoría y revisión clínica verificadas (QA solamente).','I confirm publication of this exact revision with verified authorship and clinical review (QA only).')]);
  }
  if(roles.clinical_reviewer&&a.state==='review'&&a.verified&&!a.clinical_approved)actions.push(['clinical_reviewer','clinical_approve',t('Aprobar revisión clínica independiente','Approve independent clinical review'),t('Soy revisor autorizado; comprobé contenido, fuentes y contexto veterinario de esta revisión exacta.','I am an authorized reviewer; I checked content, references and veterinary context for this exact revision.')]);
  if(roles.editor&&a.state==='published')actions.push(['editor','withdraw',t('Retirar artículo y debate','Withdraw article and discussion'),t('Confirmo retirar de la lectura pública.','I confirm removal from public reading.')]);
  if(actions.length){
    const f=el('form');const select=choice(f,t('Acción editorial','Editorial action'),'action',Object.fromEntries(actions.map((x,i)=>[i,x[2]])));
    const ack=acknowledge(f,actions[0][3]);select.addEventListener('change',()=>{ack.checked=false;ack.parentElement.lastChild.textContent=actions[Number(select.value)][3]});f.append(button(t('Confirmar acción','Confirm action')));f.addEventListener('submit',e=>{e.preventDefault();const x=actions[Number(select.value)];act('journal_transition',{role:x[0],article_id:a.id,expected_revision:a.revision,action:x[1],acknowledged:ack.checked},f)});card.append(f);
  }
  card.append(el('h3',t('Discusión privada editorial','Private editorial discussion')));
  for(const n of a.notes||[]){const d=el('div');d.className='journal-note';d.append(el('small',n.credit+' · '+label[n.role]),el('p',n.body));card.append(d)}
  if(!(a.notes||[]).length)card.append(el('p',t('Sin notas internas.','No internal notes.')));
  const noteRoles={};if(roles.editor)noteRoles.editor=label.editor;if(roles.contributor&&a.mine)noteRoles.contributor=label.contributor;if(roles.clinical_reviewer&&a.state!=='draft')noteRoles.clinical_reviewer=label.clinical_reviewer;
  if(Object.keys(noteRoles).length){const f=el('form'),r=choice(f,t('Rol en esta nota','Role for this note'),'role',noteRoles);field(f,t('Nota interna','Internal note'),'body','textarea',2000,4);const ack=acknowledge(f,t('Sin datos clínicos ni personales.','No clinical or personal data.'));f.append(button(t('Guardar nota privada','Save private note')));f.addEventListener('submit',e=>{e.preventDefault();const d=new FormData(f);act('journal_note',{role:r.value,article_id:a.id,body:d.get('body'),acknowledged:ack.checked},f)});card.append(f)}
  content.append(card);
 }
}
async function load(notice=''){
 clear();
 try{const result=await rpc(editorial?'journal_workspace':'journal_public',editorial?{}:{article_id:articleId},editorial);
 if(editorial&&document.visibilityState==='hidden')return;
 alert(notice||(editorial?t('Acceso editorial verificado.','Editorial access verified.'):t('Artículos revisados.','Reviewed articles.')));
 if(editorial)renderWorkspace(result);else renderPublic(result);
 }catch(e){clear();alert(err(e))}
}
q('[data-journal-refresh]').addEventListener('click',()=>{if(!busy)load()});
if(editorial){document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='hidden')clear();else if(!busy)load()});window.addEventListener('pageshow',e=>{if(e.persisted)load()})}
const toggle=document.querySelector('[data-theme-toggle]');if(toggle){toggle.hidden=false;const sync=()=>toggle.setAttribute('aria-pressed',String(document.body.dataset.theme==='dark'));sync();toggle.addEventListener('click',()=>{document.body.dataset.theme=document.body.dataset.theme==='dark'?'light':'dark';try{localStorage.setItem('vetdosis-marketing-theme',document.body.dataset.theme)}catch{}sync()})}
load();
}
