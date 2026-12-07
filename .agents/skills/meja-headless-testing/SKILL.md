---
name: meja-headless-testing
description: Use when running or changing the automated pixman/headless DEsk regression suite for the Meja image. Covers the suite map, the host checks, the image facts, the six scenarios, logs, failure triage, stubs, and how to add a check.
---

# Meja headless testing workflow

Use this skill for the automated pixman/headless DEsk regression suite. It is the fast workflow for package manifest changes, image rebuilds, DEsk or wlroots changes, portal config changes, greetd and oo7 wiring, and desktop regressions. It does not prove ScreenCast, a real seat, a graphical login, or a locked-screen screenshot.

Terms such as DEsk, Xwayland, ScreenCast, and linux-dmabuf are defined in `docs/glossary.md`.

## When to use

- After changing `packages/base.toml`, `packages/meja.toml`, or a Meja package.
- After rebuilding `meja:test`.
- After changing DEsk, wlroots, Xwayland, portal, clipboard, PAM, oo7, greetd, or session config.
- Before handing a change that touches the desktop stack.
- When you need a repeatable regression pass without a GPU or a physical seat.

Use `meja-spare-disk-boot` for a real boot, console login, PAM session order, greetd, or a keyring unlock at login. Use a GL/DRM host for ScreenCast, a locked-screen picture, or real-seat input. See `meja-headless-limits` for the boundary.

## Facts

- The default image name is `meja:test`.
- The suite has three groups: 8 host checks, 34 image facts, and 6 scenarios.
- It expects 250 contract packages, 0 unavailable, and a 444-row parity matrix.
- A full pass prints `Host checks: 8 passed`, `Image facts: 34 passed`, `Scenarios: 6 passed`, and `OVERALL: PASS`.
- A full run contains 50 scenario checks: boot 10, interactive 10, idle 3, session 5, pam 17, portal 5 (plus 1 recorded skip).
- It exits 0 only when every check passed and `--check-run` matched the suite map. A missing image or a missing required tool exits 2.
- It uses tmux for long runs and keeps logs under `build/logs/`.
- It does not modify the runtime image. It builds only the two X11 probes under `tests/headless/bin/`.

## The suite map

The authoritative check list, what each check proves, and the stubs are in:

- `docs/headless-suite-map.md`: the prose map.
- `tests/headless/suite-map.toml`: the machine-readable map.
- `scripts/headless-suite-map.py`: the reader and checker.

Commands that do not need the image:

    python3 scripts/headless-suite-map.py --list
    python3 scripts/headless-suite-map.py --stubs
    python3 scripts/headless-suite-map.py --check

`--check` fails when the map, the doc, and the harness disagree, or when a map check is not implemented. The harness runs it as the `suite-map` host check.

The full run also calls `--check-run` over the run logs. That fails when a check that ran is not in the map, or an active check did not run. A skip is recorded, so a silent skip cannot pass.

Status values: `active` runs every pass, `optional` runs when the environment can settle it, `gl-drm` needs a GL/DRM host or a real boot, and `stub` is not implemented and names its blocker.

## Prerequisites

- `meja:test` exists. Build it with `podman build -t meja:test .` if needed.
- `podman`, `bash`, `python3`, and `tmux`.
- `gcc` with X11 and Xtst development files, or the `meja-build` container.
- Free space for logs and screenshots under `build/`.
- The legacy keyring fixture at `tests/headless/fixtures/legacy-keyring/login.keyring`. It is committed and mounted at `/fixture` only for the pam scenario.

## Run the workflow

1. Confirm the image is current. If you rebuilt the image, use the new tag or rebuild `meja:test`. Check the image ID if a failure looks stale.
2. Run the full suite from the repository root:

   ```sh
   ./scripts/test-headless.sh
   ```

   Use `--image NAME` for another image. Use `--no-build` when the X11 probes are already built. Use `--no-optional` to skip the `pam` and `portal` scenarios. Use `--only NAME` to run one scenario while iterating.
3. Read the summary. A pass looks like:

   ```text
   Host checks: 8 passed, 0 failed, 0 skipped
   Image facts: 34 passed, 0 failed, 0 skipped
   Scenarios:   6 passed, 0 failed, 0 skipped
   suite map run: 93 checks matched the map, 1 skipped
   OVERALL: PASS
   ```

