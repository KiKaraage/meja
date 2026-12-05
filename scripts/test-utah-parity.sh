#!/usr/bin/env bash
# Check the Utah non-GNOME parity matrix.
#
# This is a fast documentation and manifest-drift check. It does not build an
# image and does not run the DEsk headless suite.
set -euo pipefail

cd "$(dirname "$0")/.."

python3 scripts/utah-parity.py --check

python3 - <<'PY'
import csv
import sys

with open("docs/matrices/utah-parity.tsv", encoding="utf-8") as fh:
    rows = list(csv.DictReader(fh, delimiter="\t"))

runtime = [
    row
    for row in rows
    if row["in_gnome"] != "yes"
    and row["in_build"] != "yes"
    and row["status"] != "unavailable"
]

expected = {
    "contract_rows": 444,
    "runtime_rows": 381,
    "runtime_present": 56,
    "runtime_gaps": 325,
    "p1_gaps": 174,
    "p2_gaps": 133,
    "p3_gaps": 18,
    "runtime_unprioritized": 0,
    "gnome_rows": 47,
    "build_rows": 10,
    "unavailable_rows": 5,
    "unassigned": 0,
}

actual = {
    "contract_rows": len(rows),
    "runtime_rows": len(runtime),
    "runtime_present": sum(1 for row in runtime if row["status"] == "present"),
    "runtime_gaps": sum(1 for row in runtime if row["status"] == "gap"),
    "p1_gaps": sum(1 for row in runtime if row["priority"] == "P1" and row["status"] == "gap"),
    "p2_gaps": sum(1 for row in runtime if row["priority"] == "P2" and row["status"] == "gap"),
    "p3_gaps": sum(1 for row in runtime if row["priority"] == "P3" and row["status"] == "gap"),
    "runtime_unprioritized": sum(1 for row in runtime if row["priority"] == "-"),
    "gnome_rows": sum(1 for row in rows if row["component"] == "GNOME"),
    "build_rows": sum(1 for row in rows if row["component"] == "Build tooling"),
    "unavailable_rows": sum(1 for row in rows if row["status"] == "unavailable"),
    "unassigned": sum(1 for row in rows if row["component"] == "Unassigned"),
}

failed = False
for key, want in expected.items():
    got = actual[key]
    if got != want:
        failed = True
        print(f"FAIL {key}: got {got}, want {want}", file=sys.stderr)
if failed:
    raise SystemExit(1)

print(
    "PASS: Utah parity matrix "
    f"({actual['contract_rows']} rows, {actual['runtime_rows']} runtime, "
    f"{actual['runtime_gaps']} gaps)"
)
PY