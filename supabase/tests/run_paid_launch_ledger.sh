#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
container_name="vetdosis-paid-launch-${BASHPID}"
work_dir=$(mktemp -d)
docker run -d --name "$container_name" --network none -e POSTGRES_HOST_AUTH_METHOD=trust postgres:17-alpine >/dev/null
trap 'docker rm -f "$container_name" >/dev/null; rm -rf "$work_dir"' EXIT
ready=false
for attempt in {1..30};do
 if docker exec "$container_name" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1;then ready=true;break;fi
 sleep 1
done
if [ "$ready" != true ];then echo 'PostgreSQL startup failed';exit 1;fi
for sql_file in supabase/tests/bootstrap.sql supabase/tests/existing_fixture.sql supabase/adaptations/existing_clinics_m2.sql supabase/adaptations/existing_doses_m3.sql supabase/adaptations/existing_patients_m4.sql supabase/adaptations/existing_hospital_m5.sql supabase/adaptations/existing_forms_phase1.sql supabase/adaptations/existing_forms_phase2.sql supabase/adaptations/existing_prescribing_m6.sql supabase/adaptations/existing_inventory_m8.sql supabase/adaptations/existing_inventory_workflow_m8.sql supabase/adaptations/existing_operations_m9.sql supabase/adaptations/existing_attendance_m10.sql supabase/adaptations/existing_statistics_m11.sql supabase/adaptations/existing_payment_references.sql supabase/adaptations/existing_subscriptions_m13.sql supabase/adaptations/existing_ai_m12.sql supabase/tests/storage_fixture.sql supabase/adaptations/existing_inventory_photos_m8.sql supabase/adaptations/existing_plan_files_m13.sql supabase/adaptations/existing_ai_plan_export.sql supabase/adaptations/existing_support_m14.sql supabase/adaptations/existing_starter_ai_review.sql supabase/adaptations/existing_team_management.sql supabase/adaptations/existing_appointments_extension.sql supabase/adaptations/existing_membership_history.sql supabase/proposed/09A_beta_foundation.sql supabase/tests/beta_foundation.sql supabase/proposed/09B_beta_gate.sql supabase/proposed/11A_permission_foundation.sql supabase/proposed/13A_permission_patient_registration.sql supabase/proposed/13B_permission_agenda.sql supabase/proposed/13C_permission_clinical.sql supabase/proposed/13D_hospital_flexible_admission.sql supabase/proposed/13E_permission_hospital_reviews.sql supabase/proposed/13F_permission_medication.sql supabase/tests/permission_medication.sql supabase/proposed/13G_permission_hospital_resolution.sql supabase/proposed/13H1_consultation_attestation.sql supabase/tests/consultation_attestation.sql supabase/proposed/13H2_prescription_individual.sql supabase/tests/prescription_individual.sql supabase/proposed/13H3_standing_prescriptions.sql supabase/tests/prescription_standing.sql supabase/proposed/13I1_permission_dispensing.sql supabase/tests/permission_dispensing.sql supabase/proposed/13I2_permission_inventory_cash.sql supabase/tests/permission_inventory_cash.sql supabase/proposed/13J1_permission_reports.sql supabase/tests/permission_reports.sql supabase/proposed/13J2_permission_form_templates.sql supabase/tests/permission_form_templates.sql supabase/proposed/13J3_form_document_drafts.sql supabase/tests/permission_form_document_drafts.sql supabase/proposed/13J4_form_individual_workflow.sql supabase/tests/form_individual_workflow.sql supabase/proposed/13K_clinical_screen_contract.sql supabase/tests/clinical_screen_contract.sql supabase/proposed/13L_independent_clinical_cases.sql supabase/tests/independent_clinical_cases.sql supabase/proposed/13M_death_attestation.sql supabase/tests/death_attestation.sql supabase/proposed/13N_module_navigation_dashboard.sql supabase/tests/module_navigation_dashboard.sql supabase/proposed/13O_permission_backups_exports.sql supabase/adaptations/preventive_booklet_v2.sql supabase/adaptations/appointment_patient_search_v2.sql supabase/tests/permission_backups_exports.sql supabase/proposed/13P_workspace_management_cutover.sql supabase/proposed/20261224_subscription_catalog_v2.sql supabase/tests/subscription_catalog_v2.sql supabase/proposed/20261228_paid_launch_ledger.sql supabase/tests/paid_launch_ledger.sql;do
 docker exec -i "$container_name" psql -U postgres -v ON_ERROR_STOP=1 < "$sql_file" > "$work_dir/test.log" 2>&1 || { echo "FAILED: $sql_file";tail -c 8000 "$work_dir/test.log";exit 1; }
done
# Real two-session final-slot contention in the disposable PostgreSQL container.
docker exec -i "$container_name" psql -U postgres -v ON_ERROR_STOP=1 <<'SQL'
update private.paid_launch_policy set enabled=true;
update public.subscription_plans set published=true where code='individual_complete';
do $seed$declare uid uuid; workspace uuid; req uuid; begin
 for i in 1..101 loop
   uid=gen_random_uuid();
   insert into auth.users(id,email,email_confirmed_at) values(uid,'paid-race-'||i::text||'@example.test',now());
   perform set_config('request.jwt.claim.sub',uid::text,true);
   workspace=public.personal_workspace_create();
   req=public.plan_request(workspace,'individual_complete','monthly',repeat('f',48));
   if i<=99 then perform private.paid_launch_reserve(req,uid);end if;
 end loop;
end$seed$;
SQL
claim_slot() {
 local n="$1"
 docker exec -i "$container_name" psql -U postgres -v ON_ERROR_STOP=1 -v fixture_email="paid-race-$n@example.test" <<'SQL'
begin;
select q.id as request_id,u.id as actor_id from public.subscription_requests q join auth.users u on u.id=q.requested_by where u.email=:'fixture_email' \gset
select (private.paid_launch_reserve(:'request_id',:'actor_id')).id;
select pg_sleep(1);
commit;
SQL
}
claim_slot 100 > "$work_dir/race100.log" 2>&1 & race1=$!
claim_slot 101 > "$work_dir/race101.log" 2>&1 & race2=$!
success=0; denied=0
if wait "$race1"; then success=$((success+1)); elif grep -q 'paid_launch_capacity_pending' "$work_dir/race100.log";then denied=$((denied+1));else cat "$work_dir/race100.log";exit 1;fi
if wait "$race2"; then success=$((success+1)); elif grep -q 'paid_launch_capacity_pending' "$work_dir/race101.log";then denied=$((denied+1));else cat "$work_dir/race101.log";exit 1;fi
test "$success" -eq 1 && test "$denied" -eq 1
docker exec -i "$container_name" psql -U postgres -v ON_ERROR_STOP=1 <<'SQL'
do $race$begin
 if (select count(*) from private.paid_launch_reservations where state<>'released')<>100
 then raise exception 'paid launch capacity exceeded or unallocated';end if;
 if exists(select 1 from public.subscription_payments) or exists(select 1 from public.subscription_grants where source='subscription')
 then raise exception 'candidate must not create payments or grants';end if;
end$race$;
SQL
echo 'Paid launch private ledger and concurrent final-slot QA passed.'