4. If it passes, the pixman/headless baseline is good for the changed scope. Record the result in the task log or buildlog if the change needs a record.
5. If it fails, use the failure playbook below. Do not weaken a check to make it pass. Add a stub with a reason only when the gap is real and named.

## What each group proves

### Host checks

- The manifest and install contract: 250 packages, 0 unavailable.
- The Utah parity matrix: 444 rows, 382 runtime, 141 gaps, 1 P1.
- The image verifier: the recorded contract and the DEsk session, PAM, and portal files.
- The desk version: `DEsk v0.2.2 (BETA)`.
- The suite map: the map, the doc, and the harness agree.
- The image facts: the no-gdm login path, the oo7 PAM wiring, and the portal drop-in. See below.

### Image facts

The group reads files and package queries inside the image. It proves that:

- gdm, gnome-keyring, and gnome-keyring-pam are absent, and the four oo7 packages are present.
- greetd is enabled, `display-manager.service` points at it, and the greeter runs `cage -- gtkgreet --command desk-session` as `greeter`.
- `desk.desktop` runs `desk-session` and names DEsk.
- `/etc/pam.d/greetd` and `/etc/pam.d/login` carry the three pam_oo7 lines, `/etc/pam.d/passwd` carries the password line, and `system-auth` stays clean so sudo never receives the unlock payload.
- `/etc/pam.d/desk` includes a password stack for the screen lock.
- The `/etc/xdg` portal drop-in selects oo7-portal for Secret and wlr for ScreenCast, and it must win over the desk package file.
- The oo7 activation files point at the real binaries, the stale gnome-keyring Secret portal file is gone, and the wlr portal binary exists.
- The recorded contract is 250 packages and the image desk reports `DEsk v0.2.2`.

It does not log in and does not call the portal.

### Scenarios

- `boot`: DEsk exits 0 after the built-in screenshot. The log has the version, pixman, first-frame, first-start, running, capture, and dump lines. The grim screenshot and the cairo dump are valid 1280x800 PNGs with many colors.
- `interactive`: DEsk starts Xwayland, the X11 probe receives an XTest key, the `XWAYLAND-OK` window appears, the desk is up, the regular, primary, and image clipboards round-trip, the X11 clipboard bridge works in both directions (`x11-clipboard-bridge`), and `grim` produces a valid PNG.
- `idle`: `DESK_IDLE_TEST_S=3` locks the desk. The log has `lock: locked` and the idle dark line with `the door locked first`, and DEsk keeps running.
- `session`: `desk-session` starts DEsk, the autostart probe runs, the log has the autostart entry, the session exports `XDG_CURRENT_DESKTOP=DEsk` and `XDG_SESSION_TYPE=wayland`, and the screenshot is valid.
- `pam` (optional): a throwaway user authenticates through the `desk`, `login`, `greetd`, `system-auth`, and `su` PAM stacks with the right password and is rejected with a wrong one. oo7 owns `org.freedesktop.secrets` on a private bus, stores and reads a secret, migrates the legacy `login.keyring`, and rejects a wrong keyring password.
- `portal` (optional): DEsk creates a Wayland socket, the private bus and the portal exit cleanly, the portal exports `org.freedesktop.portal.Secret`, the oo7 backend owns its name, and the GTK fallback starts. ScreenCast and Screenshot are skipped with the observed pixman reason.

## Where the logs are

- `build/logs/headless-<mode>.log`: the scenario CHECK lines and the final RESULT.
- `build/logs/headless-<mode>-desk.log`: the full DEsk log.
- `build/logs/headless-image-facts.log`: the FACT lines and the judged CHECK lines.
- `build/logs/headless-host.log`: the host check results.
- `build/logs/headless-suite-run.log`: a single full record when you tee the harness output.
- `build/headless/shots/`: screenshots. These are test output and are not committed.

The harness runs each scenario in a tmux session named `meja-headless-<pid>-<mode>` and kills it after the run. The container uses `--network=none`.

## Failure playbook

