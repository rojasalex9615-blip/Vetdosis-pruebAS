-- Growth indicators based only on existing Auth and beta session records.
-- No new tracking, clinical information or individual user details.
create or replace function public.platform_growth_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  result jsonb;
  linked_users bigint;
begin
  -- Mandatory, existing MFA/administrator gate. Never bypass if absent.
  perform private.require_platform_admin();
  -- The beta session linkage is optional in staged deployments. Do not
  -- replace missing instrumentation with a zero or fail the Auth counts.
  if to_regclass('private.beta_session_builds') is not null
     and to_regclass('auth.sessions') is not null then
    begin
      execute $linked$
        select count(distinct b.user_id)
        from private.beta_session_builds b
        join auth.sessions s on s.id=b.session_id and s.user_id=b.user_id
        where greatest(s.created_at,s.updated_at,s.refreshed_at) >= now() - interval '7 days'
          and (s.not_after is null or s.not_after > now())
      $linked$ into linked_users;
    exception when undefined_table or undefined_column then
      linked_users := null;
    end;
  end if;
  select jsonb_build_object(
    'registered', count(*),
    'confirmed', count(*) filter (where email_confirmed_at is not null),
    'new_7d', count(*) filter (where created_at >= now() - interval '7 days'),
    'last_login_24h', count(*) filter (where last_sign_in_at >= now() - interval '24 hours'),
    'last_login_7d', count(*) filter (where last_sign_in_at >= now() - interval '7 days'),
    'last_login_30d', count(*) filter (where last_sign_in_at >= now() - interval '30 days'),
    'linked_users_7d', linked_users,
    'registrations_by_day', (
      select jsonb_agg(
        jsonb_build_object('day', daily.day, 'registrations', daily.registrations)
        order by daily.day
      )
      from (
        select d.day::date as day, count(u.id) as registrations
        from generate_series(
          (now() at time zone 'UTC')::date - 6,
          (now() at time zone 'UTC')::date,
          interval '1 day'
        ) as d(day)
        left join auth.users u
          on u.created_at >= (d.day::date::timestamp at time zone 'UTC')
         and u.created_at < ((d.day::date + 1)::timestamp at time zone 'UTC')
        group by d.day
      ) daily
    ),
    'measured_at', now()
  ) into result from auth.users;
  return result;
end;
$function$;

revoke all on function public.platform_growth_stats() from public, anon, authenticated;
grant execute on function public.platform_growth_stats() to authenticated;
comment on function public.platform_growth_stats() is
'Aggregate Auth growth for separate platform admins with MFA; linked sessions are not distinct installations or app launches.';
