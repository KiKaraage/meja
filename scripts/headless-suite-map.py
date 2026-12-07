#!/usr/bin/env python3
"""Read and check the headless suite map.

Usage:
    headless-suite-map.py --list
    headless-suite-map.py --stubs
    headless-suite-map.py --check
    headless-suite-map.py --check-run LOG [LOG...]
    headless-suite-map.py --json

The map is tests/headless/suite-map.toml. The prose version is
docs/headless-suite-map.md.

--check        structural check: unique ids, valid statuses, every check id in
               the map is mentioned in the doc, and every check the harness can
               emit is in the map.
--check-run    compare one run's logs against the map. A CHECK line that is
               not in the map is an error (an unrecorded check). An active
               check that did not appear is an error (a silent skip). A
               `gl-drm` check that passed without a reason is allowed, because
               the environment managed it.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAP = ROOT / "tests" / "headless" / "suite-map.toml"
DOC = ROOT / "docs" / "headless-suite-map.md"
SCENARIO = ROOT / "tests" / "headless" / "scenario.sh"
FACTS = ROOT / "tests" / "headless" / "check-image-facts.py"
PAM = ROOT / "tests" / "headless" / "pam-secret.sh"
PORTAL = ROOT / "tests" / "headless" / "portal.sh"
HARNESS = ROOT / "scripts" / "test-headless.sh"

VALID_STATUS = {"active", "optional", "stub", "gl-drm"}
# A CHECK line from a run log looks like: CHECK <id> PASS|FAIL|SKIP <detail>.
CHECK_LINE = re.compile(r"^CHECK\s+(\S+)\s+(PASS|FAIL|SKIP)\b")
HOST_LINE = re.compile(r"^\[(PASS|FAIL|SKIP)\]\s+([a-z0-9-]+):")


def load_map() -> tuple[list[dict], list[dict]]:
    data = tomllib.loads(MAP.read_text(encoding="utf-8"))
    return list(data.get("check", [])), list(data.get("stub", []))


def harness_ids() -> set[str]:
    """Every check id the harness scripts can emit, including dynamic ones."""
    ids: set[str] = set()

    text = SCENARIO.read_text(encoding="utf-8")
    for match in re.finditer(
            r'^\s*(?:pass|fail|skip|expect_log|check_png)\s+"?([a-z0-9-]+)"?',
            text, re.MULTILINE):
        ids.add(match.group(1))

    text = FACTS.read_text(encoding="utf-8")
    ids.update(re.findall(r'check\("([a-z0-9-]+)"', text))
    ids.update(re.findall(r'record\("([a-z0-9-]+)"', text))
    ids.update(re.findall(r'skip\("([a-z0-9-]+)"', text))
    # check-image-facts.py builds some ids in loops, so the literals alone are
    # not enough. Expand the loops. --check-run catches drift in either
    # direction, so this list only has to stay close to the source.
    for svc in ("greetd", "login"):
        for stack in ("auth", "session", "password"):
            ids.add(f"pam-{svc}-{stack}")
    for binary in ("cage", "gtkgreet", "greetd"):
        ids.add(f"binary-{binary}")
    for backend in ("gtk", "oo7-portal", "wlr"):
        ids.add(f"portal-file-{backend}")
    # The pam loop builds pam-<svc>-right/wrong; expand the fixed services.
    text = PAM.read_text(encoding="utf-8")
    services = re.findall(r'for svc in ([a-z0-9 -]+); do', text)
    if services:
        for svc in services[0].split():
            ids.add(f"pam-{svc}-right")
            ids.add(f"pam-{svc}-wrong")
    ids.update(re.findall(r'^(?:pass|fail|skip) "([a-z0-9-]+)"', text, re.MULTILINE))
    ids.update(re.findall(r'^\s*(?:pass|fail|skip) ([a-z0-9-]+)\b', text, re.MULTILINE))

    text = PORTAL.read_text(encoding="utf-8")
    ids.update(re.findall(r'^\s*(?:pass|fail|skip) ([a-z0-9-]+)\b', text, re.MULTILINE))

    # The host checks print through pass_host/fail_host and run_host.
    text = HARNESS.read_text(encoding="utf-8")
    ids.update(re.findall(r'run_host\s+([a-z0-9-]+)\s', text))
    return ids


def doc_ids() -> set[str]:
    text = DOC.read_text(encoding="utf-8")
    return set(re.findall(r"`([a-z0-9][a-z0-9-]*\*?)`", text))


def cmd_list(checks: list[dict]) -> int:
    for check in checks:
        print(f"{check['id']:<34} {check['status']:<9} {check['group']}")
    return 0


def cmd_stubs(stubs: list[dict]) -> int:
    if not stubs:
        print("no stubs")
        return 0
    for stub in stubs:
        print(f"{stub['id']:<28} {stub['needs']:<7} {stub['reason']}")
    return 0


def cmd_json(checks: list[dict], stubs: list[dict]) -> int:
    print(json.dumps({"checks": checks, "stubs": stubs}, indent=2))
    return 0


def cmd_check(checks: list[dict], stubs: list[dict]) -> int:
    errors: list[str] = []
    warnings: list[str] = []

    seen: set[str] = set()
    for check in checks:
        cid = check.get("id", "")
        if not cid:
            errors.append("a check has no id")
            continue
        if cid in seen:
            errors.append(f"duplicate id: {cid}")
        seen.add(cid)
        if check.get("status") not in VALID_STATUS:
            errors.append(f"{cid}: invalid status {check.get('status')!r}")
        if not check.get("group"):
            errors.append(f"{cid}: no group")

    for stub in stubs:
        sid = stub.get("id", "")
        if not sid:
            errors.append("a stub has no id")
            continue
        if sid in seen:
            errors.append(f"{sid}: both a check and a stub")
        seen.add(sid)
        if stub.get("needs") not in {"gl-drm", "real-boot", "infra"}:
            errors.append(f"{sid}: invalid needs {stub.get('needs')!r}")
        if len(stub.get("reason", "")) < 20:
            errors.append(f"{sid}: no usable reason")

    doc = doc_ids()
    # A doc may cover a family with a wildcard, for example `pam-login-*`.
    wildcards = [span[:-1] for span in doc if span.endswith("*")]
    for cid in seen:
        if cid in doc:
            continue
        if any(cid.startswith(prefix) for prefix in wildcards):
            continue
        warnings.append(f"{cid} is not mentioned in {DOC.name}")

    harness = harness_ids()
    check_ids = {c["id"] for c in checks}
    for cid in sorted(harness - check_ids):
        errors.append(f"{cid} is emitted by the harness but missing from the map")
    for cid in sorted(check_ids - harness):
        errors.append(f"{cid} is in the map but the harness never emits it")

    for warning in warnings:
        print(f"WARN  {warning}")
    for error in errors:
        print(f"FAIL  {error}")
    if errors:
        print(f"suite map: {len(errors)} error(s), {len(warnings)} warning(s)")
        return 1
    active = sum(1 for c in checks if c["status"] == "active")
    optional = sum(1 for c in checks if c["status"] == "optional")
    print(f"suite map: {len(checks)} checks ({active} active, {optional} optional), "
          f"{len(stubs)} stubs, {len(warnings)} warning(s)")
    return 0


def cmd_check_run(paths: list[str], checks: list[dict], stubs: list[dict]) -> int:
    known = {c["id"]: c for c in checks}
    gl = {s["id"] for s in stubs if s["needs"] == "gl-drm"}
    observed: dict[str, str] = {}
    errors: list[str] = []

    for path in paths:
        for line in Path(path).read_text(encoding="utf-8", errors="replace").splitlines():
            match = CHECK_LINE.match(line)
            if match:
                cid, status = match.group(1), match.group(2)
            else:
                match = HOST_LINE.match(line)
                if not match:
                    continue
                status, cid = match.group(1), match.group(2)
            observed[cid] = status
            if cid not in known and cid not in gl:
                errors.append(f"{cid} ran but is not in the map")

    for cid, check in known.items():
        status = observed.get(cid)
        if check["status"] == "active" and status is None:
            errors.append(f"{cid} is active but did not run")
        if check["status"] in {"optional", "gl-drm"} and status == "FAIL":
            errors.append(f"{cid} failed, but the map calls it {check['status']}")

    for error in errors:
        print(f"FAIL  {error}")
    if errors:
        print(f"suite map run: {len(errors)} error(s)")
        return 1
    skipped = sorted(cid for cid, s in observed.items() if s == "SKIP")
    print(f"suite map run: {len(observed)} checks matched the map, "
          f"{len(skipped)} skipped")
    for cid in skipped:
        print(f"SKIP  {cid} (recorded)")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--list", action="store_true")
    group.add_argument("--stubs", action="store_true")
    group.add_argument("--check", action="store_true")
    group.add_argument("--check-run", nargs="+", metavar="LOG")
    group.add_argument("--json", action="store_true")
    args = parser.parse_args()

    checks, stubs = load_map()
    if args.list:
        return cmd_list(checks)
    if args.stubs:
        return cmd_stubs(stubs)
    if args.check:
        return cmd_check(checks, stubs)
    if args.check_run:
        return cmd_check_run(args.check_run, checks, stubs)
    if args.json:
        return cmd_json(checks, stubs)
    return 2


if __name__ == "__main__":
    sys.exit(main())
