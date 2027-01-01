import {communityClient} from './community-auth.js';
const root=document.querySelector('[data-moderation]');
if(root){
 const en=document.documentElement.lang==='en',t=(es,eng)=>en?eng:es,q=s=>root.querySelector(s),{rpc}=communityClient(root);
 const moderation={pending:t('Pendiente','Pending'),published:t('Publicado','Published'),rejected:t('Rechazado','Rejected')};
 const status={received:t('Recibido','Received'),review:t('En revisión','In review'),resolved:t('Resuelto','Resolved')};
 const reasons={reviewed:t('Revisado','Reviewed'),privacy:t('Privacidad','Privacy'),spam:'Spam',irrelevant:t('Fuera de tema','Off topic'),other:t('Otro','Other')};
 const categories={bug:t('Error','Bug'),idea:t('Idea','Idea'),opinion:t('Opinión','Feedback'),debate:t('Debate','Discussion')};
 const notice=s=>q('[data-moderation-message]').textContent=s;
 let queue=null,filter='pending',busy=false;
 function el(tag,txt){let n=document.createElement(tag);if(txt!==undefined)n.textContent=txt;return n}
 function select(label,choices,value){let wrap=el('label',label),s=el('select');for(const [v,l] of Object.entries(choices)){const o=el('option',l);o.value=v;s.append(o)}s.value=value;wrap.append(s);return [wrap,s]}
 function hide(){
  queue=null;q('[data-moderation-panel]').hidden=true;
  q('[data-moderation-posts]').replaceChildren();q('[data-moderation-replies]').replaceChildren();
 }
 function errorMessage(e){const key=e.message;return key==='disabled'?t('Moderación QA deshabilitada.','QA moderation is disabled.'):key==='login'?t('Inicia sesión en VetDosis y vuelve aquí.','Sign in to VetDosis and return here.'):key==='forbidden'?t('Esta cuenta no tiene acceso vigente de moderación.','This account does not have active moderation access.'):key==='stale'?t('El contenido cambió. Actualiza y revisa otra vez.','Content changed. Refresh and review again.'):key==='parent'?t('Primero debe aprobarse la publicación principal.','The parent post must be approved first.'):key==='reason'?t('Selecciona un motivo de rechazo.','Choose a rejection reason.'):t('No se completó la operación.','The operation could not be completed.')}
 function render(){
  if(!queue?.authorized)return hide();
  q('[data-moderation-panel]').hidden=false;
  q('[data-moderation-counts]').textContent=queue.pending_posts+' '+t('publicaciones pendientes','pending posts')+' · '+queue.pending_replies+' '+t('respuestas pendientes','pending replies');
  for(const [kind,items,sel] of [['post',queue.posts,'[data-moderation-posts]'],['reply',queue.replies,'[data-moderation-replies]']]){
   const list=q(sel);list.replaceChildren();
   const visible=(items||[]).filter(x=>filter==='all'||x.moderation==='pending');
   if(!visible.length){list.append(el('p',t('Sin elementos en esta vista.','No items in this view.')));continue}
   for(const item of visible){
    const card=el('article');card.className='community-post';card.dataset.moderationKind=kind;
    const meta=el('div');meta.className='community-post-meta';meta.append(el('span',moderation[item.moderation]||''));
    if(kind==='post')meta.append(el('span',categories[item.category]||''),el('span',status[item.status]||''));
    if(kind==='reply')meta.append(el('span',t('Publicación: ','Post: ')+moderation[item.post_moderation]));
    const body=el('p',item.body);body.className='community-payload';
    card.append(meta,el('h3',kind==='post'?item.title:t('Respuesta a: ','Reply to: ')+item.post_title),body,el('small',new Date(item.created_at).toLocaleString(en?'en-US':'es-MX')));
    const form=el('form');
    const [moderationLabel,m]=select(t('Decisión','Decision'),moderation,item.moderation);form.append(moderationLabel);
    let s=null;if(kind==='post'){const [statusLabel,st]=select(t('Estado del seguimiento','Tracking status'),status,item.status);s=st;form.append(statusLabel);}
    const [reasonLabel,r]=select(t('Motivo (obligatorio para rechazar)','Reason (required for rejection)'),reasons,'reviewed');form.append(reasonLabel);
    const approval=el('input');approval.type='checkbox';approval.required=true;
    const ack=el('label',t(' He revisado el contenido y confirmo esta decisión.',' I have reviewed this content and confirm this decision.'));ack.className='community-check';ack.prepend(approval);form.append(ack);
    const save=el('button',t('Guardar decisión','Save decision'));save.className='button';save.type='submit';form.append(save);
    form.addEventListener('submit',async e=>{
     e.preventDefault();if(busy)return;
     if(m.value==='rejected'&&item.moderation!=='rejected'&&r.value==='reviewed'){notice(t('Selecciona un motivo de rechazo.','Choose a rejection reason.'));return}
     busy=true;save.disabled=true;
     try{
      const changed=await rpc('community_moderate',{kind,target_id:item.id,expected_moderation:item.moderation,expected_status:kind==='post'?item.status:null,new_moderation:m.value,new_status:s?.value??null,reason:r.value},true);
      await load(changed.changed?t('Decisión registrada en auditoría.','Decision recorded in audit log.'):t('Sin cambios.','No changes.'));
     }catch(e){
      if(['login','forbidden','disabled','stale','unavailable'].includes(e.message))hide();
      notice(errorMessage(e));
     }finally{busy=false;save.disabled=false}
    });card.append(form);list.append(card);
   }
  }
 }
 async function load(message=''){
  hide();
  try{queue=await rpc('community_moderation_queue',{},true);if(!queue?.authorized)throw new Error('forbidden');render();notice(message||t('Acceso de moderación QA verificado.','QA moderator access verified.'));}
  catch(e){hide();notice(errorMessage(e));}
 }
 q('[data-moderation-refresh]').addEventListener('click',()=>{if(!busy)load()});
 for(const b of root.querySelectorAll('[data-moderation-filter]'))b.addEventListener('click',()=>{filter=b.dataset.moderationFilter;for(const c of root.querySelectorAll('[data-moderation-filter]'))c.setAttribute('aria-pressed',String(c===b));render()});
 const toggle=document.querySelector('[data-theme-toggle]');if(toggle){toggle.hidden=false;const sync=()=>toggle.setAttribute('aria-pressed',String(document.body.dataset.theme==='dark'));sync();toggle.addEventListener('click',()=>{document.body.dataset.theme=document.body.dataset.theme==='dark'?'light':'dark';try{localStorage.setItem('vetdosis-marketing-theme',document.body.dataset.theme)}catch{}sync()})}
 // Clear sensitive content when returning to the tab; check permission anew.
 document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='hidden')hide();else if(!busy)load()});
 window.addEventListener('pageshow',e=>{if(e.persisted)load()});
 load();
}
