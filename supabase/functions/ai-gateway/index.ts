import { betaAccess } from "../_shared/beta_access.ts";
import {
  credentialMaster,
  openCredential,
  sealCredential,
} from "../_shared/ai_crypto.mjs";
import { createClient } from "@supabase/supabase-js";
import {
  buildMessages,
  listModels,
  providerNames,
  providerRequest,
  providerText,
  providerToolCalls,
} from "../_shared/ai_providers.mjs";
import {
  commitOperationalDraft,
  createOperationalConfirmationStore,
  createOperationalReceiptStore,
  dispatchOperationalTool,
} from "../_shared/ai_operational_dispatch.mjs";
const operationalReceipts = createOperationalReceiptStore();
const operationalConfirmations = createOperationalConfirmationStore();
const operationalTools = ["payment.reference.prefill"];
// Server-only key for the HMAC of the operational confirmation. Without it the
// gateway fails closed: it cannot issue or verify a non-forgeable confirmation.
const operationalConfirmationSecret =
  Deno.env.get("OPERATIONAL_CONFIRMATION_SECRET") ?? "";
const operationalConfirmationReady = operationalConfirmationSecret.length >= 32;
// `database` persists nonces in private.vet_operational_confirmations (19B);
// `memory` keeps the sandbox store. Production should set `database`.
const operationalConfirmationMode =
  (Deno.env.get("OPERATIONAL_CONFIRMATION_STORE") ?? "memory").toLowerCase();
const databaseConfirmationStore = (user: any) => ({
  async issue(confirmation: any) {
    const { error } = await user.rpc("operational_confirmation_issue", {
      p_nonce: confirmation.nonce,
      p_clinic: confirmation.clinicId,
      p_operation: confirmation.operationId,
      p_tool: confirmation.tool,
      p_fingerprint: confirmation.fingerprint,
      p_payload_hash: confirmation.payloadHash,
      p_issued_at: new Date(confirmation.issuedAt).toISOString(),
      p_expires_at: new Date(confirmation.expiresAt).toISOString(),
    });
    if (error) throw new Error(error.message || "confirmation_store_error");
    return confirmation;
  },
  async consume(confirmation: any) {
    const { error } = await user.rpc("operational_confirmation_consume", {
      p_nonce: confirmation.nonce,
      p_clinic: confirmation.clinicId,
      p_operation: confirmation.operationId,
      p_tool: confirmation.tool,
      p_fingerprint: confirmation.fingerprint,
      p_payload_hash: confirmation.payloadHash,
    });
    if (error) throw new Error(error.message || "confirmation_store_error");
    return true;
  },
});
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type, x-client-info, x-vetdosis-build",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const label = (provider: string, scope: string, owner: string) =>
  `vetdosis:1:${provider}:${scope}:${owner}`;
