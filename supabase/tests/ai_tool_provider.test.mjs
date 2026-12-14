import test from "node:test";
import assert from "node:assert/strict";
import {withProposalTools,readProposal} from "../functions/_shared/ai_tool_provider.mjs";
test("Gemini proposal and non-mutating request",()=>{
 const request={body:{model:"example"}};
 assert.equal(withProposalTools("google",request).body.tools[0].functionDeclarations.length,3);
 assert.equal(request.body.tools,undefined);
 assert.deepEqual(readProposal("google",{candidates:[{content:{parts:[{functionCall:{name:"open_calculator",args:{}}}]}}]}),{name:"open_calculator",arguments:{}});
});
test("GLM proposal and malformed arguments",()=>{
 assert.equal(withProposalTools("zai",{body:{}}).body.tools.length,3);
 const data=args=>({choices:[{message:{tool_calls:[{type:"function",function:{name:"catalog_search",arguments:args}}]}}]});
 assert.deepEqual(readProposal("zai",data('{"query":"pimobendan"}')),{name:"catalog_search",arguments:{query:"pimobendan"}});
 assert.throws(()=>readProposal("zai",data("not json")));
 assert.throws(()=>readProposal("zai",data('{"query":"x","dose":5}')));
 assert.equal(readProposal("zai",{choices:[{message:{content:"hello"}}]}),null);
});
test("rejects multiple calls and unsupported provider",()=>{
 assert.throws(()=>readProposal("google",{candidates:[{content:{parts:[{functionCall:{name:"open_calculator"}},{functionCall:{name:"open_calculator"}}]}}]}));
 assert.throws(()=>withProposalTools("unknown",{body:{}}));
});
