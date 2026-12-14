-- Load only into a disposable database, BEFORE the proposed SQL.
create role anon;
create role authenticated;
create schema auth;
create schema private;
create function auth.uid() returns uuid language sql stable
as $$ select nullif(current_setting('qa.actor',true),'')::uuid $$;
create table auth.users(id uuid primary key);
create table public.clinics(id uuid primary key);
create table public.inventory_cash_shifts(id uuid primary key, clinic_id uuid not null,
  cashier_id uuid not null, closed_at timestamptz);
create table public.clinic_services(id uuid primary key, clinic_id uuid not null,
  price numeric(18,2), version integer, active boolean);
-- Sentinels: no sales, other payments, movements, or credit may be posted.
create table public.inventory_sales(id uuid default gen_random_uuid());
create table public.payment_transactions(id uuid default gen_random_uuid());
create table public.inventory_stock_movements(id uuid default gen_random_uuid());
create table public.inventory_cash_movements(id uuid default gen_random_uuid());
create function private.inv_access(uuid) returns boolean language sql stable
as $$ select current_setting('qa.permit',true) = 'on' $$;
create function private.inventory_current(uuid,text) returns boolean language sql stable
as $$ select current_setting('qa.permit',true) = 'on' $$;
create function public.beta_access_check(p_write boolean,p_clinic uuid)
returns jsonb language plpgsql stable as $$
begin
 if p_write and current_setting('qa.beta_write',true) = 'off' then
   raise exception 'beta_read_export_only';
 end if;
 return '{}'::jsonb;
end$$;
