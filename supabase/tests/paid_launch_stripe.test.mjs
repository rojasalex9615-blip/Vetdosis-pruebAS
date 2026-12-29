import test from "node:test";
import assert from "node:assert/strict";
import {createHmac} from "node:crypto";
import {spawnSync, spawn} from "node:child_process";
import {checkoutRoute, webhookRoute, readQaConfig} from "../functions/_shared/paid_launch_routes.mjs";
import {
  StripeSandboxClient, STRIPE_VERSION, createLaunchCheckout, handleLaunchWebhook, paidLaunchRpc,
} from "../functions/_shared/paid_launch_stripe.mjs";
const now = Math.floor(Date.now()/1000);
const timestamp = now*1000;
const account="acct_synthetic";
const signingSecret="fixture_hmac_not_a_real_secret";
const testKey=["rk","test","fixture"].join("_");
const uid="10000000-0000-4000-8000-000000000001";
const clinic="10000000-0000-4000-8000-000000000002";
const requestId="10000000-0000-4000-8000-000000000003";
const reservationId="10000000-0000-4000-8000-000000000004";
const priceId="price_fixture";
const launchPriceIds={individual:{monthly:"price_im",annual:"price_ia"},individual_complete:{monthly:priceId,annual:"price_ica"},clinic:{monthly:"price_cm",annual:"price_ca"}};
const regularPriceIds={individual:{monthly:"price_reg_im",annual:"price_reg_ia"},individual_complete:{monthly:"price_reg_icm",annual:"price_reg_ica"},clinic:{monthly:"price_reg_cm",annual:"price_reg_ca"}};
const customerId="cus_fixture";
const sessionId="cs_test_fixture";
const subId="sub_fixture";
const itemId="si_fixture";
const request={id:requestId,requested_by:uid,clinic_id:clinic,plan_code:"individual_complete",
  period:"monthly",plan_version:2,price_cents:19900,trial_until:null};
const quote={accepted:true,plan_code:request.plan_code,period:"monthly",amount_cents:10000,currency:"mxn",tax_inclusive:true,offer_type:"launch"};
const list=(...data)=>({object:"list",has_more:false,data});
const price={id:priceId,object:"price",livemode:false,lookup_key:"vetdosis_qa_individual_complete_launch_monthly_v2",
  active:true,unit_amount:10000,currency:"mxn",type:"recurring",billing_scheme:"per_unit",tax_behavior:"inclusive",
  recurring:{interval:"month",interval_count:1,usage_type:"licensed"}};
const line={quantity:1,currency:"mxn",amount_total:10000,amount_subtotal:10000,amount_discount:0,price};
const session={id:sessionId,object:"checkout.session",livemode:false,mode:"subscription",client_reference_id:requestId,
  customer:customerId,currency:"mxn",amount_total:10000,amount_subtotal:10000,automatic_tax:{enabled:false},
  recovered_from:null,total_details:{amount_discount:0,amount_shipping:0},status:"open",payment_status:"unpaid",
  subscription:null,invoice:null,payment_intent:null,expires_at:now+3600,
  url:"https://checkout.stripe.com/c/pay/"+sessionId};
const item={id:itemId,subscription:subId,quantity:1,price,current_period_start:now-20,current_period_end:now+2678400};
const sub={id:subId,object:"subscription",livemode:false,customer:customerId,collection_method:"charge_automatically",
  automatic_tax:{enabled:false},trial_start:null,trial_end:null,items:list(item),status:"active",
  latest_invoice:"in_fixture",cancel_at_period_end:false};
const invoice={id:"in_fixture",object:"invoice",livemode:false,parent:{type:"subscription_details",subscription_details:{subscription:subId}},
  customer:customerId,status:"paid",currency:"mxn",collection_method:"charge_automatically",amount_paid:10000,
  amount_due:10000,total:10000,amount_remaining:0,amount_overpaid:0,amount_shipping:0,starting_balance:0,
  post_payment_credit_notes_amount:0,pre_payment_credit_notes_amount:0,automatic_tax:{enabled:false},
  discounts:[],total_discount_amounts:[],billing_reason:"subscription_create"};
const invoiceLine={object:"line_item",livemode:false,currency:"mxn",quantity:1,amount:10000,
  pricing:{type:"price_details",price_details:{price:priceId}},
  parent:{type:"subscription_item_details",subscription_item_details:{subscription:subId,subscription_item:itemId,invoice_item:null,proration:false}},
  discounts:[],discount_amounts:[],period:{start:item.current_period_start,end:item.current_period_end}};
