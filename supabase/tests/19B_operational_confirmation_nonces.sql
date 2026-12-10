-- Runs after permission_clinic_operations.sql and 19B_operational_confirmation_nonces.sql.
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(sql text,expected text) returns void language plpgsql as $$begin begin execute sql;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;raise exception 'Expected rejection: %',expected;end$$;
select id as clinic from public.clinics where name='Synthetic medication permissions' \gset
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000150',false);set role authenticated;

-- Issue once, then reject the same nonce.
select public.operational_confirmation_issue(repeat('a',48),:'clinic',repeat('b',48),'payment.reference.prefill',repeat('c',16),repeat('d',64),clock_timestamp(),clock_timestamp()+interval '2 minutes');
select pg_temp.expect_error(format('select public.operational_confirmation_issue(%L,%L,%L,%L,%L,%L,%L,%L)',repeat('a',48),:'clinic',repeat('b',48),'payment.reference.prefill',repeat('c',16),repeat('d',64),clock_timestamp(),clock_timestamp()+interval '2 minutes'),'confirmation_nonce_conflict');

-- Consume once, then reject the replay.
select public.operational_confirmation_consume(repeat('a',48),:'clinic',repeat('b',48),'payment.reference.prefill',repeat('c',16),repeat('d',64));
select pg_temp.expect_error(format('select public.operational_confirmation_consume(%L,%L,%L,%L,%L,%L)',repeat('a',48),:'clinic',repeat('b',48),'payment.reference.prefill',repeat('c',16),repeat('d',64)),'confirmation_already_used');
select pg_temp.expect_error(format('select public.operational_confirmation_consume(%L,%L,%L,%L,%L,%L)',repeat('e',48),:'clinic',repeat('b',48),'payment.reference.prefill',repeat('c',16),repeat('d',64)),'confirmation_unknown');

-- A different payload hash cannot redeem the nonce.
select public.operational_confirmation_issue(repeat('f',48),:'clinic',repeat('g',48),'payment.reference.prefill',repeat('h',16),repeat('i',64),clock_timestamp(),clock_timestamp()+interval '2 minutes');
select pg_temp.expect_error(format('select public.operational_confirmation_consume(%L,%L,%L,%L,%L,%L)',repeat('f',48),:'clinic',repeat('g',48),'payment.reference.prefill',repeat('h',16),repeat('j',64)),'confirmation_payload_mismatch');

-- Expired rows are rejected. Insert directly so the issue TTL guard is bypassed.
reset role;
insert into private.vet_operational_confirmations(nonce,actor_id,clinic_id,operation_id,tool,fingerprint,payload_hash,issued_at,expires_at)
values(repeat('k',48),'00000000-0000-0000-0000-000000000150',:'clinic',repeat('l',48),'payment.reference.prefill',repeat('m',16),repeat('n',64),clock_timestamp()-interval '5 minutes',clock_timestamp()-interval '4 minutes');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000150',false);set role authenticated;
select pg_temp.expect_error(format('select public.operational_confirmation_consume(%L,%L,%L,%L,%L,%L)',repeat('k',48),:'clinic',repeat('l',48),'payment.reference.prefill',repeat('m',16),repeat('n',64)),'confirmation_expired');

-- A user without financial access cannot issue.
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000183',false);set role authenticated;
select pg_temp.expect_error(format('select public.operational_confirmation_issue(%L,%L,%L,%L,%L,%L,%L,%L)',repeat('o',48),:'clinic',repeat('p',48),'payment.reference.prefill',repeat('q',16),repeat('r',64),clock_timestamp(),clock_timestamp()+interval '2 minutes'),'confirmation_issue_denied');
reset role;
