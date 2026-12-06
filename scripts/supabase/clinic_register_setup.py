"""Install the reviewed 19A candidate in the fixed test project after explicit approval."""
import argparse
import hashlib
import json
from pathlib import Path

from clinic_register_preflight import PREFLIGHT
from identity_schema import PROJECT, query

SQL_PATH = Path(__file__).resolve().parents[2] / "supabase/proposed/19A_clinic_rpbi_protocol_registers.sql"
REQUIRED = (
    "permission_catalog", "permission_grants", "operation_receipts",
    "permission_require", "permission_effective", "permission_event", "clinical_time",
)
INSTALLED = ("register_table", "register_list", "register_append")
MARKER = """select obj_description('private.clinic_register_events'::regclass, 'pg_class') as marker"""


def snapshot(read):
    rows = read(PREFLIGHT)
    if not isinstance(rows, list) or len(rows) != 1:
        raise ValueError("Unexpected schema metadata response")
    return rows[0]


def transaction(sql, digest):
    if hashlib.sha256(sql.encode()).hexdigest() != digest:
        raise ValueError("The reviewed SQL digest does not match")
    if not sql.rstrip().endswith("commit;") or "begin;" not in sql:
        raise ValueError("Expected the complete transactional candidate")
    body = sql.replace("begin;", "", 1).rsplit("commit;", 1)[0]
    return """
begin isolation level repeatable read;
create temporary table vetdosis_19a_before as
select
  (select to_jsonb(p) from private.beta_policy p) as beta,
  (select to_jsonb(p) from private.permission_policy p) as permissions,
  (select count(*) from public.vet_patients) as patients,
  (select count(*) from private.member_permission_grants) as grants,
  (select count(*) from private.vet_operation_receipts) as receipts;
""" + body + f"""
comment on table private.clinic_register_events is 'candidate-sha256:{digest}';
do $invariants$
begin
  if exists(select 1 from vetdosis_19a_before b where
    b.beta is distinct from (select to_jsonb(p) from private.beta_policy p)
    or b.permissions is distinct from (select to_jsonb(p) from private.permission_policy p)
    or b.patients<>(select count(*) from public.vet_patients)
    or b.grants<>(select count(*) from private.member_permission_grants)
    or b.receipts<>(select count(*) from private.vet_operation_receipts))
    or exists(select 1 from private.clinic_register_events) then
    raise exception 'clinic_register_install_invariants_changed';
  end if;
end
$invariants$;
commit;
"""


def install(expected_digest, read=query):
    sql = SQL_PATH.read_text()
    digest = hashlib.sha256(sql.encode()).hexdigest()
    if expected_digest != digest:
        raise ValueError("Installation requires the exact reviewed SHA-256")
    before = snapshot(read)
    if any(before.get(key) is not True for key in REQUIRED):
        raise ValueError("Required dependencies are missing")
    if before.get("beta_policy") != {"admissions_enabled": False, "enforcement_enabled": False}:
        raise ValueError("The test beta must remain closed")
    if before.get("permission_enforcement") is not False:
        raise ValueError("Permission enforcement must remain unchanged and dormant")
    present = [before.get(key) is True for key in INSTALLED]
    if all(present):
        marker = read(MARKER)
        if marker != [{"marker": f"candidate-sha256:{digest}"}]:
            raise ValueError("Existing contract differs from the reviewed candidate")
        return {"project_ref": PROJECT, "sql_sha256": digest, "already_installed": True}
    if any(present):
        raise ValueError("Partial contract requires inspection")
    read(transaction(sql, digest))
    after = snapshot(read)
    if not all(after.get(key) is True for key in INSTALLED):
        raise ValueError("Post-install metadata verification failed")
    if after.get("beta_policy") != before.get("beta_policy") or after.get(
        "permission_enforcement"
    ) != before.get("permission_enforcement"):
        raise ValueError("Post-install policy verification failed")
    return {
        "project_ref": PROJECT, "sql_sha256": digest, "installed": True,
        "beta_closed": True, "explicit_grants_created": False,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--expected-sha256", required=True)
    args = parser.parse_args()
    print(json.dumps(install(args.expected_sha256), indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
