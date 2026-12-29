// QA-only Edge handlers. Never instantiate Stripe credentials on an ineligible
// environment, and never call the legacy metadata-only payment adapter here.
import {StripeSandboxClient, paidLaunchRpc, createLaunchCheckout, handleLaunchWebhook} from "./paid_launch_stripe.mjs";
const PROJECT_ORIGIN="https://wtrelwtztkddfktrfdpb.supabase.co";
const require=(ok,code)=>{if(!ok)throw Error(code)};
const reply=(body,status=200,headers={})=>new Response(JSON.stringify(body),{
  status,headers:{"Content-Type":"application/json","Cache-Control":"no-store",...headers},
});
export function readQaConfig(get){
  if(get("VETDOSIS_STRIPE_QA_ROUTES_ENABLED")!=="true")return null;
  // Deliberately pinned to VetDosis Pruebas, not a caller-provided project/ref.
  const supabaseUrl=new URL(get("SUPABASE_URL")||"https://invalid.test");
  require(supabaseUrl.origin===PROJECT_ORIGIN && supabaseUrl.pathname==="/" &&
    !supabaseUrl.username&&!supabaseUrl.password&&!supabaseUrl.search&&!supabaseUrl.hash,"qa_project_only");
  const origin=new URL(get("VETDOSIS_QA_CHECKOUT_ORIGIN")||"http://invalid.test");
  require(origin.protocol==="https:"&&!origin.username&&!origin.password&&!origin.search&&!origin.hash &&
    origin.pathname==="/","qa_origin_required");
  const launchPriceIds=JSON.parse(get("VETDOSIS_STRIPE_QA_LAUNCH_PRICE_IDS_JSON")||"null");
  const regularPriceIds=JSON.parse(get("VETDOSIS_STRIPE_QA_REGULAR_PRICE_IDS_JSON")||"null");
  const secret=get("STRIPE_TEST_SECRET_KEY"), signingSecret=get("STRIPE_TEST_WEBHOOK_SECRET");
  require(typeof signingSecret==="string"&&signingSecret.startsWith("whsec_")&&signingSecret.length>12,"qa_signing_secret_required");
  const account=get("VETDOSIS_STRIPE_QA_ACCOUNT");
  const stripe=new StripeSandboxClient({secret,account,launchPriceIds,regularPriceIds});
  return {stripe,signingSecret,origin:origin.origin,supabaseUrl:PROJECT_ORIGIN};
}
function cors(origin){return {"Access-Control-Allow-Origin":origin,"Vary":"Origin",
  "Access-Control-Allow-Headers":"authorization,apikey,content-type,x-client-info,x-vetdosis-build",
  "Access-Control-Allow-Methods":"POST,OPTIONS"};}
async function readLimitedBytes(req,max){
  const length=req.headers.get("content-length");
  require(length==null || (/^\d+$/.test(length)&&Number(length)<=max),"request_too_large");
  require(req.body,"request_body_required");
  const reader=req.body.getReader();let total=0;const chunks=[];
  try{
    while(true){
      const {done,value}=await reader.read();if(done)break;
      require(value instanceof Uint8Array,"request_body_invalid");
      total+=value.byteLength;if(total>max){await reader.cancel();throw Error("request_too_large");}
      chunks.push(value);
    }
  }finally{reader.releaseLock();}
  const body=new Uint8Array(total);let offset=0;
  for(const c of chunks){body.set(c,offset);offset+=c.byteLength;}
  return body;
}
const uuid=x=>typeof x==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(x);
const errorCodes=new Set(["free_trial_or_benefit_active","free_trial_no_automatic_charge",
  "paid_launch_benefit_active","paid_launch_exhausted","paid_launch_capacity_pending",
  "paid_launch_already_reserved_or_consumed","previous_paid_subscription",
  "launch_quote_consent_required","launch_checkout_reconciliation_required","checkout_not_open",
  "paid_launch_offer_available","paid_launch_offer_conflict","paid_launch_workspace_checkout_pending",
  "paid_launch_stripe_disabled_or_wrong_account","request_too_large"]);
export async function checkoutRoute(req,{config,authenticate,db={},stripe=config?.stripe}){
  if(!config)return reply({error:"billing_not_configured"},503);
  const headers=cors(config.origin);
  const answer=(x,status=200)=>reply(x,status,headers);
  const browserOrigin=req.headers.get("origin");
  if(browserOrigin&&browserOrigin!==config.origin)return answer({error:"origin_denied"},403);
  if(req.method==="OPTIONS")return new Response(null,{status:204,headers});
  if(req.method!=="POST")return answer({error:"method_not_allowed"},405);
  const authorization=req.headers.get("authorization");
  if(!authorization?.startsWith("Bearer ")||authorization.length<=7)return answer({error:"authentication_required"},401);
  try{
    if(!req.headers.get("content-type")?.toLowerCase().startsWith("application/json"))
      return answer({error:"invalid_checkout_request"},400);
    const raw=await readLimitedBytes(req,2000);
    const body=JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(raw));
    if(!body||Object.keys(body).some(k=>!["request","quote"].includes(k))||!uuid(body.request))
      return answer({error:"invalid_checkout_request"},400);
    const quote=body.quote;
    if(!quote||Object.keys(quote).some(k=>!["accepted","plan_code","period","amount_cents","currency","tax_inclusive","offer_type"].includes(k)))
      return answer({error:"launch_quote_consent_required"},400);
    // authenticate performs Supabase getUser, global/workspace betaAccess,
    // and billing_request_read in the ORIGINAL caller JWT context.
    const identity=await authenticate(authorization,req.headers.get("x-vetdosis-build")||"",body.request);
    if(identity?.error==="authentication_required")return answer({error:"authentication_required"},401);
    if(!identity?.request||!identity.actor||identity.request.id!==body.request)
      return answer({error:"pricing_or_request_denied"},403);
    // Client quote is only consent, not a price authority.
    const result=await createLaunchCheckout({stripe,db,request:identity.request,actor:identity.actor,
      quote,origin:config.origin});
    return answer(result);
  }catch(err){
    const code=errorCodes.has(err?.message)?err.message:"checkout_unavailable";
    const status=code==="request_too_large"?413:code==="launch_quote_consent_required"?400:
      code==="checkout_unavailable"?503:409;
    return answer({error:code},status);
  }
}
export async function webhookRoute(req,{config,db={},stripe=config?.stripe}){
  if(!config)return reply({error:"billing_not_configured"},503);
  if(req.method!=="POST")return reply({error:"method_not_allowed"},405);
  try{
    const raw=await readLimitedBytes(req,500000);
    const sig=req.headers.get("stripe-signature");
    const result=await handleLaunchWebhook({stripe,db,raw,header:sig,secret:config.signingSecret});
    // Do not expose event payload, internal database IDs or errors to Stripe.
    return reply({received:true,status:result.status});
  }catch(err){
    if(err?.message==="invalid_signature" || err?.message==="stripe_event_context_mismatch")
      return reply({error:"invalid_webhook"},400);
    if(err?.message==="request_too_large")return reply({error:"request_too_large"},413);
    // Retriable mismatch, unknown/out-of-order risk or DB failure. No legacy
    // automatic fulfilment and no raw webhook contents logged or returned.
    return reply({error:"webhook_reconciliation_required"},409);
  }
}
export function edgeDb(server){return paidLaunchRpc((name,args)=>server.rpc(name,args));}
