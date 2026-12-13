-- Requiere 15K y 22_aviculture_farms_health. No cambia permisos de lotes
-- ni el directorio avícola compartido. Los lotes históricos quedan intactos.
begin;
create table public.produccion_granjas (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id) on delete cascade,
  created_by uuid not null references auth.users(id),
  species_group text not null check (species_group in
    ('Bovinos','Ovinos / caprinos','Porcinos','Peces','Abejas','Equinos')),
  name text not null check (length(btrim(name)) between 1 and 80),
  identifier text not null default '' check (length(identifier)<=80),
  location text not null default '' check (length(location)<=200),
  created_at timestamptz not null default now()
);
create unique index produccion_granja_nombre on public.produccion_granjas
  (clinic_id, created_by, species_group, lower(btrim(name)));
alter table public.produccion_granjas enable row level security;
revoke all on public.produccion_granjas from public, anon, authenticated;
grant select on public.produccion_granjas to authenticated;
create policy granjas_propias on public.produccion_granjas for select to authenticated
  using (created_by=auth.uid() and private.has_clinic_role(clinic_id,array['admin','mvz']::text[]));

create function public.produccion_granja_guardar(
  p_clinic uuid, p_group text, p_data jsonb, p_operation text
) returns uuid language plpgsql security definer set search_path='' as $$
declare r uuid; fp jsonb;
begin
  if auth.uid() is null or private.has_clinic_role(p_clinic,array['admin','mvz']::text[]) is not true
    then raise exception 'admin_or_mvz_required'; end if;
  if jsonb_typeof(p_data) is distinct from 'object' or octet_length(p_data::text)>3000
    or p_data - array['name','identifier','location'] <> '{}'::jsonb
    or exists(select 1 from jsonb_each(p_data) where jsonb_typeof(value)<>'string')
    then raise exception 'invalid_data'; end if;
  fp=jsonb_build_object('kind','produccion_granja','grupo',p_group,'data',p_data);
  r=private.vet_receipt(p_clinic,p_operation,fp);
  if r is not null then return r; end if;
  insert into public.produccion_granjas(clinic_id,created_by,species_group,name,identifier,location)
    values(p_clinic,auth.uid(),p_group,btrim(p_data->>'name'),
      btrim(coalesce(p_data->>'identifier','')),btrim(coalesce(p_data->>'location','')))
    returning id into r;
  insert into public.audit_log(clinic_id,actor_id,action,entity_id,details)
    values(p_clinic,auth.uid(),'produccion_granja_saved',r::text,jsonb_build_object('grupo',p_group));
  insert into private.vet_operation_receipts values(auth.uid(),p_clinic,p_operation,fp,r);
  return r;
end$$;

-- El RPC anterior de lotes acepta atributos. Validar también esa vía impide
-- enlazar una granja ajena o de otro grupo con un cliente antiguo.
create function private.validar_granja_lote() returns trigger
language plpgsql security definer set search_path='' as $$
declare farm uuid; grupo text;
begin
  if tg_op='UPDATE' and old.atributos ? 'granja_id' then
    if old.atributos->'granja_id' is distinct from new.atributos->'granja_id'
      or old.clinic_id<>new.clinic_id or old.especie<>new.especie then
      raise exception 'farm_link_locked';
    end if;
    return new;
  end if;
  if not (new.atributos ? 'granja_id') then return new; end if;
  farm=(new.atributos->>'granja_id')::uuid;
  if auth.uid() is null or new.created_by is distinct from auth.uid() or private.has_clinic_role(new.clinic_id,array['admin','mvz']::text[]) is not true
    then raise exception 'admin_or_mvz_required'; end if;
  if new.especie in ('gallina','pavo') then
    if exists(select 1 from public.aviculture_farms f where f.id=farm and
      f.clinic_id=new.clinic_id and f.created_by=auth.uid() and not f.archived)
      then return new; end if;
  else
    grupo=case when new.especie='bovino' then 'Bovinos'
      when new.especie in ('ovino','caprino') then 'Ovinos / caprinos'
      when new.especie='cerdo' then 'Porcinos'
      when new.especie in ('tilapia','langostino') then 'Peces'
      when new.especie='abeja' then 'Abejas' when new.especie='equino' then 'Equinos' end;
    if exists(select 1 from public.produccion_granjas f where f.id=farm and
      f.clinic_id=new.clinic_id and f.created_by=auth.uid() and f.species_group=grupo)
      then return new; end if;
  end if;
  raise exception 'invalid_farm';
end$$;
create trigger validar_granja_lote before insert or update of atributos,especie,clinic_id
  on public.lotes_produccion for each row execute function private.validar_granja_lote();

create function public.produccion_granja_asignar(p_clinic uuid,p_lote uuid,p_granja uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null or private.has_clinic_role(p_clinic,array['admin','mvz']::text[]) is not true
    then raise exception 'admin_or_mvz_required'; end if;
  update public.lotes_produccion set atributos=atributos||jsonb_build_object('granja_id',p_granja),
    version=version+1,updated_at=clock_timestamp()
    where id=p_lote and clinic_id=p_clinic and created_by=auth.uid() and not (atributos ? 'granja_id');
  if not found then raise exception 'batch_unavailable'; end if;
  insert into public.audit_log(clinic_id,actor_id,action,entity_id,details)
    values(p_clinic,auth.uid(),'produccion_granja_lote',p_lote::text,jsonb_build_object('granja_id',p_granja));
end$$;
revoke all on function private.validar_granja_lote() from public,anon,authenticated;
revoke all on function public.produccion_granja_guardar(uuid,text,jsonb,text),
  public.produccion_granja_asignar(uuid,uuid,uuid) from public,anon;
grant execute on function public.produccion_granja_guardar(uuid,text,jsonb,text),
  public.produccion_granja_asignar(uuid,uuid,uuid) to authenticated;
commit;
