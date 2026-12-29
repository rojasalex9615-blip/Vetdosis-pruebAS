// Candidate-only Stripe launch adapter for an isolated test account.
// No route registration, real charges, live key or DB grants are enabled here.
export const STRIPE_VERSION = "2026-12-16.endive";
const CONTRACT = Object.freeze({
  individual: { monthly: 5000, annual: 50000 },
  individual_complete: { monthly: 10000, annual: 100000 },
  clinic: { monthly: 30000, annual: 300000 },
});
const REGULAR_CONTRACT = Object.freeze({
  individual: { monthly: 9900, annual: 99000 },
  individual_complete: { monthly: 19900, annual: 199000 },
  clinic: { monthly: 49900, annual: 499000 },
});
const offerOf = r => r.offer_type === "regular" ? "regular" : "launch";
const amountsOf = offer => offer === "regular" ? REGULAR_CONTRACT : CONTRACT;
const require = (condition, message) => { if (!condition) throw new Error(message); };
const uuid = x => typeof x === "string" && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(x);
const ref = (x, prefix) => typeof x === "string" && x.startsWith(prefix) && /^[a-zA-Z0-9_]+$/.test(x);
const id = x => typeof x === "string" ? x : x?.id;
const integer = Number.isSafeInteger;
const one = (list, message) => {
  require(list?.object === "list" && list.has_more === false && Array.isArray(list.data) && list.data.length === 1, message);
  return list.data[0];
};
const testObject = (o, object, prefix) => {
  require(o?.object === object && o.livemode === false && ref(o.id, prefix), "stripe_test_object_mismatch");
  return o;
};
function periodOf(r) {
  require(Object.hasOwn(CONTRACT, r.plan_code) && ["monthly", "annual"].includes(r.period), "invalid_plan");
  require(integer(r.launch_amount) && r.launch_amount > 0, "invalid_reserved_amount");
  return r.period === "monthly" ? "month" : "year";
}
export function launchLookupKey(r) {
  periodOf(r);
  return "vetdosis_qa_" + r.plan_code + "_" + offerOf(r) + "_" + r.period + "_v2";
}
function checkPrice(price, r, creation = false) {
  testObject(price, "price", "price_");
  require(price.currency === "mxn" && price.unit_amount === r.launch_amount &&
    price.type === "recurring" && price.billing_scheme === "per_unit" &&
    price.tax_behavior === "inclusive" && price.recurring?.interval === periodOf(r) &&
    price.recurring?.interval_count === 1 && price.recurring?.usage_type === "licensed",
  "stripe_price_mismatch");
  if (creation) require(price.active === true && price.lookup_key === launchLookupKey(r) &&
    r.launch_amount === amountsOf(offerOf(r))[r.plan_code][r.period], "stripe_price_not_allowlisted");
  else require(r.provider_price === price.id, "stripe_price_binding_conflict");
  return price.id;
}
function validReservation(r, account) {
  require(r && uuid(r.id) && uuid(r.request_id) && uuid(r.clinic_id) &&
    r.provider_account === account && r.provider_livemode === false, "reservation_context_mismatch");
  periodOf(r);
  return r;
}
function checkLine(line, r, priceId) {
  require(line?.quantity === 1 && line.currency === "mxn" &&
    line.amount_total === r.launch_amount && line.amount_subtotal === r.launch_amount &&
    (line.amount_discount ?? 0) === 0 && id(line.price) === priceId, "stripe_session_line_mismatch");
}
function checkSession(session, r, priceId, customer) {
  testObject(session, "checkout.session", "cs_test_");
  require(session.mode === "subscription" && session.client_reference_id === r.request_id &&
    id(session.customer) === customer && session.currency === "mxn" &&
    session.amount_total === r.launch_amount && session.amount_subtotal === r.launch_amount &&
    session.automatic_tax?.enabled === false && session.recovered_from == null &&
    session.total_details?.amount_discount === 0 && session.total_details?.amount_shipping === 0,
  "stripe_session_binding_conflict");
  if (r.provider_session != null) require(session.id === r.provider_session, "stripe_session_binding_conflict");
  checkLine(one(session.line_items, "stripe_session_line_count"), r, priceId);
  return session;
}
function checkSubscription(subscription, r, priceId, customer) {
  testObject(subscription, "subscription", "sub_");
  require(id(subscription.customer) === customer && subscription.collection_method === "charge_automatically" &&
    subscription.automatic_tax?.enabled === false && subscription.trial_start == null &&
    subscription.trial_end == null, "stripe_subscription_binding_conflict");
  if (r.provider_subscription) require(subscription.id === r.provider_subscription, "stripe_subscription_binding_conflict");
  const item = one(subscription.items, "stripe_subscription_item_count");
  require(ref(item.id, "si_") && item.quantity === 1 &&
    id(item.subscription) === subscription.id && item.price?.id === priceId, "stripe_subscription_item_mismatch");
  checkPrice(item.price, {...r, provider_price: priceId});
  return item;
}
export class StripeSandboxClient {
  constructor({ secret, account, launchPriceIds, regularPriceIds, fetchImpl = fetch }) {
    require(typeof secret === "string" && /^(?:rk|sk)_test_[A-Za-z0-9]+$/.test(secret), "stripe_test_key_required");
    require(ref(account, "acct_"), "stripe_account_required");
    this.account = account;
    // Server-only configuration of the six verified immutable sandbox IDs.
    const maps={launch:launchPriceIds,regular:regularPriceIds};
    const ids = Object.values(maps).flatMap(m=>Object.entries(CONTRACT).flatMap(([plan, periods]) =>
      Object.keys(periods).map(period => m?.[plan]?.[period])));
    require(ids.every(x => ref(x, "price_")) && new Set(ids).size === 12,
      "stripe_launch_price_allowlist_required");
    const freezeMap = m => Object.freeze(Object.fromEntries(Object.entries(CONTRACT).map(([plan, periods]) => [plan,
      Object.freeze(Object.fromEntries(Object.keys(periods).map(period => [period, m[plan][period]])))])));
    this.priceIds=Object.freeze({launch:freezeMap(launchPriceIds),regular:freezeMap(regularPriceIds)});
    this._fetch = async (path, query, form, idempotency) => {
      require(/^\/v1\/[a-z_]+(?:\/[a-zA-Z0-9_]+)*$/.test(path), "stripe_api_path_invalid");
      const url = new URL(path, "https://api.stripe.com");
      if (query) url.search = new URLSearchParams(query).toString();
      const headers = { Authorization: "Bearer " + secret, "Stripe-Version": STRIPE_VERSION };
      if (form) headers["Content-Type"] = "application/x-www-form-urlencoded";
      if (idempotency) headers["Idempotency-Key"] = idempotency;
      const response = await fetchImpl(url, {
        method: form ? "POST" : "GET", headers, body: form ? new URLSearchParams(form) : undefined,
        redirect: "error", signal: AbortSignal.timeout(15000),
      });
      require(response.ok === true, "stripe_provider_unavailable");
      return await response.json();
    };
  }
  async assertAccount() {
    const a = await this._fetch("/v1/account");
    require(a?.object === "account" && a.id === this.account, "stripe_account_mismatch");
  }
  async launchPrice(r) {
    const price = one(await this._fetch("/v1/prices", {
      "lookup_keys[]": launchLookupKey(r), active: "true", limit: "2",
    }), "stripe_price_lookup_count");
    checkPrice(price, r, true);
    require(price.id === this.priceIds[offerOf(r)][r.plan_code][r.period], "stripe_price_id_not_allowlisted");
    return price;
  }
  async createCustomer(r) {
    const c = await this._fetch("/v1/customers", null, {
      "metadata[vetdosis_reservation]": r.id, "metadata[vetdosis_request]": r.request_id,
    }, "vetdosis:launch:customer:" + r.id);
    testObject(c, "customer", "cus_");
    require(c.metadata?.vetdosis_reservation === r.id && c.metadata?.vetdosis_request === r.request_id,
      "stripe_customer_binding_conflict");
    return c;
  }
  async createCheckout(r, priceId, customer, origin) {
    const u = new URL(origin);
    require(u.protocol === "https:" && !u.username && !u.password &&
      !u.search && !u.hash, "https_origin_required");
    const s = await this._fetch("/v1/checkout/sessions", null, {
      mode: "subscription",
      client_reference_id: r.request_id,
      customer, "line_items[0][price]": priceId, "line_items[0][quantity]": "1",
      "automatic_tax[enabled]": "false",
      "adaptive_pricing[enabled]": "false",
      allow_promotion_codes: "false",
      // The free trial is strictly independent and never passes through Checkout.
      "subscription_data[metadata][vetdosis_reservation]": r.id,
      "subscription_data[metadata][vetdosis_request]": r.request_id,
      "metadata[vetdosis_reservation]": r.id,
      "metadata[vetdosis_request]": r.request_id,
      integration_identifier: "vetdosis-launch-qavmzrta",
      success_url: new URL("/?subscription=review", u).toString(),
      cancel_url: new URL("/?subscription=cancelled", u).toString(),
    }, "vetdosis:launch:session:" + r.id);
    testObject(s, "checkout.session", "cs_test_");
    // Re-read authoritative returned session and complete line list before binding.
    return await this.session(s.id);
  }
  async session(sid) {
    require(ref(sid, "cs_test_"), "stripe_session_id_invalid");
    const s = testObject(await this._fetch("/v1/checkout/sessions/" + sid),
      "checkout.session", "cs_test_");
    require(s.id === sid, "stripe_session_id_mismatch");
    return {...s, line_items: await this._fetch("/v1/checkout/sessions/" + sid + "/line_items", {limit:"2"})};
  }
  async sessionForSubscription(sub) {
    require(ref(sub, "sub_"), "stripe_subscription_id_invalid");
    const s = one(await this._fetch("/v1/checkout/sessions", {subscription:sub,limit:"2"}), "stripe_subscription_session_count");
    require(id(s.subscription) === sub, "stripe_session_subscription_mismatch");
    return await this.session(s.id);
  }
  async subscription(sub) {
    require(ref(sub, "sub_"), "stripe_subscription_id_invalid");
    const s = testObject(await this._fetch("/v1/subscriptions/" + sub), "subscription", "sub_");
    require(s.id === sub, "stripe_subscription_id_mismatch");
    return s;
  }
  async invoice(invoiceId) {
    require(ref(invoiceId, "in_"), "stripe_invoice_id_invalid");
    const i = testObject(await this._fetch("/v1/invoices/" + invoiceId), "invoice", "in_");
    require(i.id === invoiceId, "stripe_invoice_id_mismatch");
    return {...i, lines: await this._fetch("/v1/invoices/" + invoiceId + "/lines", {limit:"2"})};
  }
  async riskEvidence(e) {
    const o=e.data?.object;
    let chargeId, objectId;
    if(e.type==="charge.refunded"){
      require(o?.object==="charge" && ref(o.id,"ch_"),"stripe_risk_object_mismatch");
      objectId=o.id;chargeId=o.id;
    }else if(e.type==="charge.dispute.created"){
      require(o?.object==="dispute" && ref(o.id,"dp_"),"stripe_risk_object_mismatch");
      const d=testObject(await this._fetch("/v1/disputes/"+o.id),"dispute","dp_");
      require(d.id===o.id,"stripe_risk_object_mismatch");objectId=d.id;chargeId=id(d.charge);
    }else if(e.type==="radar.early_fraud_warning.created"){
      require(o?.object==="radar.early_fraud_warning" && ref(o.id,"issfr_"),"stripe_risk_object_mismatch");
      const f=testObject(await this._fetch("/v1/radar/early_fraud_warnings/"+o.id),"radar.early_fraud_warning","issfr_");
      require(f.id===o.id,"stripe_risk_object_mismatch");objectId=f.id;chargeId=id(f.charge);
    }else throw Error("stripe_risk_object_mismatch");
    require(ref(chargeId,"ch_"),"stripe_risk_charge_required");
    const ch=testObject(await this._fetch("/v1/charges/"+chargeId),"charge","ch_");
    require(ch.id===chargeId && ref(id(ch.payment_intent),"pi_") && ref(id(ch.customer),"cus_") &&
      ch.currency==="mxn" && integer(ch.amount) && ch.amount>0 && integer(ch.amount_refunded) &&
      ch.amount_refunded>=0 && ch.amount_refunded<=ch.amount && typeof ch.disputed==="boolean" &&
      (e.type!=="charge.refunded" || ch.amount_refunded>0),"stripe_risk_charge_invalid");
    return {object:objectId,charge:ch.id,intent:id(ch.payment_intent),customer:id(ch.customer),
      amount:ch.amount,refunded:ch.amount_refunded,disputed:ch.disputed};
  }
  async paidEvidence(i, r) {
    const ip = one(await this._fetch("/v1/invoice_payments",{invoice:i.id,limit:"2"}), "stripe_invoice_payment_count");
    testObject(ip, "invoice_payment", "inpay_");
    require(id(ip.invoice) === i.id && ip.status === "paid" &&
      ip.currency === "mxn" && ip.amount_paid === r.launch_amount && ip.payment?.type === "payment_intent" &&
      ref(id(ip.payment.payment_intent), "pi_"), "stripe_payment_not_confirmed");
    const piId = id(ip.payment.payment_intent);
    const pi = testObject(await this._fetch("/v1/payment_intents/" + piId), "payment_intent", "pi_");
    require(pi.id === piId && id(pi.customer) === r.provider_customer && pi.currency === "mxn" &&
      pi.status === "succeeded" && pi.amount_received === r.launch_amount && pi.amount === r.launch_amount,
    "stripe_payment_not_confirmed");
    require(ref(id(pi.latest_charge), "ch_"), "stripe_charge_required");
    const ch = testObject(await this._fetch("/v1/charges/" + id(pi.latest_charge)), "charge", "ch_");
    require(ch.id === id(pi.latest_charge) && id(ch.payment_intent) === pi.id &&
      id(ch.customer) === r.provider_customer && ch.currency === "mxn" && ch.paid === true &&
      ch.captured === true && ch.status === "succeeded" && ch.amount === r.launch_amount &&
      ch.amount_refunded === 0 && ch.refunded === false && ch.disputed === false,
    "stripe_charge_not_confirmed");
    return {paymentIntent: pi.id, charge: ch.id};
  }
}
// db functions are trusted private server calls. request must be obtained from
// billing_request_read using the authenticated request, not supplied from JSON.
export async function createLaunchCheckout({stripe, db, request, actor, quote, origin, nowMs=Date.now()}) {
  require(uuid(actor) && uuid(request?.id) && request.requested_by === actor &&
    uuid(request.clinic_id) && Object.hasOwn(CONTRACT, request.plan_code) &&
    ["monthly","annual"].includes(request.period), "invalid_authenticated_request");
  // Explicit consent to exact displayed recurring terms. No silent fallback to regular.
  require(quote?.accepted === true && quote.plan_code === request.plan_code &&
    quote.period === request.period && ["launch","regular"].includes(quote.offer_type) &&
    quote.amount_cents === amountsOf(quote.offer_type)[request.plan_code][request.period] &&
    (quote.offer_type!=="regular" || quote.amount_cents===request.price_cents) &&
    quote.currency === "mxn" && quote.tax_inclusive === true, "launch_quote_consent_required");
  require(!request.trial_until || (Number.isFinite(Date.parse(request.trial_until)) && Date.parse(request.trial_until) <= nowMs),
    "free_trial_or_benefit_active");
  await stripe.assertAccount();
  let r = validReservation(await db.reserve(request.id, actor, stripe.account, false, quote.offer_type), stripe.account);
  require(r.request_id === request.id && r.clinic_id === request.clinic_id && r.account_id === actor &&
    r.plan_code === request.plan_code && r.period === request.period && r.version === request.plan_version &&
    r.regular_amount === request.price_cents && r.launch_amount === quote.amount_cents && offerOf(r)===quote.offer_type,
  "reservation_request_conflict");
  let session;
  if (r.state === "bound") {
    session = checkSession(await stripe.session(r.provider_session), r, r.provider_price, r.provider_customer);
  } else {
    require(r.state === "reserved", "launch_reservation_closed");
    // Stripe can forget idempotency keys after 24h. Never create a fresh session
    // on an unresolved reservation after the conservative 20h retry boundary.
    const age = nowMs - Date.parse(r.created_at);
    require(Number.isFinite(age) && age >= -60000 && age < 20*3600*1000, "launch_checkout_reconciliation_required");
    const price = await stripe.launchPrice(r);
    const customer = await stripe.createCustomer(r);
    session = checkSession(await stripe.createCheckout(r, price.id, customer.id, origin),
      r, price.id, customer.id);
    r = validReservation(await db.bind(r.id, stripe.account, false, session.id, customer.id, price.id), stripe.account);
    require(r.state === "bound" && r.provider_session === session.id && r.provider_customer === customer.id &&
      r.provider_price === price.id, "launch_binding_not_committed");
  }
  require(session.status === "open" && session.payment_status === "unpaid" && session.subscription == null &&
    integer(session.expires_at) && session.expires_at > Math.floor(nowMs/1000), "checkout_not_open");
  const url = new URL(session.url);
  require(url.protocol === "https:" && url.hostname === "checkout.stripe.com" && !url.username && !url.password &&
    url.pathname.includes(session.id), "invalid_checkout_url");
  return {url:url.toString(), reservation_id:r.id, amount_cents:r.launch_amount,
    period:r.period, offer_type:offerOf(r), currency:"mxn", expires_at:session.expires_at};
}
async function resolveBySubscription(stripe, db, subId) {
  let r = await db.find(subId, stripe.account, false);
  if (r) return validReservation(r,stripe.account);
  const s = await stripe.sessionForSubscription(subId);
  r = await db.find(s.id, stripe.account, false);
  require(r, "launch_binding_not_found");
  return validReservation(r,stripe.account);
}
function subscriptionIdOf(i) {
  return i.parent?.type === "subscription_details" ? id(i.parent.subscription_details?.subscription) : null;
}
function checkInvoice(i, subscription, item, r) {
  const subId = subscriptionIdOf(i);
  require(subId === subscription.id && id(i.customer) === r.provider_customer &&
    i.status === "paid" && i.currency === "mxn" && i.collection_method === "charge_automatically" &&
    i.amount_paid === r.launch_amount && i.amount_due === r.launch_amount &&
    i.total === r.launch_amount && i.amount_remaining === 0 &&
    i.amount_overpaid === 0 && i.amount_shipping === 0 && i.starting_balance === 0 &&
    i.post_payment_credit_notes_amount === 0 && i.pre_payment_credit_notes_amount === 0 &&
    i.automatic_tax?.enabled === false &&
    Array.isArray(i.discounts) && i.discounts.length === 0 &&
    Array.isArray(i.total_discount_amounts) && i.total_discount_amounts.length === 0 &&
    ["subscription_create", "subscription_cycle"].includes(i.billing_reason),
  "stripe_invoice_mismatch");
  const line = one(i.lines, "stripe_invoice_line_count");
  const details = line.parent?.type === "subscription_item_details" ? line.parent.subscription_item_details : null;
  require(line.object === "line_item" && line.livemode === false && line.currency === "mxn" &&
    line.quantity === 1 && line.amount === r.launch_amount &&
    line.pricing?.type === "price_details" && id(line.pricing?.price_details?.price) === r.provider_price &&
    details?.proration === false && id(details.subscription) === subId &&
    id(details.subscription_item) === item.id && details.invoice_item == null &&
    Array.isArray(line.discounts) && line.discounts.length === 0 &&
    Array.isArray(line.discount_amounts) && line.discount_amounts.length === 0 &&
    integer(line.period?.start) && integer(line.period?.end) && line.period.end > line.period.start,
  "stripe_invoice_line_mismatch");
  return {start:new Date(line.period.start*1000).toISOString(),end:new Date(line.period.end*1000).toISOString()};
}
async function processInvoice(stripe, db, invoiceId, eventId, expectedSession=null) {
  const i = await stripe.invoice(invoiceId);
  const subId = subscriptionIdOf(i);
  require(ref(subId, "sub_"), "stripe_invoice_no_subscription");
  const r = await resolveBySubscription(stripe,db,subId);
  const s = checkSession(await stripe.session(r.provider_session),r,r.provider_price,r.provider_customer);
  require((!expectedSession || s.id === expectedSession) && s.status === "complete" &&
    s.payment_status === "paid" && id(s.subscription) === subId, "stripe_checkout_not_paid");
  const subscription = await stripe.subscription(subId);
  const item = checkSubscription(subscription,r,r.provider_price,r.provider_customer);
  // Initial confirmation requires active current subscription; delayed or wrong periods fail closed.
  // A previously recorded invoice can be replayed after cancellation without creating a grant.
  const previouslyRecorded = await db.hasInvoice(invoiceId, r.id, stripe.account, false);
  require(subscription.status === "active" || previouslyRecorded === true, "stripe_subscription_not_active");
  const {start,end} = checkInvoice(i,subscription,item,r);
  if (!previouslyRecorded) {
    require(id(subscription.latest_invoice) === i.id &&
      item.current_period_start === Date.parse(start)/1000 &&
      item.current_period_end === Date.parse(end)/1000, "stripe_invoice_not_current_period");
  }
  require(i.billing_reason !== "subscription_create" || id(s.invoice) === i.id, "stripe_initial_invoice_binding_conflict");
  const payment = await stripe.paidEvidence(i,r);
  return await db.applyInvoice({
    reservation:r.id, account:stripe.account, livemode:false, session:s.id, customer:r.provider_customer,
    price:r.provider_price, subscription:subId, invoice:i.id, event:eventId, amount:r.launch_amount,
    currency:"mxn", start, end, reason:i.billing_reason, paymentIntent:payment.paymentIntent, charge:payment.charge,
  });
}
// Signature validation on raw bytes rather than on a reserialized JSON body.
export async function parseSignedStripeEvent(raw, header, secret, nowSeconds=Math.floor(Date.now()/1000)) {
  require(raw instanceof Uint8Array && raw.length <= 500000 && raw.length > 0 &&
    typeof secret === "string" && secret.length > 0 && typeof header === "string", "invalid_signature");
  const parts=header.split(",").map(x=>x.trim());
  const t=parts.filter(x=>x.startsWith("t=")); const v=parts.filter(x=>/^v1=[0-9a-f]{64}$/i.test(x));
  require(t.length===1 && /^\d+$/.test(t[0].slice(2)) && v.length>0 &&
    Math.abs(nowSeconds-Number(t[0].slice(2)))<=300,"invalid_signature");
  const enc=new TextEncoder();
  const prefix=enc.encode(t[0].slice(2)+".");
  const signed=new Uint8Array(prefix.length+raw.length); signed.set(prefix); signed.set(raw,prefix.length);
  const key=await crypto.subtle.importKey("raw",enc.encode(secret),{name:"HMAC",hash:"SHA-256"},false,["sign"]);
  const bytes=new Uint8Array(await crypto.subtle.sign("HMAC",key,signed));
  const hex=Array.from(bytes,b=>b.toString(16).padStart(2,"0")).join("");
  let match=false;
  for(const value of v){let diff=0;const x=value.slice(3).toLowerCase();
    for(let j=0;j<hex.length;j++)diff|=hex.charCodeAt(j)^x.charCodeAt(j);
    match = match || diff===0;
  }
  require(match,"invalid_signature");
  return JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(raw));
}
export async function handleLaunchWebhook({stripe,db,raw,header,secret,nowSeconds=Math.floor(Date.now()/1000)}) {
  const e=await parseSignedStripeEvent(raw,header,secret,nowSeconds);
  require(e.object==="event" && ref(e.id,"evt_") && e.livemode===false &&
    e.api_version===STRIPE_VERSION && (!e.account || e.account===stripe.account) &&
    typeof e.type==="string","stripe_event_context_mismatch");
  const o=e.data?.object;
  await stripe.assertAccount();
  if(e.type==="invoice.paid") {
    require(o?.object==="invoice","stripe_event_object_mismatch");
    return {status:"paid",result:await processInvoice(stripe,db,o.id,e.id)};
  }
  if(["checkout.session.completed","checkout.session.async_payment_succeeded","checkout.session.expired"].includes(e.type)) {
    require(o?.object==="checkout.session","stripe_event_object_mismatch");
    const r=validReservation(await db.find(o.id,stripe.account,false),stripe.account);
    const s=checkSession(await stripe.session(o.id),r,r.provider_price,r.provider_customer);
    if(e.type==="checkout.session.expired"){
      require(s.status==="expired" && s.payment_status==="unpaid" && s.subscription==null &&
        s.invoice==null && s.payment_intent==null && integer(s.expires_at) && s.expires_at<=nowSeconds,
      "stripe_expiry_not_confirmed");
      return {status:"released",result:await db.terminal(r.id,stripe.account,false,s.id,e.id,"expired_unpaid_session")};
    }
    if(s.status!=="complete" || s.payment_status!=="paid") return {status:"pending"};
    require(ref(id(s.invoice),"in_"),"stripe_initial_invoice_required");
    return {status:"paid",result:await processInvoice(stripe,db,id(s.invoice),e.id,s.id)};
  }
  if(["customer.subscription.deleted","customer.subscription.updated","customer.subscription.created"].includes(e.type)){
    require(o?.object==="subscription","stripe_event_object_mismatch");
    const r=await resolveBySubscription(stripe,db,o.id);
    const subscription=await stripe.subscription(o.id);
    checkSubscription(subscription,r,r.provider_price,r.provider_customer);
    if(subscription.status==="canceled"){
      // A completed but never-paid canceled subscription is not an unpaid expired checkout.
      require(["paid","ended"].includes(r.state),"launch_terminal_reconciliation_required");
      return {status:"ended",result:await db.terminal(r.id,stripe.account,false,subscription.id,e.id,"ended_subscription")};
    }
    return {status:"pending"};
  }
  if(e.type==="invoice.payment_failed" || e.type==="checkout.session.async_payment_failed"){
    // Failed payment and pending cancellation do not recycle a slot or extend a grant.
    return {status:"payment_pending"};
  }
  if(["charge.refunded","charge.dispute.created","radar.early_fraud_warning.created"].includes(e.type)){
    // Canonical risk object -> charge -> existing immutable receipt binding.
    // Unknown or not-yet-bound risks are retried for operator reconciliation,
    // not acknowledged as processed. Never infer from event metadata.
    const risk=await stripe.riskEvidence(e);
    const binding=await db.lookupCharge(risk.charge,stripe.account,false);
    require(binding && binding.charge===risk.charge && binding.intent===risk.intent &&
      binding.customer===risk.customer && binding.amount===risk.amount && binding.currency==="mxn",
      "stripe_risk_event_reconciliation_required");
    return {status:"risk_pending_review",result:await db.recordRisk({event:e.id,type:e.type,...risk,
      account:stripe.account,livemode:false})};
  }
  return {status:"ignored"};
}

