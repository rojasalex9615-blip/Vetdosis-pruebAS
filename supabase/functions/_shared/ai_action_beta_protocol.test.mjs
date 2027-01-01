import { test } from "node:test";
import assert from "node:assert/strict";
import { canonicalIntent, betaActionKinds, validActionRequest, actionMessages, parseProposedAction, publicActionEnabled, publicActionAuthorized } from "./ai_action_beta_protocol.mjs";
const request = kind => ({action:"send",chat:"chat",connection:"key",model:"fixture",operation:"op",personal:false,team:false,consent:true,action_kind:kind,message:canonicalIntent(kind)});
test("gate is closed absent, false and malformed",()=>{for (const v of [undefined,null,false,"false","TRUE"," true "]) assert.equal(publicActionEnabled(v),false);assert.equal(publicActionEnabled("true"),true);});
test("six intents exact; no names, dates, context, mutations or arbitrary actions",()=>{
   assert.equal(betaActionKinds.length,6);
   for(const kind of betaActionKinds) {
      const input=request(kind);assert.equal(validActionRequest(input),true);
      const result=actionMessages("secret policy","secret doses",input);
      assert.equal(result.length,2);assert.equal(result[1].content,input.message);
      assert.doesNotMatch(JSON.stringify(result),/secret/);
      for(const bad of [{...input,message:"Luna mañana 10:00"},{...input,consent:false},{...input,personal:true},{...input,team:true},{...input,context:"patient records"}]) assert.equal(validActionRequest(bad),false);
   }
   for(const kind of ["prescription","dose","sql","delete","__proto__","constructor"]) assert.equal(validActionRequest(request(kind)),false);
});
test("untrusted provider must return exactly the same safe intent",()=>{
   for(const kind of betaActionKinds){
      assert.equal(parseProposedAction(JSON.stringify({version:1,action:kind}),kind),kind);
      for(const out of ['{"version":1,"action":"sql"}',JSON.stringify({version:1,action:kind,execute:true}),JSON.stringify({version:2,action:kind}),'open '+kind]) assert.equal(parseProposedAction(out,kind),null);
   }
});

test("QA mode restricts synthetic actor and elapsed window; public requires explicit mode",()=>{
  const actor="11111111-1111-4111-8111-111111111111",other="22222222-2222-4222-8222-222222222222";
  const now=Date.parse("2027-01-01T00:00:00Z");
  assert.equal(publicActionAuthorized("qa",actor,actor,"2027-01-01T01:00:00Z",now),true);
  for (const expiration of ["2027-01-01T00:00:00Z","2027-01-01T02:00:01Z","invalid",undefined]) assert.equal(publicActionAuthorized("qa",actor,actor,expiration,now),false);
  assert.equal(publicActionAuthorized("qa",other,actor,"2027-01-01T01:00:00Z",now),false);
  assert.equal(publicActionAuthorized(undefined,actor,actor,"2027-01-01T01:00:00Z",now),false);
  assert.equal(publicActionAuthorized("public",actor,undefined,undefined,now),true);
  assert.equal(publicActionAuthorized("public","not-an-identity",undefined,undefined,now),false);
});