const payment={id:"inpay_fixture",object:"invoice_payment",livemode:false,invoice:invoice.id,status:"paid",
  currency:"mxn",amount_paid:10000,payment:{type:"payment_intent",payment_intent:"pi_fixture"}};
const intent={id:"pi_fixture",object:"payment_intent",livemode:false,customer:customerId,currency:"mxn",status:"succeeded",
  amount_received:10000,amount:10000,latest_charge:"ch_fixture"};
const charge={id:"ch_fixture",object:"charge",livemode:false,payment_intent:intent.id,customer:customerId,currency:"mxn",
  paid:true,captured:true,status:"succeeded",amount:10000,amount_refunded:0,refunded:false,disputed:false};
function fixture(){
  const f={account:{id:account,object:"account"},price:structuredClone(price),session:structuredClone(session),
    sessionLines:list(structuredClone(line)),sub:structuredClone(sub),invoice:structuredClone(invoice),
    invoiceLines:list(structuredClone(invoiceLine)),payments:list(structuredClone(payment)),
    intent:structuredClone(intent),charge:structuredClone(charge),calls:[],failCreate:false,
    dispute:{id:"dp_fixture",object:"dispute",livemode:false,charge:charge.id},
    warning:{id:"issfr_fixture",object:"radar.early_fraud_warning",livemode:false,charge:charge.id}};
  let claim={id:reservationId,request_id:requestId,clinic_id:clinic,account_id:uid,
    plan_code:request.plan_code,period:request.period,version:2,regular_amount:19900,launch_amount:10000,
    state:"reserved",offer_type:"launch",provider_account:account,provider_livemode:false,created_at:new Date(timestamp).toISOString(),
    provider_session:null,provider_customer:null,provider_price:null,provider_subscription:null};
  const invoices=new Map();const risks=new Map();let reserveCalls=0;
  const db={
    async reserve(req,actor,a,live,offer="launch"){reserveCalls++;assert.equal(offer,claim.offer_type);assert.equal(req,requestId);assert.equal(actor,uid);assert.equal(a,account);assert.equal(live,false);return structuredClone(claim)},
    async bind(r,a,live,s,c,p){assert.equal(r,reservationId);assert.equal(a,account);assert.equal(live,false);
      claim={...claim,state:"bound",provider_session:s,provider_customer:c,provider_price:p};return structuredClone(claim)},
    async find(r,a,live){assert.equal(a,account);assert.equal(live,false);return (r===claim.provider_session || r===claim.provider_subscription) ? structuredClone(claim):null},
    async hasInvoice(i,r,a,live){assert.equal(r,reservationId);assert.equal(a,account);assert.equal(live,false);return invoices.has(i)},
    async applyInvoice(i){assert.equal(i.account,account);assert.equal(i.livemode,false);assert.equal(i.reservation,reservationId);
      assert.equal(i.session,sessionId);assert.equal(i.customer,customerId);assert.equal(i.price,claim.provider_price);assert.equal(i.amount,claim.launch_amount);
      assert.equal(i.subscription,subId);if(invoices.has(i.invoice)){return invoices.get(i.invoice)}
      assert.ok(claim.state==="bound" || claim.state==="paid");if(risks.size)throw Error("paid_launch_risk_review_pending");claim={...claim,state:"paid",provider_subscription:subId};
      invoices.set(i.invoice,i);return i},
    async lookupCharge(c,a,live){assert.equal(a,account);assert.equal(live,false);
      const x=[...invoices.values()].find(i=>i.charge===c);return x?{charge:c,intent:x.paymentIntent,customer:x.customer,amount:x.amount,currency:x.currency}:null},
    async recordRisk(r){assert.equal(r.account,account);if(!risks.has(r.event))risks.set(r.event,r);return {status:"pending_review",event:r.event}},
    async terminal(r,a,live,reference,event,outcome){assert.equal(r,reservationId);assert.equal(a,account);assert.equal(live,false);
      if(outcome==="expired_unpaid_session"){assert.equal(reference,sessionId);assert.ok(["bound","released"].includes(claim.state));claim={...claim,state:"released"}}
      else {assert.equal(reference,subId);assert.ok(["paid","ended"].includes(claim.state));claim={...claim,state:"ended"}}
      return structuredClone(claim)},
  };
  f.fetchImpl=async (url, options) => {
    assert.equal(url.origin,"https://api.stripe.com");
    assert.equal(options.headers["Stripe-Version"],STRIPE_VERSION);
    assert.equal(options.redirect,"error");
    const body=options.body ? Object.fromEntries(options.body) : {};
    f.calls.push({path:url.pathname,method:options.method,query:Object.fromEntries(url.searchParams),body,
      idem:options.headers["Idempotency-Key"]});
    let val;
    switch(url.pathname){
      case "/v1/account":val=f.account;break;
      case "/v1/prices":val=list(f.price);assert.equal(url.searchParams.get("lookup_keys[]"),"vetdosis_qa_individual_complete_"+claim.offer_type+"_monthly_v2");break;
      case "/v1/customers":val={id:customerId,object:"customer",livemode:false,metadata:{vetdosis_reservation:body["metadata[vetdosis_reservation]"],vetdosis_request:body["metadata[vetdosis_request]"]}};break;
      case "/v1/checkout/sessions":if(options.method==="POST"){
        if(f.failCreate) return {ok:false};
        val=f.session;
      }else{assert.equal(url.searchParams.get("subscription"),subId);val=list(f.session)}break;
      case "/v1/checkout/sessions/"+sessionId:val=f.session;break;
      case "/v1/checkout/sessions/"+sessionId+"/line_items":val=f.sessionLines;break;
      case "/v1/subscriptions/"+subId:val=f.sub;break;
      case "/v1/invoices/"+f.invoice.id:val=f.invoice;break;
      case "/v1/invoices/"+f.invoice.id+"/lines":val=f.invoiceLines;break;
      case "/v1/invoice_payments":assert.equal(url.searchParams.get("invoice"),f.invoice.id);val=f.payments;break;
      case "/v1/payment_intents/"+f.intent.id:val=f.intent;break;
      case "/v1/charges/"+f.charge.id:val=f.charge;break;
      case "/v1/disputes/"+f.dispute.id:val=f.dispute;break;
      case "/v1/radar/early_fraud_warnings/"+f.warning.id:val=f.warning;break;
      default:throw Error("Unexpected provider call: "+url.pathname);
    }
    return {ok:true,json:async()=>structuredClone(val)};
  };
  f.stripe=new StripeSandboxClient({secret:testKey,account,launchPriceIds,regularPriceIds,fetchImpl:f.fetchImpl});
  f.db=db; f.claim=()=>claim;f.invoices=invoices;f.risks=risks;f.setRegular=()=>{claim={...claim,offer_type:"regular",launch_amount:19900};f.price={...f.price,id:regularPriceIds.individual_complete.monthly,lookup_key:"vetdosis_qa_individual_complete_regular_monthly_v2",unit_amount:19900};f.session.amount_total=19900;f.session.amount_subtotal=19900;Object.assign(f.sessionLines.data[0],{amount_total:19900,amount_subtotal:19900,price:f.price});};f.reserveCalls=()=>reserveCalls;
  f.paid=()=>{f.session.status="complete";f.session.payment_status="paid";f.session.subscription=subId;
    f.session.invoice=invoice.id;f.session.url=null};
  f.checkout=(changes={})=>createLaunchCheckout({stripe:f.stripe,db:f.db,request,actor:uid,quote,
    origin:"https://vetdosis.test",nowMs:timestamp,...changes});
  f.webhook=(type,obj,eid="evt_fixture",changes={})=> {
    const e={id:eid,object:"event",livemode:false,api_version:STRIPE_VERSION,type,data:{object:obj},...changes};
    const raw=new TextEncoder().encode(JSON.stringify(e));
    const h=createHmac("sha256",signingSecret).update(String(now)+".").update(raw).digest("hex");
    return handleLaunchWebhook({stripe:f.stripe,db:f.db,raw,header:"t="+now+",v1="+h,secret:signingSecret,nowSeconds:now});
  };
  return f;
}
test("live key rejected and wrong account does not reserve",async()=>{
  assert.throws(()=>new StripeSandboxClient({secret:["rk","live","fixture"].join("_"),account}),/test_key/);
  assert.throws(()=>new StripeSandboxClient({secret:testKey,account}),/allowlist_required/);
  const f=fixture();f.account.id="acct_other";await assert.rejects(f.checkout(),/account_mismatch/);assert.equal(f.reserveCalls(),0);
});
test("no silent paid checkout during benefit, wrong actor or without accepted exact tax-inclusive terms",async()=>{
  const f=fixture();await assert.rejects(f.checkout({request:{...request,trial_until:new Date(timestamp+1000).toISOString()}}),/benefit_active/);
  await assert.rejects(f.checkout({quote:{...quote,accepted:false}}),/consent_required/);
  await assert.rejects(f.checkout({quote:{...quote,amount_cents:19900}}),/consent_required/);
  await assert.rejects(f.checkout({actor:clinic}),/authenticated_request/);
  assert.equal(f.reserveCalls(),0);
});
test("provider checkout binds ID before returning URL, with stable Price and idempotency; repeat does not create another",async()=>{
  const f=fixture();const r=await f.checkout();assert.equal(r.amount_cents,10000);assert.equal(r.reservation_id,reservationId);
  assert.equal(f.claim().provider_session,sessionId);assert.equal(f.claim().provider_customer,customerId);
  const post=f.calls.find(c=>c.path==="/v1/checkout/sessions"&&c.method==="POST");
  assert.equal(post.body["line_items[0][price]"],priceId);assert.equal(post.body["line_items[0][quantity]"],"1");
  assert.equal(post.body["automatic_tax[enabled]"],"false");assert.equal(post.body["adaptive_pricing[enabled]"],"false");
  assert.equal(post.body.customer,customerId);assert.equal(post.body.client_reference_id,requestId);
  assert.equal(post.body["subscription_data[trial_end]"],undefined);assert.equal(post.body.payment_method_types,undefined);
  assert.equal(post.idem,"vetdosis:launch:session:"+reservationId);
  await f.checkout();assert.equal(f.calls.filter(c=>c.path==="/v1/checkout/sessions"&&c.method==="POST").length,1);
});
test("wrong lookup amount/price, currency, period, tax, mode and extra line rejected",async()=>{
  for(const changes of [{unit_amount:19900},{currency:"usd"},{tax_behavior:"exclusive"},
    {livemode:true},{recurring:{...price.recurring,interval:"year"}},{lookup_key:"unrelated"},{id:"price_unapproved"}]){
    const f=fixture();Object.assign(f.price,changes);
    await assert.rejects(f.checkout(),/stripe_(price|test_object)/);
    assert.equal(f.calls.some(c=>c.path==="/v1/customers"),false);
  }
  const f=fixture();f.sessionLines.data.push(structuredClone(line));await assert.rejects(f.checkout(),/session_line_count/);
  assert.equal(f.claim().state,"reserved");
});
test("ambiguous create failure keeps reservation; same deterministic key retry, not release",async()=>{
  const f=fixture();f.failCreate=true;await assert.rejects(f.checkout(),/provider_unavailable/);assert.equal(f.claim().state,"reserved");
  f.failCreate=false;await f.checkout();const ids=f.calls.filter(c=>c.path==="/v1/checkout/sessions"&&c.method==="POST").map(x=>x.idem);
  assert.equal(ids.length,2);assert.equal(ids[0],ids[1]);
});
test("expired idempotency window refuses orphan retry",async()=>{
  const f=fixture();await assert.rejects(f.checkout({nowMs:timestamp+21*3600*1000}),/reconciliation_required/);
  assert.equal(f.calls.some(c=>c.path==="/v1/customers"),false);
});
test("signature tamper, old timestamp, wrong account/mode/version rejected; no DB writes",async()=>{
  const f=fixture();await f.checkout();f.paid();
  await assert.rejects(handleLaunchWebhook({stripe:f.stripe,db:f.db,raw:new TextEncoder().encode("{}"),
    header:"t="+now+",v1="+"0".repeat(64),secret:signingSecret,nowSeconds:now}),/invalid_signature/);
  for(const changes of [{livemode:true},{api_version:"2024-06-20"},{account:"acct_other"}]){
    await assert.rejects(f.webhook("invoice.paid",{object:"invoice",id:invoice.id},"evt_bad",changes),/event_context_mismatch/);
  }
  assert.equal(f.invoices.size,0);assert.equal(f.claim().state,"bound");
});
test("signed Checkout payment then out-of-order invoice event creates exactly one paid evidence",async()=>{
  const f=fixture();await f.checkout();f.paid();
  let r=await f.webhook("checkout.session.completed",{object:"checkout.session",id:sessionId},"evt_checkout");
  assert.equal(r.status,"paid");assert.equal(f.claim().state,"paid");assert.equal(f.invoices.size,1);
  r=await f.webhook("invoice.paid",{object:"invoice",id:invoice.id,metadata:{vetdosis_request:clinic}},"evt_invoice");
  assert.equal(r.status,"paid");assert.equal(f.invoices.size,1);
  assert.equal(f.invoices.get(invoice.id).charge,charge.id);
});
test("signed invoice before Checkout event resolves canonical session; metadata cannot override binding",async()=>{
  const f=fixture();await f.checkout();f.paid();
  await f.webhook("invoice.paid",{object:"invoice",id:invoice.id,metadata:{vetdosis_request:"forged"}},"evt_before");
  assert.equal(f.claim().state,"paid");
  await f.webhook("checkout.session.async_payment_succeeded",{object:"checkout.session",id:sessionId},"evt_after");
  assert.equal(f.invoices.size,1);
});
test("signed invoice is not sufficient: canonical zero, wrong customer, currency, line, intent, charge and version rejected",async()=>{
  for(const change of [
    f=>{f.invoice.amount_paid=0},f=>{f.invoice.customer="cus_wrong"},f=>{f.invoice.currency="usd"},
    f=>{f.invoiceLines.data[0].parent.subscription_item_details.proration=true},
    f=>{f.invoiceLines.data[0].pricing.price_details.price="price_wrong"},
    f=>{f.invoiceLines.data[0].quantity=2},f=>{f.invoiceLines.has_more=true},
    f=>{f.payments.data[0].status="open"},f=>{f.payments.data[0].payment.type="payment_record"},
    f=>{f.intent.amount_received=9999},f=>{f.charge.refunded=true},f=>{f.charge.disputed=true},
    f=>{f.sub.items.data[0].price.recurring.interval="year"},f=>{f.sub.status="past_due"},
    f=>{f.session.client_reference_id=clinic},f=>{f.session.subscription="sub_other"},
  ]){
    const f=fixture();await f.checkout();f.paid();change(f);
    await assert.rejects(f.webhook("invoice.paid",{object:"invoice",id:invoice.id},"evt_wrong"));
    assert.equal(f.invoices.size,0);assert.equal(f.claim().state,"bound");
  }
});
test("expiry releases only canonically expired and unpaid, payment failure or browser return does not",async()=>{
  const f=fixture();await f.checkout();
  let r=await f.webhook("invoice.payment_failed",{object:"invoice",id:invoice.id});assert.equal(r.status,"payment_pending");
  assert.equal(f.claim().state,"bound");
  await assert.rejects(f.webhook("checkout.session.expired",{object:"checkout.session",id:sessionId}),/expiry_not_confirmed/);
  f.session.status="expired";f.session.expires_at=now-1;
  r=await f.webhook("checkout.session.expired",{object:"checkout.session",id:sessionId},"evt_expired");
  assert.equal(r.status,"released");assert.equal(f.claim().state,"released");
  f.paid();await assert.rejects(f.webhook("invoice.paid",{object:"invoice",id:invoice.id},"evt_late"));assert.equal(f.invoices.size,0);
});
test("subscription cancellation-at-period-end/past_due never terminates; actual canonical cancellation does",async()=>{
  const f=fixture();await f.checkout();f.paid();await f.webhook("invoice.paid",{object:"invoice",id:invoice.id},"evt_initial");
  f.sub.cancel_at_period_end=true;
  assert.equal((await f.webhook("customer.subscription.updated",{object:"subscription",id:subId})).status,"pending");
  f.sub.status="past_due";assert.equal((await f.webhook("customer.subscription.updated",{object:"subscription",id:subId})).status,"pending");
  assert.equal(f.claim().state,"paid");
  f.sub.status="canceled";
  assert.equal((await f.webhook("customer.subscription.deleted",{object:"subscription",id:subId},"evt_cancel")).status,"ended");
  assert.equal(f.claim().state,"ended");
});
test("renewal uses the frozen Stripe Price even if public price disabled or regular repriced",async()=>{
  const f=fixture();await f.checkout();f.paid();await f.webhook("invoice.paid",{object:"invoice",id:invoice.id},"evt_initial");
  f.sub.items.data[0].price.active=false; f.sub.items.data[0].price.lookup_key=null;
  f.sub.latest_invoice="in_renew"; f.invoice.id="in_renew";f.invoice.billing_reason="subscription_cycle";
  f.sub.items.data[0].current_period_start=item.current_period_end;f.sub.items.data[0].current_period_end=item.current_period_end+2678400;
  f.invoiceLines.data[0].period={start:f.sub.items.data[0].current_period_start,end:f.sub.items.data[0].current_period_end};
  Object.assign(f.payments.data[0],{id:"inpay_renew",invoice:"in_renew",payment:{type:"payment_intent",payment_intent:"pi_renew"}});
  Object.assign(f.intent,{id:"pi_renew",latest_charge:"ch_renew"});Object.assign(f.charge,{id:"ch_renew",payment_intent:"pi_renew"});
  await f.webhook("invoice.paid",{object:"invoice",id:"in_renew"},"evt_renew");
  assert.equal(f.invoices.get("in_renew").price,priceId);assert.equal(f.invoices.get("in_renew").amount,10000);assert.equal(f.invoices.size,2);
});
test("RPC maps only verified values, no hidden client or runtime role grants",async()=>{
  const calls=[]; const db=paidLaunchRpc(async(name,args)=>{calls.push({name,args});return {data:"ok",error:null}});
  assert.equal(await db.reserve(requestId,uid,account,false),"ok");
  await db.bind(reservationId,account,false,sessionId,customerId,priceId);
  await db.applyInvoice({reservation:reservationId,account,livemode:false,session:sessionId,customer:customerId,
    price:priceId,subscription:subId,invoice:invoice.id,event:"evt_x",amount:10000,currency:"mxn",
    start:"2026-12-28T00:00:00Z",end:"2027-01-28T00:00:00Z",reason:"subscription_create",paymentIntent:intent.id,charge:charge.id});
  assert.equal(calls[2].name,"paid_launch_stripe_invoice");
  assert.equal(calls[2].args.p_intent,intent.id);assert.equal(calls[2].args.p_live,false);
});

