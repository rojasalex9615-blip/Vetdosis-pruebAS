import test from "node:test";
import assert from "node:assert/strict";
import {validateToolProposal as validate} from "../functions/_shared/ai_tool_contract.mjs";
test("accepts bounded catalog query and allowed navigation",()=>{
 assert.deepEqual(validate({name:"catalog_search",arguments:{query:" pimobendan "}}),{name:"catalog_search",arguments:{query:"pimobendan"}});
 assert.deepEqual(validate({name:"open_module",arguments:{route:"agenda"}}),{name:"open_module",arguments:{route:"agenda"}});
 assert.deepEqual(validate({name:"open_calculator",arguments:{}}),{name:"open_calculator",arguments:{}});
});
test("rejects unknown tools, extra arguments and unsafe routes",()=>{
 for(const p of [null,[],{name:"delete_patient",arguments:{}},{name:"open_module",arguments:{route:"https://example.com"}},{name:"open_calculator",arguments:{dose:5}},{name:"catalog_search",arguments:{query:"x".repeat(121)}},{name:"catalog_search",arguments:{query:" "}}]) assert.throws(()=>validate(p));
});