// Future internal RPC connection. The proposal revokes ALL runtime execution;
// this mapping intentionally has no public Edge Function or credentials.
export function paidLaunchRpc(rpc) {
  async function call(name,args) {
    const {data,error}=await rpc(name,args);
    if(error) {
      const allowed=["paid_launch_exhausted","paid_launch_capacity_pending","paid_launch_benefit_active",
        "free_trial_no_automatic_charge","paid_launch_already_reserved_or_consumed","previous_paid_subscription",
        "paid_launch_stripe_disabled_or_wrong_account","paid_launch_risk_review_pending","paid_launch_offer_available","paid_launch_offer_conflict","paid_launch_workspace_checkout_pending"];
      const code=allowed.find(v=>error?.message===v);
      throw new Error(code || "paid_launch_database_denied");
    }
    return data;
  }
  return {
    reserve: (request,actor,account,live,offer="launch") => call("paid_launch_stripe_reserve_offer",{
      p_request:request,p_actor:actor,p_account:account,p_live:live,p_offer:offer}),
    find: (reference,account,live) => call("paid_launch_stripe_find",{
      p_ref:reference,p_account:account,p_live:live}),
    bind: (reservation,account,live,session,customer,price) => call("paid_launch_stripe_bind",{
      p_id:reservation,p_account:account,p_live:live,p_session:session,p_customer:customer,p_price:price}),
    hasInvoice: (invoice,reservation,account,live) => call("paid_launch_stripe_has_invoice",{
      p_invoice:invoice,p_reservation:reservation,p_account:account,p_live:live}),
    applyInvoice: (i) => call("paid_launch_stripe_invoice",{
      p_id:i.reservation,p_account:i.account,p_live:i.livemode,p_session:i.session,
      p_customer:i.customer,p_price:i.price,p_subscription:i.subscription,p_invoice:i.invoice,
      p_event:i.event,p_amount:i.amount,p_currency:i.currency,p_start:i.start,p_end:i.end,
      p_reason:i.reason,p_intent:i.paymentIntent,p_charge:i.charge}),
    lookupCharge: (charge,account,live) => call("paid_launch_stripe_charge_lookup",{
      p_charge:charge,p_account:account,p_live:live}),
    recordRisk: r => call("paid_launch_stripe_record_risk",{
      p_event:r.event,p_type:r.type,p_object:r.object,p_charge:r.charge,p_account:r.account,
      p_live:r.livemode,p_intent:r.intent,p_customer:r.customer,p_amount:r.amount,
      p_refunded:r.refunded,p_disputed:r.disputed}),
    terminal: (reservation,account,live,reference,event,outcome) => call("paid_launch_stripe_terminal",{
      p_id:reservation,p_account:account,p_live:live,p_ref:reference,p_event:event,p_outcome:outcome}),
  };
}
