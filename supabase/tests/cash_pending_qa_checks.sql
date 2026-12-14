-- Run after the fixture and proposed SQL in a disposable database.
insert into auth.users values ('00000000-0000-0000-0000-000000000001'),
 ('00000000-0000-0000-0000-000000000002');
insert into public.clinics values ('00000000-0000-0000-0000-000000000011'),
 ('00000000-0000-0000-0000-000000000012');
insert into public.inventory_cash_shifts values
 ('00000000-0000-0000-0000-000000000021','00000000-0000-0000-0000-000000000011',
  '00000000-0000-0000-0000-000000000001',null),
 ('00000000-0000-0000-0000-000000000022','00000000-0000-0000-0000-000000000012',
  '00000000-0000-0000-0000-000000000002',null);
insert into public.clinic_services values
 ('00000000-0000-0000-0000-000000000031','00000000-0000-0000-0000-000000000011',150.25,4,true),
 ('00000000-0000-0000-0000-000000000032','00000000-0000-0000-0000-000000000012',100,1,true);
set qa.actor = '00000000-0000-0000-0000-000000000001';
set qa.permit = 'on';
do $$
begin
 assert public.inv_cash_pending_qa('00000000-0000-0000-0000-000000000021')
   = '{"enabled":false}'::jsonb, 'disabled by default';
 assert not has_function_privilege('anon','public.inv_cash_pending_qa(uuid,uuid,integer,text,text)','execute');
 assert not has_table_privilege('authenticated','private.cash_pending_qa_intents','select');
 assert not has_table_privilege('authenticated','private.cash_pending_qa_intents','insert');
end $$;
insert into private.cash_pending_qa_scope values
 ('00000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000031');

set role authenticated;
do $$
declare
 sh uuid := '00000000-0000-0000-0000-000000000021';
 s uuid := '00000000-0000-0000-0000-000000000031';
 op text := repeat('a',48);
 record jsonb;
begin
 assert public.inv_cash_pending_qa(sh)->>'service_id' = s::text;
 begin
   perform public.inv_cash_pending_qa(sh,s,4,'151',op);
   raise exception 'expected total rejection';
 exception when raise_exception then assert sqlerrm = 'sale_total_changed', sqlerrm; end;
 begin
   perform public.inv_cash_pending_qa(sh,s,3,'150.25',op);
   raise exception 'expected version rejection';
 exception when raise_exception then assert sqlerrm = 'service_version_changed', sqlerrm; end;
 begin
   perform public.inv_cash_pending_qa(sh,'00000000-0000-0000-0000-000000000032',1,'100',op);
   raise exception 'expected service rejection';
 exception when raise_exception then assert sqlerrm = 'cash_pending_qa_invalid', sqlerrm; end;
 perform set_config('qa.beta_write','off',true);
 begin
   perform public.inv_cash_pending_qa(sh,s,4,'150.25',op);
   raise exception 'expected beta read-only rejection';
 exception when raise_exception then assert sqlerrm = 'beta_read_export_only', sqlerrm; end;
 perform set_config('qa.beta_write','on',true);
 record := public.inv_cash_pending_qa(sh,s,4,'150.25',op);
 assert record->>'state' = 'pending' and record->>'total' = '150.25';
 assert public.inv_cash_pending_qa(sh,s,4,'150.25',op) = record, 'idempotent retry';
 assert public.inv_cash_pending_qa(sh)->>'id' = record->>'id', 'resume from another screen';
 begin
   perform public.inv_cash_pending_qa(sh,s,4,'150.24',op);
   raise exception 'expected payload mismatch';
 exception when raise_exception then assert sqlerrm = 'operation_content_changed', sqlerrm; end;
 begin
   perform public.inv_cash_pending_qa(sh,s,4,'150.25',repeat('b',48));
   raise exception 'expected no duplicate intention';
 exception when raise_exception then assert sqlerrm = 'cash_pending_qa_already_open', sqlerrm; end;
 perform set_config('qa.permit','off',true);
 begin
   perform public.inv_cash_pending_qa(sh);
   raise exception 'expected missing collection permission';
 exception when raise_exception then assert sqlerrm = 'explicit_permission_required', sqlerrm; end;
 perform set_config('qa.permit','on',true);
 perform set_config('qa.actor','00000000-0000-0000-0000-000000000002',true);
 begin
   perform public.inv_cash_pending_qa(sh);
   raise exception 'expected isolated clinic';
 exception when raise_exception then assert sqlerrm = 'own_shift_required', sqlerrm; end;
end $$;
reset role;
set qa.actor = '00000000-0000-0000-0000-000000000001';

do $$
begin
 assert (select count(*) from private.cash_pending_qa_intents) = 1;
 assert not exists(select 1 from public.inventory_sales);
 assert not exists(select 1 from public.payment_transactions);
 assert not exists(select 1 from public.inventory_stock_movements);
 assert not exists(select 1 from public.inventory_cash_movements);
end $$;
update private.cash_pending_qa_intents set created_at=clock_timestamp()-interval '11 minutes',
 expires_at=clock_timestamp()-interval '1 minute';
do $$
declare sh uuid := '00000000-0000-0000-0000-000000000021';
 s uuid := '00000000-0000-0000-0000-000000000031';
begin
 assert public.inv_cash_pending_qa(sh)->>'id' is null, 'expired not resumed';
 assert public.inv_cash_pending_qa(sh,s,4,'150.25',repeat('a',48))->>'state' = 'expired';
 assert public.inv_cash_pending_qa(sh,s,4,'150.25',repeat('c',48))->>'state' = 'pending';
end $$;
update public.inventory_cash_shifts set closed_at=clock_timestamp()
 where id='00000000-0000-0000-0000-000000000021';
do $$
begin
 perform public.inv_cash_pending_qa('00000000-0000-0000-0000-000000000021');
 raise exception 'expected closed shift';
exception when raise_exception then assert sqlerrm = 'closed_shift', sqlerrm;
end $$;
