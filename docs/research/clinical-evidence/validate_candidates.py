#!/usr/bin/env python3
"""Structural validation only; never clinical approval."""
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent

def validate(index, documents):
    errors = []
    ids = set()
    total = 0
    def check(ok, label):
        if not ok:
            errors.append(label)
    def number(x):
        return type(x) in (int, float) and math.isfinite(x)
    check(index.get("clinical_use") is False, "index clinical_use")
    paths = [f["path"] for f in index["files"]]
    check(len(paths) == len(set(paths)), "duplicate index paths")
    check(set(paths) == set(documents), "index coverage")
    for f in index["files"]:
        path = f["path"]
        doc = documents[path]
        check(doc.get("schema_version") == 1 and doc.get("clinical_use") is False, path)
        rows = doc["records"]
        check(len(rows) == f["count"], path + ": count")
        total += len(rows)
        for r in rows:
            key = r.get("id")
            check(isinstance(key, str) and bool(key) and key not in ids, str(key) + ": id")
            ids.add(key)
            check(r.get("enabled") is False and r.get("status") == "candidate" and r.get("source_recheck") == "pending", str(key) + ": quarantine")
            for field in ("species_label", "source", "provenance", "context"):
                check(isinstance(r.get(field), str) and bool(r[field].strip()), str(key) + ": " + field)
            if "observation" in r:
                check(bool(r["observation"].strip()), str(key) + ": observation")
                continue
            kind = r.get("value_type")
            check(bool(r.get("parameter")) and bool(r.get("value_literal")), str(key) + ": value metadata")
            if kind == "range":
                a,b = r.get("min"),r.get("max")
                check(number(a) and number(b) and a <= b, str(key) + ": range")
            elif kind == "reported_estimate_span":
                a,b = r.get("min"),r.get("max")
                check(number(a) and number(b) and a <= b, str(key) + ": estimate span")
            elif kind in ("mean_sd", "median_observed_range", "reported_range", "estimate", "point", "mean", "approximate", "threshold"):
                if kind != "reported_range":
                    check(number(r.get("value")), str(key) + ": numeric value")
                if kind == "mean_sd":
                    check(number(r.get("sd")) and r["sd"] >= 0 and r.get("min") is None and r.get("max") is None, str(key) + ": dispersion")
                if kind == "median_observed_range":
                    a,b,v = r.get("observed_min"),r.get("observed_max"),r.get("value")
                    check(all(number(x) for x in (a,b,v)) and a <= v <= b, str(key) + ": observed range")
                if kind == "reported_range":
                    a,b = r.get("reported_min"),r.get("reported_max")
                    check(number(a) and number(b) and a <= b, str(key) + ": reported range")
                if kind == "threshold":
                    check(r.get("comparator") in ("<", ">", "<=", ">="), str(key) + ": comparator")
            else:
                check(kind == "qualitative", str(key) + ": unknown value type")
    check(total == index["total_records"], "total count")
    return errors

if __name__ == "__main__":
    index = json.loads((ROOT / "index.v1.json").read_text(encoding="utf-8"))
    docs = {p.name: json.loads(p.read_text(encoding="utf-8")) for p in ROOT.glob("*.candidates.v1.json")}
    errors = validate(index, docs)
    if errors:
        raise SystemExit("\n".join(errors))
    print(f"Structural checks passed: {index['total_records']} candidates; no clinical approval.")
