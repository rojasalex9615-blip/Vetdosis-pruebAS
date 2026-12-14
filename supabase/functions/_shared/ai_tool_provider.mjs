import { validateToolProposal } from "./ai_tool_contract.mjs";
const definitions = [
 {name:"catalog_search",description:"Propose public catalog search. Never include patient data.",parameters:{type:"object",properties:{query:{type:"string"}},required:["query"]}},
 {name:"open_module",description:"Propose navigation to an allowed module.",parameters:{type:"object",properties:{route:{type:"string",enum:["vademecum","calculators","laboratory","agenda"]}},required:["route"]}},
 {name:"open_calculator",description:"Open existing calculator; never supply a dose.",parameters:{type:"object",properties:{}}}
];
// Explicit opt-in by caller; no mutation of existing request.
export function withProposalTools(provider, request) {
 if(provider==="google") return {...request,body:{...request.body,tools:[{functionDeclarations:definitions}],toolConfig:{functionCallingConfig:{mode:"AUTO"}}}};
 if(provider==="zai") return {...request,body:{...request.body,tools:definitions.map(d=>({type:"function",function:d})),tool_choice:"auto"}};
 throw Error("unsupported_tool_provider");
}
// Proposals are untrusted and never executed by this adapter.
export function readProposal(provider,data) {
 let calls;
 if(provider==="google") calls=(data?.candidates?.[0]?.content?.parts??[]).filter(p=>p.functionCall).map(p=>({name:p.functionCall.name,arguments:p.functionCall.args??{}}));
 else if(provider==="zai") calls=(data?.choices?.[0]?.message?.tool_calls??[]).map(c=>{if(c.type!=="function")throw Error("invalid_tool");return {name:c.function.name,arguments:JSON.parse(c.function.arguments)}});
 else throw Error("unsupported_tool_provider");
 if(calls.length>1) throw Error("multiple_tool_proposals");
 return calls.length===0?null:validateToolProposal(calls[0]);
}
