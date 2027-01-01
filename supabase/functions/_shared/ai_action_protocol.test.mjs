import { actionDirective, parseProposedAction, validActionRequest, actionMessages, proposalBody } from "./ai_action_protocol.mjs";
import assert from "node:assert/strict";
import test from "node:test";
test("only exact allowed proposal is accepted", () => {
  assert.ok(actionDirective("patient_intake"));
  assert.equal(actionDirective("arbitrary_route"), null);
  assert.equal(parseProposedAction('{"version":1,"action":"patient_intake"}', "patient_intake"), "patient_intake");
  assert.equal(parseProposedAction('{"version":1,"action":"brand"}', "patient_intake"), null);
  assert.equal(parseProposedAction('{"version":1,"action":"patient_intake","data":{"name":"injected"}}', "patient_intake"), null);
  assert.equal(parseProposedAction('{"version":1,"action":"patient_intake"} and text', "patient_intake"), null);
});
test("action endpoint accepts only consented requests and excludes unrelated context", () => {
  const input = {action:"send", chat:"fixture-chat", connection:"fixture-connection",
    model:"fixture-model", message:"Abre el formulario de registro de un paciente nuevo",
    operation:"fixture-operation", personal:false, team:false, consent:true, action_kind:"patient_intake"};
  assert.equal(validActionRequest(input), true);
  for (const change of [{consent:false},{personal:true},{team:true},{action:"models"},{action:"save_key"},{key:"fixture-secret"},{action_kind:"other"},{history:["prior private chat"]}])
    assert.equal(validActionRequest({...input,...change}),false);
  const messages=actionMessages("system policy","no-dose policy",input);
  assert.equal(messages.length,4);
  assert.equal(messages.at(-1).content,input.message);
  assert.equal(messages.filter(m=>m.role==="user").length,1);
  assert.equal(proposalBody(null),"No hubo una propuesta de navegación válida. Puedes abrir la vista localmente.");
  assert.ok(!proposalBody("<injected>").includes("injected"));
});
