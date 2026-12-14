-- Expand the allowlist only. Do not switch the active provider or alter quotas.
-- Activate only after the matching Edge Function and verified free-tier Google key are ready.
alter table private.starter_ai_config
  drop constraint starter_ai_config_check,
  add constraint starter_ai_config_check check (
    (provider = 'google' and model in ('gemini-2.5-flash', 'gemini-2.5-flash-lite', 'gemini-3.1-flash-lite'))
    or (provider = 'zai' and model in ('glm-4.5-flash', 'glm-4.7-flash'))
  );
