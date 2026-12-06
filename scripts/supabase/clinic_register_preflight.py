"""Inspect only schema and policy metadata in the fixed Supabase test project."""
import json

from identity_schema import PROJECT, query

PREFLIGHT = """
select
  to_regclass('private.permission_catalog') is not null as permission_catalog,
  to_regclass('private.member_permission_grants') is not null as permission_grants,
  to_regclass('private.vet_operation_receipts') is not null as operation_receipts,
  to_regprocedure('private.permission_require(uuid,text,uuid)') is not null as permission_require,
  to_regprocedure('private.permission_effective(uuid,uuid,text,uuid)') is not null as permission_effective,
  to_regprocedure('private.permission_event(uuid,text,uuid,jsonb)') is not null as permission_event,
  to_regprocedure('private.clinical_time(text)') is not null as clinical_time,
  to_regclass('private.clinic_register_events') is not null as register_table,
  to_regprocedure('public.clinic_register_list(uuid,text,integer)') is not null as register_list,
  to_regprocedure('public.clinic_register_append(uuid,text,jsonb,uuid,text)') is not null as register_append,
  (select jsonb_build_object('admissions_enabled',admissions_enabled,
    'enforcement_enabled',enforcement_enabled) from private.beta_policy) as beta_policy,
  (select enforcement_enabled from private.permission_policy) as permission_enforcement
"""


def main():
    rows = query(PREFLIGHT)
    if not isinstance(rows, list) or len(rows) != 1:
        raise SystemExit("Unexpected schema metadata response")
    result = {"project_ref": PROJECT, "read_only": True, **rows[0]}
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
