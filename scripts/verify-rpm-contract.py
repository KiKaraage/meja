#!/usr/bin/env python3
"""Assert that Meja contains its package contract.

Meja adaptation of Utah's scripts/verify-rpm-contract.py. It checks the
manifest structure off-image and the installed RPM set on-image. The
desktop-neutral contract is the base manifest plus the DEsk overlay; the
verifier also asserts the DEsk session, PAM, and portal files exist.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
import tomllib
from pathlib import Path

CONTRACT_PATH = Path("/usr/share/meja/contract.txt")
REQUIRED_PACKAGES = ("libseat", "wlroots0.18", "desk")


def section(path: Path, name: str, key: str = "packages") -> list[str]:
    data = tomllib.loads(path.read_text())
    return list(data.get(name, {}).get(key, []))


def installed(names: list[str]) -> set[str]:
    if not names:
        return set()
    out = subprocess.run(
        ["rpm", "-q", "--queryformat=%{NAME}\n", *names],
        capture_output=True, text=True, check=False,
    )
    return set(out.stdout.splitlines())


def contract(base: Path, overlay: Path) -> list[str]:
    packages = section(base, "base") + section(overlay, "desk") + section(overlay, "services")
    unavailable = set(section(overlay, "unavailable"))
    for old, new in tomllib.loads(overlay.read_text()).get("swap", {}).items():
        packages = [p for p in packages if p != old]
    seen: dict[str, None] = {}
    for pkg in packages:
        if pkg not in unavailable:
            seen.setdefault(pkg, None)
    return list(seen)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    parser.add_argument("manifest", type=Path, nargs="?")
    parser.add_argument("overlay", type=Path, nargs="?")
    args = parser.parse_args()

    if not args.manifest:
        parser.error("manifest is required")
    overlay = args.overlay or args.manifest.with_name("meja.toml")
    packages = contract(args.manifest, overlay)
    unavailable = set(section(overlay, "unavailable"))
    overlap = sorted(unavailable & set(packages))
    if overlap:
        print(f"ERROR: [unavailable] still in install set: {overlap}", file=sys.stderr)
        return 1

    if args.check:
        print(f"validated {len(packages)} contract packages")
        print(f"documented as unavailable: {len(unavailable)}")
        return 0

    if not CONTRACT_PATH.exists():
        print(f"ERROR: missing {CONTRACT_PATH}", file=sys.stderr)
        return 1
    recorded = [line.strip() for line in CONTRACT_PATH.read_text().splitlines() if line.strip()]
    missing = sorted(set(recorded) - installed(recorded))
    if missing:
        print(f"ERROR: contract packages not installed: {' '.join(missing)}", file=sys.stderr)
        return 1

    absent = sorted(set(REQUIRED_PACKAGES) - installed(REQUIRED_PACKAGES))
    if absent:
        print(f"ERROR: Meja desktop packages missing: {' '.join(absent)}", file=sys.stderr)
        return 1

    checks = {
        "/usr/bin/desk": "DEsk v0.2.2",
        "/usr/share/wayland-sessions/desk.desktop": "DEsk",
        "/etc/pam.d/desk": "desk",
        "/usr/share/xdg-desktop-portal/desk-portals.conf": "desk",
        "/etc/xdg/xdg-desktop-portal-wlr/DEsk": "DEsk",
    }
    for path, needle in checks.items():
        p = Path(path)
        if not p.exists():
            print(f"ERROR: missing {path}", file=sys.stderr)
            return 1
        if needle and needle.lower() not in p.read_text(errors="ignore").lower():
            print(f"ERROR: {path} does not look like the Meja desktop file", file=sys.stderr)
            return 1

    version = subprocess.run(["/usr/bin/desk", "--version"], capture_output=True, text=True)
    if version.returncode != 0 or "DEsk v0.2.2" not in version.stdout:
        print("ERROR: /usr/bin/desk --version did not report DEsk v0.2.2", file=sys.stderr)
        return 1

    print(f"verified {len(recorded)} contract packages and the DEsk session files")
    return 0


if __name__ == "__main__":
    sys.exit(main())