-- Execute ONLY in an empty disposable PostgreSQL database. The administrator
-- gate below is a synthetic fixture for testing the RPC's dependency and ACL,
-- not a test substitute for the real platform gate or MFA configuration.
create role anon;
create role authenticated;
create schema auth;
create schema private;
create table auth.users (
  id uuid primary key,
  created_at timestamptz not null,
  email_confirmed_at timestamptz,
  last_sign_in_at timestamptz
);
create function private.require_platform_admin() returns void
language plpgsql as $$
begin
  if coalesce(current_setting('test.platform_admin',true),'') <> 'yes' then
    raise exception 'fixture gate denies' using errcode='42501';
  end if;
end
$$;
insert into auth.users values
  ('00000000-0000-0000-0000-000000000001',now()-interval '2 days',now(),now()),
  ('00000000-0000-0000-0000-000000000002',now()-interval '14 days',null,null);
\ir ../migrations/20261221000100_platform_growth_stats.sql
do $$
begin
  if has_function_privilege('anon','public.platform_growth_stats()','EXECUTE') then
    raise exception 'anon must not execute';
  end if;
end
$$;
set role authenticated;
do $$
begin
  begin
    perform public.platform_growth_stats();
    raise exception 'non-admin accepted';
  exception when insufficient_privilege then null;
  end;
end
$$;
set test.platform_admin = 'yes';
do $$
declare r jsonb;
begin
  r := public.platform_growth_stats();
  if r->>'registered' is distinct from '2' or r->>'confirmed' is distinct from '1'
     or r->>'new_7d' is distinct from '1' or r->>'last_login_24h' is distinct from '1'
     or r->'linked_users_7d' is distinct from 'null'::jsonb
     or jsonb_array_length(r->'registrations_by_day') is distinct from 7 then
    raise exception 'Auth totals or optional null unexpected: %', r;
  end if;
end
$$;
reset role;
create table private.beta_session_builds (session_id uuid,user_id uuid);
create table auth.sessions (id uuid,user_id uuid,created_at timestamptz,updated_at timestamptz,refreshed_at timestamptz,not_after timestamptz);
-- Duplicate linked sessions for one user and expired session for the other.
insert into auth.sessions values
  ('00000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000001',now(),now(),now(),null),
  ('00000000-0000-0000-0000-000000000012','00000000-0000-0000-0000-000000000001',now(),now(),now(),null),
  ('00000000-0000-0000-0000-000000000013','00000000-0000-0000-0000-000000000002',now(),now(),now(),now()-interval '1 hour');
insert into private.beta_session_builds select id,user_id from auth.sessions;
set role authenticated;
do $$
declare r jsonb;
begin
  r := public.platform_growth_stats();
  if r->>'linked_users_7d' is distinct from '1' then
    raise exception 'linked users must be distinct and unexpired: %',r;
  end if;
end
$$;
reset role;
truncate private.beta_session_builds;
set role authenticated;
do $$
begin
  if public.platform_growth_stats()->>'linked_users_7d' is distinct from '0' then
    raise exception 'established empty linkage must measure zero';
  end if;
end
$$;
reset role;
alter table auth.sessions drop column refreshed_at;
set role authenticated;
do $$
declare r jsonb;
begin
  r := public.platform_growth_stats();
  if r->>'registered' is distinct from '2' or r->'linked_users_7d' is distinct from 'null'::jsonb then
    raise exception 'missing optional column should not erase Auth counts: %',r;
  end if;
end
$$;
reset role;
reset test.platform_admin;
select 'growth: ACL, gate, missing linkage, distinct valid sessions, measured zero, missing column OK' as result;