test("risk signals resolve canonical charge and immutable receipt, unmatched signals retry",async()=>{
  const f=fixture();await f.checkout();f.paid();
  f.charge.amount_refunded=500;
  await assert.rejects(f.webhook("charge.refunded",{object:"charge",id:charge.id},"evt_unmatched"),/risk_event_reconciliation_required/);
  f.charge.amount_refunded=0;
  await f.webhook("invoice.paid",{object:"invoice",id:invoice.id},"evt_initial");
  f.charge.amount_refunded=500;
  assert.equal((await f.webhook("charge.refunded",{object:"charge",id:charge.id},"evt_refund")).status,"risk_pending_review");
  f.charge.disputed=true;
  assert.equal((await f.webhook("charge.dispute.created",{object:"dispute",id:f.dispute.id},"evt_dispute")).status,"risk_pending_review");
  assert.equal((await f.webhook("radar.early_fraud_warning.created",{object:"radar.early_fraud_warning",id:f.warning.id},"evt_warning")).status,"risk_pending_review");
  assert.equal((await f.webhook("charge.dispute.created",{object:"dispute",id:f.dispute.id},"evt_dispute")).status,"risk_pending_review");
  assert.equal(f.risks.size,3);assert.equal(f.invoices.size,1);assert.equal(f.claim().state,"paid");
});
test("regular checkout uses only confirmed regular offer and separate Price ID",async()=>{
  const f=fixture();f.setRegular();
  const regular={...quote,offer_type:"regular",amount_cents:19900};
  const r=await f.checkout({quote:regular});
  assert.equal(r.amount_cents,19900);assert.equal(r.offer_type,"regular");
  const post=f.calls.find(c=>c.path==="/v1/checkout/sessions"&&c.method==="POST");
  assert.equal(post.body["line_items[0][price]"],regularPriceIds.individual_complete.monthly);
  const g=fixture();await assert.rejects(g.checkout({quote:{...quote,offer_type:"regular"}}),/consent_required/);
});
// Full signed adapter + real, disposable PostgreSQL RPC transaction. The
// provider is still a deterministic in-memory Stripe REST fake, not the
// merchant account. This optional test is required by the CI container job.
const container=process.env.VETDOSIS_LAUNCH_STRIPE_DB_CONTAINER;
test("synthetic app checkout and signed callback drive real PostgreSQL payment/grant/renewal/termination", {skip:!container},async()=>{
  const sql=(statement)=>{
    const call=spawnSync("docker",["exec","-i",container,"psql","-U","postgres","-v","ON_ERROR_STOP=1","-qAt"],
      {input:statement,encoding:"utf8"});
    if(call.status!==0) throw Error("synthetic_database_error: "+call.stderr);
    return call.stdout.trim();
  };
  const literal=(v)=>{
    if(v===null)return "null";
    if(typeof v==="boolean")return v?"true":"false";
    if(typeof v==="number" && Number.isSafeInteger(v))return String(v);
    assert.equal(typeof v,"string");
    return "'"+v.replaceAll("'","''")+"'";
  };
  const f=fixture();
  sql("update private.paid_launch_policy set enabled=true; update private.paid_launch_stripe_policy set enabled=true,stripe_account="+literal(account)+";");
  sql("insert into auth.users(id,email,email_confirmed_at) values("+literal(uid)+",'paid-launch-e2e@example.test',now());");
  const w=sql("select set_config('request.jwt.claim.sub',"+literal(uid)+",false); select public.personal_workspace_create();").split("\n").at(-1);
  sql("insert into public.subscription_revocations(grant_id,reason) select id,'synthetic benefit cleared' from public.subscription_grants where clinic_id="+literal(w)+" on conflict(grant_id) do nothing;");
  sql("insert into private.launch_qa_identity_allowlist(account_id,clinic_id) values("+literal(uid)+","+literal(w)+");");
  const reqId=sql("select set_config('request.jwt.claim.sub',"+literal(uid)+",false); select public.plan_request("+literal(w)+",'individual_complete','monthly',repeat('d',48));").split("\n").at(-1);
  const req=JSON.parse(sql("select to_jsonb(r)::text from public.subscription_requests r where id="+literal(reqId)+";"));
  f.session.client_reference_id=req.id;
  const trustedRpc=async(name,args)=>{
    assert.match(name,/^paid_launch_stripe_(?:reserve_offer|find|bind|has_invoice|invoice|terminal|charge_lookup|record_risk)$/);
    const parameters=Object.entries(args).map(([key,value])=>{assert.match(key,/^p_[a-z_]+$/);return key+"=>"+literal(value)}).join(",");
    try{return {data:JSON.parse(sql("select coalesce(to_jsonb(public."+name+"("+parameters+")),'null'::jsonb)::text;")),error:null}}
    catch(error){return {data:null,error:String(error)}}
  };
  f.db=paidLaunchRpc(trustedRpc);
  const result=await f.checkout({request:req});
  assert.equal(result.amount_cents,10000);assert.equal(result.currency,"mxn");
  assert.equal(sql("select state from private.paid_launch_reservations where id="+literal(result.reservation_id)+";"),"bound");
  f.paid();f.sub.items.data[0].current_period_end=now+60;
  f.invoiceLines.data[0].period.end=now+60;
  await f.webhook("invoice.paid",{object:"invoice",id:invoice.id},"evt_initial");
  await f.webhook("checkout.session.completed",{object:"checkout.session",id:sessionId},"evt_duplicate");
  assert.equal(sql("select count(*) from public.subscription_payments where request_id="+literal(req.id)+";"),"1");
  assert.equal(sql("select count(*) from public.subscription_grants where clinic_id="+literal(w)+" and source='subscription';"),"1");
  assert.equal(sql("select price_cents from public.subscription_requests where id="+literal(req.id)+";"),"19900");
  // Exact same provider price retained after regular catalog changes.
  sql("update public.subscription_plans set monthly_cents=24900 where code='individual_complete';");
  f.sub.items.data[0].price.active=false; f.sub.items.data[0].price.lookup_key=null;
  f.sub.latest_invoice="in_renew_e2e";f.invoice.id=f.sub.latest_invoice;f.invoice.billing_reason="subscription_cycle";
  f.sub.items.data[0].current_period_start=now+60;f.sub.items.data[0].current_period_end=now+2678400+60;
  f.invoiceLines.data[0].period={start:now+60,end:now+2678400+60};
  Object.assign(f.payments.data[0],{id:"inpay_renew_e2e",invoice:f.invoice.id,payment:{type:"payment_intent",payment_intent:"pi_renew_e2e"}});
  Object.assign(f.intent,{id:"pi_renew_e2e",latest_charge:"ch_renew_e2e"});Object.assign(f.charge,{id:"ch_renew_e2e",payment_intent:f.intent.id});
  await f.webhook("invoice.paid",{object:"invoice",id:f.invoice.id},"evt_renew_e2e");
  assert.equal(sql("select count(*) from public.subscription_payments where request_id="+literal(req.id)+" and amount_cents=10000;"),"2");
  assert.equal(sql("select count(*) from public.subscription_grants where clinic_id="+literal(w)+" and source='subscription';"),"2");
  f.sub.cancel_at_period_end=true;
  assert.equal((await f.webhook("customer.subscription.updated",{object:"subscription",id:subId})).status,"pending");
  f.sub.status="canceled";
  assert.equal((await f.webhook("customer.subscription.deleted",{object:"subscription",id:subId},"evt_ended_e2e")).status,"ended");
  assert.equal(sql("select state from private.paid_launch_reservations where id="+literal(result.reservation_id)+";"),"ended");
  assert.equal(sql("select count(*) from public.subscription_revocations v join private.paid_launch_stripe_receipts r on r.grant_id=v.grant_id where r.reservation_id="+literal(result.reservation_id)+";"),"2");
});

