#!/usr/bin/env python3
"""Install Meja's package contract.

This is the Meja adaptation of Utah's scripts/install-packages.py: the base
manifest holds the desktop-neutral bootable-base elements, the overlay holds
the DEsk desktop, and the enabled repositories are the ones marked
``# meja-install: true``. A missing package is a build failure.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import tomllib
from pathlib import Path


def install_repos(repo_dir: Path | None = None) -> tuple[str, ...]:
    """Repositories marked '# meja-install: true', ordered by priority."""
    search_dirs: list[Path] = []
    if repo_dir:
        search_dirs.append(repo_dir)
    else:
        search_dirs.append(Path("/etc/yum.repos.d"))
        search_dirs.append(Path(__file__).resolve().parent.parent / "packages")

    for directory in search_dirs:
        if not directory.is_dir():
            continue
        repos: list[tuple[int, str]] = []
        for repo_file in sorted(directory.glob("*.repo")):
            section_name: str | None = None
            marked = False
            pending_marker = False
            priority = 99
            for line in repo_file.read_text().splitlines():
                line = line.strip()
                if line.startswith("[") and line.endswith("]"):
                    if section_name and marked:
                        repos.append((priority, section_name))
                    section_name = line[1:-1]
                    marked = pending_marker
                    pending_marker = False
                    priority = 99
                elif line.startswith("#"):
                    comment = line.lstrip("#").strip()
                    if comment == "meja-install: true":
                        pending_marker = True
                elif "=" in line:
                    if pending_marker:
                        marked = True
                        pending_marker = False
                    key, val = line.split("=", 1)
                    if key.strip() == "priority":
                        try:
                            priority = int(val.strip())
                        except ValueError:
                            pass
            if pending_marker:
                marked = True
            if section_name and marked:
                repos.append((priority, section_name))
        if repos:
            repos.sort()
            return tuple(name for _, name in repos)
    raise ValueError("no repositories marked '# meja-install: true' found")


def section(path: Path, name: str, key: str = "packages") -> list[str]:
    data = tomllib.loads(path.read_text())
    return list(data.get(name, {}).get(key, []))


def fedora_major() -> str:
    out = subprocess.run(["rpm", "-E", "%fedora"], capture_output=True, text=True, check=True)
    return out.stdout.strip()


def dnf_path() -> str:
    dnf = shutil.which("dnf5") or shutil.which("dnf")
    if not dnf:
        raise RuntimeError("Meja base does not provide dnf or dnf5")
    return dnf


RESOLVE_ERRORS = r"No match for argument|nothing provides|conflicting requests|cannot install both|Error:|Failed to"
RESOLVE_SUMMARY = r"(?m)^Transaction Summary:?\s*$|^Nothing to do\.?\s*$"


def dnf_assumeno(dnf: str, repos: tuple[str, ...], packages: list[str],
                 removals: list[str] | tuple[str, ...] = ()) -> subprocess.CompletedProcess:
    return subprocess.run(
        [dnf, "--assumeno", "--disablerepo=*",
         *(f"--enablerepo={r}" for r in repos),
         "-x", "PackageKit*", *transaction(packages, removals)],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
        env={**os.environ, "LC_ALL": "C"}, check=False,
    )


def swaps(overlay: Path) -> dict[str, str]:
    return dict(tomllib.loads(overlay.read_text()).get("swap", {}))


def transaction(packages: list[str], removals: list[str] | tuple[str, ...]) -> list[str]:
    if not removals:
        return ["install", *packages]
    return ["do", "--action=install", *packages, "--action=remove", *removals]


def transaction_resolves(result: subprocess.CompletedProcess) -> bool:
    return (result.returncode in (0, 1)
            and not re.search(RESOLVE_ERRORS, result.stdout, re.IGNORECASE)
            and re.search(RESOLVE_SUMMARY, result.stdout) is not None)


def run(*args: str) -> int:
    print("+", " ".join(args), flush=True)
    return subprocess.run(args, check=False).returncode


def installed(packages: list[str]) -> list[str]:
    if not packages:
        return []
    out = subprocess.run(
        ["rpm", "-qa", "--queryformat=%{NAME}\n", *packages],
        capture_output=True, text=True, check=False,
    )
    return sorted(set(out.stdout.split()))


def contract(base: Path, overlay: Path, major: str | None) -> list[str]:
    packages = section(base, "base")
    packages += section(overlay, "desk")
    packages += section(overlay, "services")
    unavailable = set(section(overlay, "unavailable"))
    swapped = swaps(overlay)
    for old, new in swapped.items():
        packages = [p for p in packages if p != old]
    seen: dict[str, None] = {}
    for pkg in packages:
        if pkg not in unavailable:
            seen.setdefault(pkg, None)
    return list(seen)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--resolve", action="store_true")
    parser.add_argument("--resolve-one", metavar="NAME", default=None)
    parser.add_argument("--repos-dir", type=Path, default=None)
    parser.add_argument("manifest", type=Path, nargs="?")
    parser.add_argument("overlay", type=Path, nargs="?",
                        help="defaults to meja.toml alongside the base manifest")
    args = parser.parse_args()

    if args.resolve_one is not None:
        if args.check or args.resolve:
            parser.error("--resolve-one cannot be combined with --check or --resolve")
    elif args.manifest is None:
        parser.error("manifest is required unless --resolve-one is given")
    overlay = args.overlay or (args.manifest.with_name("meja.toml") if args.manifest else None)
    repos = install_repos(args.repos_dir)

    if args.resolve_one is not None:
        result = dnf_assumeno(dnf_path(), repos, [args.resolve_one])
        print(result.stdout, end="", flush=True)
        verdict = 0 if transaction_resolves(result) else 1
        print(f"MEJA_RESOLVE_ONE {args.resolve_one} {verdict}", flush=True)
        return verdict

    if args.check:
        packages = contract(args.manifest, overlay, major=None)
        if not packages:
            raise ValueError("base package manifest is empty")
        unavailable = set(section(overlay, "unavailable"))
        overlap = sorted(set(unavailable) & set(packages))
        if overlap:
            raise ValueError(f"[unavailable] packages still in install set: {overlap}")
        for old, new in swaps(overlay).items():
            if new not in packages:
                raise ValueError(f"[swap] replacement {new} is not in the install set")
            if old in packages:
                raise ValueError(f"[swap] removes {old}, which is in the install set")
        for required in ("meja-local", "public-hummingbird-x86_64-rpms", "utah-packages"):
            if required not in repos:
                raise ValueError(f"required repository not found: {required}")
        print(f"validated {len(packages)} contract packages")
        print(f"documented as unavailable: {len(section(overlay, 'unavailable'))}")
        print(f"install repositories: {', '.join(repos)}")
        return 0

    dnf = dnf_path()
    major = fedora_major()
    packages = contract(args.manifest, overlay, major)
    build_deps = section(overlay, "build")
    excluded = section(args.manifest, "excluded")
    swapped = swaps(overlay)

    if args.resolve:
        result = dnf_assumeno(dnf, repos, [*packages, *build_deps],
                              removals=installed(list(swapped)))
        print(result.stdout, end="", flush=True)
        if not transaction_resolves(result):
            return 1
        print(f"Resolved {len(set(packages + build_deps))} runtime and build packages on the pinned base")
        return 0

    resolved = Path("/usr/share/meja/contract.txt")
    try:
        resolved.parent.mkdir(parents=True, exist_ok=True)
        resolved.write_text("".join(f"{pkg}\n" for pkg in packages))
    except OSError as error:
        print(f"WARNING: could not record the resolved contract: {error}")

    print(f"Fedora release is {major}", flush=True)
    for pkg in section(overlay, "unavailable"):
        print(f"NOTE: {pkg} is a tracked unavailable package and is not installed")

    removals = installed(list(swapped))
    rc = run(
        dnf, "-y", "--disablerepo=*",
        *(f"--enablerepo={r}" for r in repos),
        "-x", "PackageKit*", *transaction([*packages, *build_deps], removals),
    )
    if rc:
        return rc

    rc = run(dnf, "-y", "mark", "user", *packages, *build_deps)
    if rc:
        return rc

    present = installed(excluded)
    if present:
        print(f"Removing {len(present)} excluded packages: {' '.join(present)}")
        rc = run(dnf, "-y", "remove", "--no-autoremove", *present)
        if rc:
            return rc
    else:
        print("No excluded packages found to remove.")
    return 0


if __name__ == "__main__":
    sys.exit(main())