Deno.serve(async (req) => {
  const reply = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), {
      status,
      headers: {
        ...cors,
        "Content-Type": "application/json",
        "Cache-Control": "no-store",
      },
    });
  if (req.method === "OPTIONS") return reply({});
  if (req.method !== "POST") return reply({ error: "method_not_allowed" }, 405);
  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return reply({ error: "authentication_required" }, 401);
  }
  const user = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    {
      global: { headers: { Authorization: authorization, "x-vetdosis-build": req.headers.get("x-vetdosis-build") ?? "" } },
      auth: { persistSession: false },
    },
  );
  const { data: identity, error: authError } = await user.auth.getUser();
  if (authError || !identity.user) {
    return reply({ error: "authentication_required" }, 401);
  }
  if (!await betaAccess(user, true)) return reply({ error: "beta_write_denied" }, 403);
  const actor = identity.user.id;
  const server = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
  const operationalConfirmationStore = operationalConfirmationMode === "database"
    ? databaseConfirmationStore(user)
    : operationalConfirmations;
  let claimed: string | null = null;
  try {
    const body = await req.text();
    if (body.length > 24000) return reply({ error: "request_too_large" }, 413);
    const input = JSON.parse(body);
    const aes = await credentialMaster(
      Deno.env.get("AI_KEY_ENCRYPTION_SECRET"),
    );
    if (input.action === "save_key") {
      if (!await betaAccess(user, true, input.scope === "clinic" ? input.clinic : null)) return reply({error:"beta_write_denied"},403);
      if (
        !providerNames.includes(input.provider) ||
        !["personal", "clinic"].includes(input.scope) ||
        typeof input.key !== "string" || input.key.length < 10 ||
        input.key.length > 2000
      ) return reply({ error: "invalid_key_request" }, 400);
      const sealed = await sealCredential(
        input.key,
        aes,
        label(
          input.provider,
          input.scope,
          input.scope === "personal" ? actor : input.clinic,
        ),
      );
      const { data, error } = await server.rpc("ai_key_store_server", {
        p_user: actor,
        p_scope: input.scope,
        p_clinic: input.scope === "clinic" ? input.clinic : null,
        p_provider: input.provider,
        p_cipher: sealed.ciphertext,
        p_nonce: sealed.nonce,
      });
      if (error) return reply({ error: "key_save_denied" }, 403);
      return reply({ id: data });
    }
    if (input.action === "rotate_key") {
      if (typeof input.connection !== "string" ||
          typeof input.key !== "string" || input.key.length < 10 ||
          input.key.length > 2000) return reply({ error: "invalid_key_request" }, 400);
      const { data: previous, error: lookupError } = await server.rpc("ai_key_get_server", {
        p_user: actor, p_connection: input.connection,
      });
      if (lookupError || !previous) return reply({ error: "key_access_denied" }, 403);
      if (!await betaAccess(user, true, previous.scope === "clinic" ? previous.clinic_id : null)) {
        return reply({ error: "beta_write_denied" }, 403);
      }
      const sealed = await sealCredential(
        input.key, aes,
        label(previous.provider, previous.scope, previous.owner_id ?? previous.clinic_id),
      );
      const { data: version, error: rotateError } = await server.rpc("ai_key_rotate_server", {
        p_user: actor, p_connection: input.connection,
        p_cipher: sealed.ciphertext, p_nonce: sealed.nonce,
      });
      if (rotateError) return reply({ error: "key_rotation_denied" }, 403);
      return reply({ version });
    }
    if (input.action === "models") {
      const { data: key, error } = await server.rpc("ai_key_get_server", {
        p_user: actor,
        p_connection: input.connection,
      });
      if (error || !key) return reply({ error: "key_access_denied" }, 403);
      if (key.scope === "clinic" && !await betaAccess(user, true, key.clinic_id)) {
        return reply({ error: "beta_write_denied" }, 403);
      }
      const plaintext = await openCredential(
        key,
        aes,
        label(key.provider, key.scope, key.owner_id ?? key.clinic_id),
      );
      const models = await listModels(key.provider, plaintext);
      // Provider calls are external; authorization may change while awaiting them.
      if (!await betaAccess(user, true, key.scope === "clinic" ? key.clinic_id : null)) {
        return reply({ error: "beta_write_denied" }, 403);
      }
      const { error: currentKeyError, data: currentKey } = await server.rpc("ai_key_get_server", {
        p_user: actor,
        p_connection: input.connection,
      });
      if (currentKeyError || !currentKey ||
        currentKey.id !== key.id || currentKey.provider !== key.provider ||
        currentKey.scope !== key.scope || currentKey.clinic_id !== key.clinic_id ||
        currentKey.owner_id !== key.owner_id ||
        currentKey.key_version !== key.key_version) {
        return reply({ error: "key_access_changed" }, 403);
      }
      return reply({ models });
    }
    if (input.action === "operational_commit") {
      if (
        typeof input.clinic !== "string" || !input.clinic ||
        typeof input.operation !== "string" ||
        !/^[a-f0-9]{48}$/.test(input.operation)
      ) return reply({ error: "invalid_commit_request" }, 400);
      if (!operationalConfirmationReady) {
        return reply({ error: "operational_confirmation_unavailable" }, 503);
      }
      if (!await betaAccess(user, true, input.clinic)) {
        return reply({ error: "beta_write_denied" }, 403);
      }
      try {
        const result: any = await commitOperationalDraft({
          confirmation: input.confirmation,
          tool: "payment.reference.prefill",
          payload: input.payload,
          actorId: actor,
          clinicId: input.clinic,
          operationId: input.operation,
          explicitlyConfirmed: input.confirmed === true,
          authorize: () => betaAccess(user, true, input.clinic),
          receipts: operationalReceipts,
          confirmations: operationalConfirmationStore,
          confirmationSecret: operationalConfirmationSecret,
          commit: async ({ payload, clinicId, operationId }: any) => {
            const { data, error } = await user.rpc("pay_report", {
              p_clinic: clinicId,
              p_data: payload,
              p_operation: operationId,
            });
            if (error) throw new Error(error.message);
            return data;
          },
        });
        return reply(result);
      } catch (error) {
        const code = error instanceof Error ? error.message : "operational_commit_denied";
        const status = code === "operation_id_conflict" ||
            code === "confirmation_already_used" ||
            code === "confirmation_nonce_conflict" ||
            code === "operation_in_progress"
          ? 409
          : code === "confirmation_expired"
          ? 410
          : 403;
        return reply({ error: code }, status);
      }
    }
    if (input.action !== "send") return reply({ error: "invalid_action" }, 400);
    if (input.operational === true && !operationalConfirmationReady) {
      return reply({ error: "operational_confirmation_unavailable" }, 503);
    }
    const { data: r, error: prepareError } = await user.rpc("ai_prepare", {
      p_chat: input.chat,
      p_connection: input.connection,
      p_model: input.model,
      p_message: input.message,
      p_operation: input.operation,
      p_personal: input.personal === true,
      p_team: input.team === true,
    });
    if (prepareError) {
      return reply({
        error: prepareError.message.includes("ai_daily_limit")
          ? "ai_daily_limit"
          : "chat_prepare_denied",
      }, 403);
    }
    if (!await betaAccess(user, true, r.clinic_id)) {
      return reply({ error: "beta_write_denied" }, 403);
    }
    if (r.state === "done") return reply({ request: r.id, state: "done" });
    if (r.state !== "queued") {
      return reply({ error: "request_already_started" }, 409);
    }
    const { data: snapshot, error: claimError } = await server.rpc(
      "ai_claim_server",
      { p_id: r.id, p_user: actor },
    );
    if (claimError) {
      if (claimError.message !== "request_already_claimed") {
        await server.rpc("ai_finish_server", {
          p_id: r.id,
          p_user: actor,
          p_body: "",
          p_success: false,
        });
      }
      return reply({ error: "request_already_started_or_denied" }, 409);
    }
    claimed = r.id;
    const k = snapshot.key;
    const plaintext = await openCredential(
      k,
      aes,
      label(k.provider, k.scope, k.owner_id ?? k.clinic_id),
    );
    const operational = input.operational === true;
    const request = providerRequest(
      k.provider,
      plaintext,
      input.model,
      buildMessages(snapshot),
      operational ? operationalTools : [],
    );
    const headers = new Headers();
    for (const [name, value] of Object.entries(request.headers)) {
      if (typeof value !== "string") {
        throw new Error("invalid_provider_headers");
      }
      headers.set(name, value);
    }
    const response = await fetch(request.url, {
      method: "POST",
      headers,
      body: JSON.stringify(request.body),
      signal: AbortSignal.timeout(45000),
      redirect: "error",
    });
    if (!response.ok) throw new Error("provider_request_failed");
    const data = await response.json();
    let output: string;
    let operationalResult: any = null;
    if (operational) {
      const calls = providerToolCalls(k.provider, data);
      if (calls.length) {
        const effect: any = await dispatchOperationalTool({
          call: calls[0],
          actorId: actor,
          clinicId: r.clinic_id,
          operationId: input.operation,
          authorize: () => betaAccess(user, true, r.clinic_id),
          confirmations: operationalConfirmationStore,
          confirmationSecret: operationalConfirmationSecret,
        });
        if (effect.kind !== "draft") {
          throw new Error("unexpected_operational_effect");
        }
        operationalResult = {
          draft: effect.draft,
          confirmation: effect.confirmation,
        };
        output = JSON.stringify(effect.draft);
      } else {
        output = providerText(k.provider, data);
      }
    } else {
      output = providerText(k.provider, data);
    }
    const { data: currentCredential, error: credentialError } = await server.rpc(
      "ai_key_get_server",
      { p_user: actor, p_connection: r.connection_id ?? input.connection },
    );
    if (credentialError || !currentCredential ||
        currentCredential.key_version !== k.key_version ||
        currentCredential.provider !== k.provider ||
        currentCredential.scope !== k.scope ||
        currentCredential.owner_id !== k.owner_id ||
        currentCredential.clinic_id !== k.clinic_id) {
      await server.rpc("ai_finish_server", {
        p_id: r.id, p_user: actor, p_body: "", p_success: false,
      });
      claimed = null;
      return reply({ error: "key_access_changed" }, 403);
    }
    if (!await betaAccess(user, true, r.clinic_id)) {
      await server.rpc("ai_finish_server", {
        p_id: r.id,
        p_user: actor,
        p_body: "",
        p_success: false,
      });
      claimed = null;
      return reply({ error: "beta_write_denied" }, 403);
    }
    const { error: finishError } = await server.rpc("ai_finish_server", {
      p_id: r.id,
      p_user: actor,
      p_body: output,
      p_success: true,
    });
    if (finishError) throw new Error("finish_failed");
    claimed = null;
    const { data: state, error: stateError } = await user.rpc("ai_prepare", {
      p_chat: input.chat,
      p_connection: input.connection,
      p_model: input.model,
      p_message: input.message,
      p_operation: input.operation,
      p_personal: input.personal === true,
      p_team: input.team === true,
    });
    if (stateError || state?.state !== "done") {
      return reply({ error: "context_or_access_changed" }, 409);
    }
    const { error: readError } = await user.rpc("ai_messages_read", {
      p_chat: input.chat,
    });
    if (readError) return reply({ error: "chat_access_lost" }, 403);
    return reply({
      request: r.id,
      state: "done",
      ...(operationalResult ? { operational: operationalResult } : {}),
    });
  } catch {
    if (claimed) {
      await server.rpc("ai_finish_server", {
        p_id: claimed,
        p_user: actor,
        p_body: "",
        p_success: false,
      });
    }
    // Never log or echo provider bodies, keys, prompts, or decrypted credentials.
    return reply({ error: "ai_unavailable_or_request_failed" }, 503);
  }
});
