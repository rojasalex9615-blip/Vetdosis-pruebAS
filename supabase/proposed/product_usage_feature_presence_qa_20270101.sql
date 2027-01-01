-- PROPOSAL ONLY after #318 and #330. Never apply automatically.
-- Seven QA-only daily feature observations; not clinical outcomes or event totals.
begin;
alter table private.product_usage_daily
  drop constraint product_usage_daily_module_check,
  add constraint product_usage_daily_module_check check (module in (
    'app_open','catalog','calculator','assistant','patients','agenda','hospital',
    'inventory','cash','group_i','emergency','rcp','anesthesia','toxicology',
    'production','exotics','scanner','feature_dictation_text','feature_ocr_text',
    'feature_calculation_result','feature_calculation_blocked',
    'feature_ai_send_done','feature_local_tool_open','feature_local_record_saved'
  ));

create function public.product_usage_record_feature(p_feature text,p_platform text)
returns boolean language plpgsql security definer set search_path=''
as $$
declare
  subject uuid := auth.uid();
  pol record;
begin
  if subject is null or p_feature is null or p_platform is null
    or p_feature not in ('feature_dictation_text','feature_ocr_text',
      'feature_calculation_result','feature_calculation_blocked',
      'feature_ai_send_done','feature_local_tool_open','feature_local_record_saved')
    or p_platform not in ('android','ios','web','other') then return false; end if;
  if exists(select 1 from private.platform_admins a where a.user_id=subject and a.enabled)
    then return false; end if;
  select * into pol from private.product_usage_lock_effective_notice(subject);
  if not found then return false; end if;
  -- Future global opt-in requires a separately reviewed notice and release.
  if not exists(select 1 from private.product_usage_policy p where p.singleton and not p.enabled)
    or pol.notice_version not like 'qa-telemetry-%'
    or not exists(select 1 from private.product_usage_account_class c where c.user_id=subject and c.class='test')
    then return false; end if;
  perform 1 from private.product_usage_consent c where c.user_id=subject and c.granted
    and c.notice_version=pol.notice_version and c.notice_hash=pol.notice_hash for share;
  if not found then return false; end if;
  insert into private.product_usage_daily(user_id,day,module,platform)
    values(subject,(now() at time zone 'UTC')::date,p_feature,p_platform)
    on conflict do nothing;
  return true;
end $$;
-- Default is CLOSED even to authenticated; any temporary QA grant requires
-- separate explicit authorization and closure. No new public table grants.
revoke all on function public.product_usage_record_feature(text,text) from public,anon,authenticated;
commit;
