// End-to-end mock of the tool-adapter contract.
//
// This test composes the real adapters (request -> provider response ->
// providerToolCalls -> mock dispatcher) for every provider, with no network
// and no payment call. It does NOT prove that ai-gateway dispatches tools: the
// gateway is intentionally not wired in this PR, which is scoped to JSON draft
// extraction (see docs/ai-operational-tools-design.md). The only effect a
// dispatched call may produce here is a JSON draft or a bounded read.
import test from "node:test";
import assert from "node:assert/strict";
import {
  operationalProviderTools,
  providerRequest,
  providerToolCalls,
} from "../functions/_shared/ai_providers.mjs";

const providers = ["openai", "google", "anthropic", "zai"];
const draft = {
  direction: "ingreso",
  method: "transferencia",
  amount: "250.00",
  provider: "Banco sintético",
  external_reference: "referencia-sintética",
  occurred_at: "2026-12-05T16:30:00-06:00",
  notes: "",
};

function mockProviderResponse(provider, name, args) {
  if (provider === "openai") {
    return { output: [{ type: "function_call", name, arguments: JSON.stringify(args) }] };
  }
  if (provider === "anthropic") {
    return { content: [{ type: "tool_use", name, input: args }] };
  }
  if (provider === "google") {
    return {
      candidates: [{ content: { parts: [{ functionCall: { name, args } }] } }],
    };
  }
  return {
    choices: [{
      message: {
        tool_calls: [{ function: { name, arguments: JSON.stringify(args) } }],
      },
    }],
  };
}

// The mock dispatcher only knows how to return a JSON draft or a bounded read.
// It has no capture, reconcile, commit or gateway call by design.
function mockDispatch(calls) {
  return calls.map((call) => {
    if (call.name === "payment.reference.prefill") {
      return { kind: "json_draft", payload: call.arguments };
    }
    if (call.name === "patient.record.read") {
      return { kind: "read", payload: call.arguments };
    }
    throw new Error("unexpected_tool");
  });
}

test("e2e mock: every provider advertises the closed tools and yields one draft", () => {
  for (const provider of providers) {
    const request = providerRequest(
      provider,
      "synthetic-key",
      "fake-model",
      [{ role: "user", content: "Prepara un borrador, no cobres" }],
      ["payment.reference.prefill"],
    );
    assert.ok(JSON.stringify(request.body).includes("payment_reference_prefill"));
    assert.ok(!JSON.stringify(request.body).includes("synthetic-key"));

    const calls = providerToolCalls(
      provider,
      mockProviderResponse(provider, "payment_reference_prefill", draft),
    );
    const effects = mockDispatch(calls);
    assert.equal(effects.length, 1);
    assert.equal(effects[0].kind, "json_draft");
    assert.deepEqual(effects[0].payload, draft);
  }
});

test("e2e mock: dispatch has no charge path and rejects unknown tools", () => {
  const calls = providerToolCalls(
    "openai",
    mockProviderResponse("openai", "payment_reference_prefill", draft),
  );
  const effect = mockDispatch(calls)[0];
  assert.ok(["json_draft", "read"].includes(effect.kind));
  assert.throws(
    () => mockDispatch([{ name: "payment.capture", arguments: {} }]),
    /unexpected_tool/,
  );
  assert.throws(
    () => mockDispatch([{ name: "pay_report", arguments: {} }]),
    /unexpected_tool/,
  );
});

test("e2e mock: a tampered tool call is rejected before dispatch", () => {
  assert.throws(
    () =>
      providerToolCalls("openai", {
        output: [{
          type: "function_call",
          name: "payment_reference_prefill",
          arguments: JSON.stringify({ ...draft, cvv: "123" }),
        }],
      }),
    /invalid_operational_tool_arguments/,
  );
});

test("e2e mock: only the closed logical tool names are exposed", () => {
  for (const provider of providers) {
    assert.deepEqual(
      operationalProviderTools(provider, ["patient.record.read"]).map((t) => t.name),
      ["patient_record_read"],
    );
  }
  assert.throws(
    () => operationalProviderTools("openai", ["payment.capture"]),
    /unknown_operational_tool/,
  );
});

test("e2e mock: every provider rejects an unknown tool before dispatch", () => {
  for (const provider of providers) {
    assert.throws(
      () =>
        providerToolCalls(
          provider,
          mockProviderResponse(provider, "payment.capture", draft),
        ),
      /unknown_operational_tool/,
    );
    assert.throws(
      () =>
        providerToolCalls(
          provider,
          mockProviderResponse(provider, "pay_report", {}),
        ),
      /unknown_operational_tool/,
    );
  }
});

test("e2e mock: every provider rejects card and extra fields before dispatch", () => {
  for (const provider of providers) {
    assert.throws(
      () =>
        providerToolCalls(
          provider,
          mockProviderResponse(provider, "payment_reference_prefill", {
            ...draft,
            cvv: "123",
          }),
        ),
      /invalid_operational_tool_arguments/,
    );
    assert.throws(
      () =>
        providerToolCalls(
          provider,
          mockProviderResponse(provider, "payment_reference_prefill", {
            ...draft,
            amount: 250,
          }),
        ),
      /invalid_operational_tool_arguments/,
    );
  }
});

test("e2e mock: no provider advertises a charge or reconcile tool", () => {
  for (const provider of providers) {
    assert.throws(
      () => operationalProviderTools(provider, ["payment.capture"]),
      /unknown_operational_tool/,
    );
    assert.throws(
      () => operationalProviderTools(provider, ["pay_reconcile"]),
      /unknown_operational_tool/,
    );
  }
});