- Manifest count mismatch: the manifest changed and the harness still expects the old count. Update the harness header, the three grep strings, `tests/headless/check-image-facts.py`, the suite map, and the docs together. Then rerun.
- Parity failure: the matrix changed without a manifest change, or the TSV drifted. Run `./scripts/test-utah-parity.sh` and compare with `docs/matrices/utah-parity.tsv`.
- Image verifier failure: the image does not contain the recorded contract or the DEsk session files. Rebuild `meja:test` from the current manifest and Meja packages OCI.
- `image-facts` failure: read the failing `CHECK` line and the fact it cites. A login-path failure means a package, a preset, a PAM line, or a portal file changed. Do not relax the fact unless the image decision changed.
- `suite-map` failure: the map, the doc, or the harness drifted. Run `python3 scripts/headless-suite-map.py --check` and fix the named id.
- Boot fails before `DEsk running`: check the pixman and backend lines in the DEsk log. A missing pixman line means the headless backend or renderer is not active.
- `Xwayland did not become ready` or the input probe fails: check the interactive DEsk log for the X11 and Xwayland lines. The X11 probe opens the display and triggers Xwayland.
- Clipboard fails: check the interactive log for the clipboard owner and the `wl-paste` result. A data-device regression, a missing `wl-clipboard` install, or an image clipboard size limit is likely. If only `x11-clipboard-bridge` fails, check that the `hold` probe kept Xwayland up and that the write probe reached `FOCUS ok` before it took the selection.
- `grim failed` or a missing PNG: check `WAYLAND_DISPLAY`, `XDG_RUNTIME_DIR`, and the screenshot path. The scenario sets both.
- `desk-session did not report a running display`: check whether the autostart config was copied to a writable directory. The wrapper may write GTK settings there.
- `session-desktop` fails: `desk-session` stopped exporting `XDG_CURRENT_DESKTOP=DEsk` or the session type. The portal drop-in is keyed on the desktop name, so a regression here also breaks Secret.
- `pam` fails to create the user: the container may lack `useradd`, `chpasswd`, `setpriv`, or write access to `/home`. The scenario skips with a reason for a missing tool and fails for a missing stack.
- `secret-*` fails: check `/tmp/meja-oo7.log` in the container and the `secret-tool` result. A capability or memory-lock failure means the daemon cannot start as that user.
- `portal-*` fails: read the portal log and the bus log. The Secret interface appears only after xdg-desktop-portal activates the oo7 backend, so a slow activation is polled for a few seconds. A ScreenCast skip is the known pixman limit, not a failure.
- Any failure: read the full DEsk log, not just the CHECK line. The harness prints the DEsk log path. On failure it also prints the last 80 lines.

## Adding a check

- Add a host check in `scripts/test-headless.sh` for manifest, image, or version facts.
- Add an image fact in `tests/headless/image-facts.sh` and its assertion in `tests/headless/check-image-facts.py`. A fact needs a file, a package, or a command result, not a seat.
- Add a scenario check in `tests/headless/scenario.sh`, or a new scenario script with its `RESULT` line.
- Add the id, group, and status to `tests/headless/suite-map.toml`, and the row to `docs/headless-suite-map.md`. Add it to the doc as a code span or a wildcard such as `pam-login-*`.
- Keep checks deterministic and within the pixman limits. Do not fake a ScreenCast or real-seat result. If a check needs a GL/DRM host, make it a `gl-drm` stub with a reason, or print SKIP with the reason.
- Use the existing log lines or a new test-only probe. Do not add runtime packages just for the test unless the test requires it and the image composition is reviewed.
- If you add a scenario, update the docs, the summary counts, and the suite map.
- Run `python3 scripts/headless-suite-map.py --check`, then the full suite. Keep the log under `build/logs/`.

## Known limits

This workflow proves the pixman/headless desktop, the image files, and the PAM and Secret Service code paths that do not need a seat. The limits are:

- No ScreenCast and no Screenshot portal request. Pixman has no `linux-dmabuf`. `xdg-desktop-portal-wlr` 0.9.0 exits before it answers either.
- No locked-screen visual capture and no lock-screen unlock. `grim` is denied on the locked output, the lock film needs the medium graphics level, and unlocking needs a seat.
- No real seat, keyboard, or mouse. The input check is an X11 XTest probe through Xwayland.
- No graphical greetd login, first-user setup, or login-time keyring unlock. The PAM scenario calls PAM directly, so it proves the stacks but not the session order.
- No password change that re-encrypts the keyring, no portal app-id secret read, no Flatpak app, no bootc deployment, and no live rollback.

See `docs/headless-suite-map.md` for the full stub list with reasons. See `meja-headless-limits` for when to escalate to a GL/DRM host or the spare-disk boot skill.
