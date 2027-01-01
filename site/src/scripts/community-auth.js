// Reuse only the existing same-origin VetDosis session in the isolated QA portal.
export function communityClient(root){
 const endpoint=root.dataset.project, key=root.dataset.key;
 const allowed=location.hostname==='vetdosis-registro-qa.pages.dev'||['localhost','127.0.0.1'].includes(location.hostname);
 const configured=allowed&&endpoint==='https://wtrelwtztkddfktrfdpb.supabase.co'&&key&&(key.startsWith('sb_publishable_')||key.split('.').length===3);
 function sessionToken(){
  if(!configured)return null;
  for(const name of ['sb-wtrelwtztkddfktrfdpb-auth-token','flutter.sb-wtrelwtztkddfktrfdpb-auth-token']){
   try{
    let s=JSON.parse(localStorage.getItem(name)||'null');
    if(typeof s==='string')s=JSON.parse(s);
    if(typeof s?.access_token==='string' && Number(s.expires_at)*1000>Date.now()+10000)return s.access_token;
   }catch{}
  }
  return null;
 }
 async function rpc(name,payload,requiresSession=false){
  if(!configured)throw new Error('disabled');
  const token=sessionToken();
  if(requiresSession&&!token)throw new Error('login');
  const headers={'apikey':key,'Content-Type':'application/json'};
  if(token)headers.Authorization='Bearer '+token;
  const res=await fetch(endpoint+'/rest/v1/rpc/'+name,{method:'POST',headers,body:JSON.stringify(payload),referrerPolicy:'no-referrer',cache:'no-store'});
  if(!res.ok){
   const out=await res.json().catch(()=>({})), known={
    community_rate_limited:'rate',community_moderation_disabled:'disabled',community_moderator_required:'forbidden',
    journal_access_denied:'forbidden',journal_stale:'stale',journal_review_required:'review',journal_independent_review_required:'independent',journal_exact_origin_required:'origin',journal_community_required:'disabled',community_moderation_stale:'stale',community_parent_not_published:'parent',community_rejection_reason_required:'reason'
   };
   throw new Error(known[out.message]||(res.status===401||res.status===403?'login':'unavailable'));
  }
  return res.json();
 }
 return {rpc,sessionToken};
}