test("QA route refuses disabled and production project before reading credentials",async()=>{
  assert.equal(readQaConfig(()=>undefined),null);
  assert.throws(()=>readQaConfig(k=>({VETDOSIS_STRIPE_QA_ROUTES_ENABLED:"true",SUPABASE_URL:"https://production.supabase.co"})[k]),/qa_project_only/);
  const req=new Request("https://edge.test", {method:"POST",body:"{}"});
  assert.equal((await checkoutRoute(req,{config:null,authenticate:async()=>{throw Error("must not authenticate")}})).status,503);
});
test("authenticated route exact quote and raw webhook operate through mocked canonical provider",async()=>{
  const f=fixture(),config={stripe:f.stripe,signingSecret,origin:"https://vetdosis.test"};
  const make=body=>new Request("https://edge.test",{
    method:"POST",headers:{"content-type":"application/json",authorization:"Bearer fixture",origin:config.origin},
    body:JSON.stringify(body)});
  const authenticate=async(auth,build,id)=>{assert.equal(auth,"Bearer fixture");assert.equal(id,requestId);return {actor:uid,request}};
  const dependencies={config,db:f.db,authenticate};
  const bad=await checkoutRoute(make({request:requestId,quote:{...quote,amount_cents:19900}}),dependencies);
  assert.equal(bad.status,400);assert.equal(f.reserveCalls(),0);
  const denied=await checkoutRoute(make({request:requestId,quote}),{...dependencies,authenticate:async()=>null});
  assert.equal(denied.status,403);assert.equal(f.reserveCalls(),0);
  const result=await checkoutRoute(make({request:requestId,quote}),dependencies);
  assert.equal(result.status,200);assert.equal((await result.json()).offer_type,"launch");
  f.paid();
  const event={id:"evt_route",object:"event",livemode:false,api_version:STRIPE_VERSION,type:"invoice.paid",data:{object:{object:"invoice",id:invoice.id}}};
  const raw=new TextEncoder().encode(JSON.stringify(event));
  const h=createHmac("sha256",signingSecret).update(String(now)+".").update(raw).digest("hex");
  const wr=await webhookRoute(new Request("https://edge.test",{method:"POST",headers:{"stripe-signature":"t="+now+",v1="+h},body:raw}),{config,db:f.db});
  assert.equal(wr.status,200);assert.equal((await wr.json()).status,"paid");
  assert.equal(f.invoices.size,1);
});
test("trial and paid reserve contend on actual PostgreSQL admission mutex",{skip:!container},async()=>{
  const sql=statement=>{
    const r=spawnSync("docker",["exec","-i",container,"psql","-U","postgres","-v","ON_ERROR_STOP=1","-qAt"],{input:statement,encoding:"utf8"});
    if(r.status!==0)throw Error(r.stderr);return r.stdout.trim();
  };
  sql("update public.subscription_plans set monthly_cents=19900 where code='individual_complete';update private.launch_trial_policy set enabled=true;");
  const u="90000000-0000-4000-8000-000000000001";
  sql("insert into auth.users(id,email,email_confirmed_at) values('"+u+"','race-launch@example.test',now());");
  const w=sql("select set_config('request.jwt.claim.sub','"+u+"',false);select public.personal_workspace_create();").split("\n").at(-1);
  sql("insert into public.subscription_revocations(grant_id,reason) select id,'Synthetic race benefit cleared' from public.subscription_grants where clinic_id='"+w+"' on conflict(grant_id) do nothing;");
  sql("insert into private.launch_qa_identity_allowlist(account_id,clinic_id) values('"+u+"','"+w+"');");
  const q=sql("select set_config('request.jwt.claim.sub','"+u+"',false);select public.plan_request('"+w+"','individual_complete','monthly',repeat('a',48));").split("\n").at(-1);
  const race=statement=>new Promise(resolve=>{
    const p=spawn("docker",["exec","-i",container,"psql","-U","postgres","-v","ON_ERROR_STOP=1","-qAt"]);
    let error="";p.stderr.on("data",x=>error+=x.toString());p.on("close",status=>resolve({status,error}));
    p.stdin.end(statement);
  });
  const results=await Promise.all([
    race("begin;select set_config('request.jwt.claim.sub','"+u+"',true);select public.launch_trial_start('"+w+"','individual_complete');select pg_sleep(1);commit;"),
    race("begin;select public.paid_launch_stripe_reserve_offer('"+q+"','"+u+"','acct_synthetic',false,'launch');select pg_sleep(1);commit;"),
  ]);
  assert.equal(results.filter(r=>r.status===0).length,1,JSON.stringify(results));
  assert.match(results.find(r=>r.status!==0).error,/free_trial_no_automatic_charge|trial_paid_checkout_or_history|paid_launch_benefit_active/);
  assert.equal(sql("select (select count(*) from private.launch_trial_claims where account_id='"+u+"')+(select count(*) from private.paid_launch_reservations where account_id='"+u+"' and state<>'released');"),"1");
});
