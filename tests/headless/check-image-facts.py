#!/usr/bin/env python3
"""Judge the image facts collected by tests/headless/image-facts.sh.

Usage: check-image-facts.py FACTS_FILE [--json]

The script reads `FACT name value` lines and prints one line per check:

    CHECK <name> PASS|FAIL|SKIP  <what it proves or why it is skipped>

A PASS or FAIL is an assertion about the image. A SKIP is a check this image
cannot settle; the reason is always printed. The harness treats a SKIP as not
failed, but the count is reported so a silent skip cannot hide.

Exit code 0 when nothing failed, 1 when a check failed. SKIP does not fail.
"""

from __future__ import annotations

import argparse
import json
import sys

# The suite map's contract for this image. Update these with the manifest.
EXPECTED_CONTRACT = 250
EXPECTED_OO7_PACKAGES = 4

FACTS: dict[str, str] = {}
RESULTS: list[tuple[str, str, str]] = []


def load(path: str) -> None:
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if not line.startswith("FACT "):
                continue
            rest = line[len("FACT "):]
            name, _, value = rest.partition(" ")
            FACTS[name] = value


def record(name: str, status: str, detail: str) -> None:
    RESULTS.append((name, status, detail))


def check(name: str, ok: bool, detail: str) -> None:
    record(name, "PASS" if ok else "FAIL", detail)


def skip(name: str, reason: str) -> None:
    record(name, "SKIP", reason)


def fact(name: str) -> str:
    return FACTS.get(name, "")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("facts")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    load(args.facts)

    # --- The no-gdm image: gdm and the GNOME keyring are gone. ---
    check("image-no-gdm", fact("gdm_installed") == "no",
          "gdm is not installed")
    check("image-no-gnome-keyring",
          fact("gnome_keyring_installed") == "no"
          and fact("gnome_keyring_pam_installed") == "no",
          "gnome-keyring and gnome-keyring-pam are not installed")
    check("image-oo7-packages",
          fact("oo7_packages") == str(EXPECTED_OO7_PACKAGES),
          f"{fact('oo7_packages')} of {EXPECTED_OO7_PACKAGES} oo7 packages installed")

    # --- The login path: greetd is the display manager and starts DEsk. ---
    check("greetd-enabled", fact("greetd_enabled") == "enabled",
          f"greetd is {fact('greetd_enabled') or 'absent'}")
    check("display-manager-greetd",
          fact("display_manager").endswith("/greetd.service"),
          f"display-manager.service -> {fact('display_manager') or 'absent'}")
    check("greeter-command",
          "cage" in fact("greeter_command") and "gtkgreet" in fact("greeter_command")
          and "desk-session" in fact("greeter_command"),
          f"greeter runs: {fact('greeter_command') or 'absent'}")
    check("greeter-user", fact("greeter_user") == "greeter",
          f"greeter user is {fact('greeter_user') or 'absent'}")
    for binary in ("cage", "gtkgreet", "greetd"):
        check(f"binary-{binary}", fact(binary).startswith("/"),
              f"{binary} at {fact(binary) or 'absent'}")
    check("session-file",
          "Exec=desk-session" in fact("session_file")
          and "DesktopNames=DEsk" in fact("session_file"),
          "desk.desktop runs desk-session and names the DEsk desktop")

    # --- The oo7 PAM wiring, static. This is wiring, not a login. ---
    for svc in ("greetd", "login"):
        for stack, value in (("auth", "1"), ("session", "1"), ("password", "1")):
            check(f"pam-{svc}-{stack}", fact(f"pam_{svc}_{stack}") == value,
                  f"/etc/pam.d/{svc} {stack} stack has pam_oo7 once")
    check("pam-passwd-password", fact("pam_passwd_password") == "1",
          "/etc/pam.d/passwd password stack has pam_oo7 once")
    check("pam-system-auth-clean", fact("pam_system_auth_oo7") == "0",
          "system-auth has no pam_oo7, so sudo never receives the unlock payload")
    check("pam-desk-service", "include" in fact("pam_desk_service"),
          "/etc/pam.d/desk includes a password stack for the screen lock")

    # --- Portal backend selection, static. This is the drop-in, not a call. ---
    conf = fact("portal_conf")
    check("portal-secret-backend", "Secret=oo7-portal" in conf,
          "/etc/xdg drop-in selects oo7-portal for the Secret interface")
    check("portal-screencast-backend", "ScreenCast=wlr" in conf,
          "/etc/xdg drop-in selects wlr for ScreenCast")
    check("portal-dropin-wins",
          "Secret=gnome-keyring" in fact("portal_package_conf"),
          "the desk package file still names gnome-keyring, so /etc/xdg must win")
    for backend in ("gtk.portal", "oo7-portal.portal", "wlr.portal"):
        check(f"portal-file-{backend.split('.')[0]}", backend in fact("portal_backends"),
              f"{backend} is installed")
    check("portal-secret-activation",
          "Exec=/usr/libexec/oo7-daemon" in fact("secret_activation"),
          "org.freedesktop.secrets activates oo7-daemon directly")
    check("portal-oo7-activation",
          "Exec=/usr/libexec/oo7-portal" in fact("oo7_portal_activation"),
          "the oo7 portal activates its real binary, not the /bin/false trampoline")
    check("portal-no-stale-secret-file", fact("stale_secret_portal") == "no",
          "the gnome-keyring Secret portal file is gone")
    check("portal-wlr-binary", fact("wlr_binary") == "yes",
          "/usr/libexec/xdg-desktop-portal-wlr is installed")

    # --- The contract and the version. ---
    check("contract-count", fact("contract_file") == str(EXPECTED_CONTRACT),
          f"the recorded contract has {fact('contract_file')} packages")
    check("desk-version", "DEsk v0.2.2" in fact("desk_version"),
          f"desk reports {fact('desk_version')}")

    # --- Optional: a session bus and a Secret Service round trip. ---
    if fact("session_bus_tool").startswith("/") and fact("keyring_client").startswith("/"):
        record("secret-service-ready", "PASS",
               "dbus-run-session and secret-tool are present for the secret scenario")
    else:
        skip("secret-service-ready",
             "no dbus-run-session or secret-tool in the image, so the secret scenario cannot run")

    # --- Optional: a PAM authentication probe. ---
    if fact("pam_probe_python") == "yes":
        record("pam-probe-ready", "PASS",
               "libpam.so.0 loads through ctypes for the PAM scenario")
    else:
        skip("pam-probe-ready",
             "libpam.so.0 does not load through ctypes, so the PAM scenario cannot run")

    passed = sum(1 for _n, s, _d in RESULTS if s == "PASS")
    failed = sum(1 for _n, s, _d in RESULTS if s == "FAIL")
    skipped = sum(1 for _n, s, _d in RESULTS if s == "SKIP")

    if args.json:
        print(json.dumps({
            "checks": [
                {"name": n, "status": s, "detail": d} for n, s, d in RESULTS
            ],
            "passed": passed,
            "failed": failed,
            "skipped": skipped,
        }, indent=2))
    else:
        for name, status, detail in RESULTS:
            print(f"CHECK {name:<34} {status}  {detail}")
        print(f"FACTS {passed} passed, {failed} failed, {skipped} skipped")

    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
