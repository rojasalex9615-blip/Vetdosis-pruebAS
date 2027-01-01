import { test } from "node:test";
import assert from "node:assert/strict";
import { canonicalIntent, betaActionKinds, validActionRequest, actionMessages, parseProposedAction, publicActionEnabled } from "./ai_action_beta_protocol.mjs";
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
