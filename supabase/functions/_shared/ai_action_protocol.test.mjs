import { actionDirective, parseProposedAction } from "./ai_action_protocol.mjs";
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
