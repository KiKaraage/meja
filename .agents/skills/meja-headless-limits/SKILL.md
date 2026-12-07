---
name: meja-headless-limits
description: Use when deciding what a pixman/headless Meja test proves, what it does not prove, and whether to escalate to a GL/DRM host or a real spare-disk boot. Covers ScreenCast, locked-screen capture, real-seat input, PAM and oo7 at login, the greetd login path, and the full stub list.
---

# Meja headless limits and escalation

Use this skill when a headless test passes or fails and you need to decide what the result proves, what it does not prove, and whether the next step is a GL/DRM host or a real boot. It is the companion to `meja-headless-testing`.

## Rule

A pixman/headless pass proves the containerized DEsk desktop, the image files, and the PAM and Secret Service code paths that do not need a seat. It does not prove ScreenCast, a real seat, a physical keyboard or mouse, Super+L, unlock by physical input, a locked-screen screenshot, a graphical greetd login, a login-time keyring unlock, a password-change re-encryption, a bootc deployment, or a live rollback. Do not claim those from a headless pass.

The authoritative list is `docs/headless-suite-map.md`. Its stubs are the parts the suite does not claim.

## What the headless suite proves

- The image contract: 250 packages, 0 unavailable, the image verifier, and the desk version.
- The Utah parity matrix: 444 rows, 382 runtime, 141 gaps, 1 P1.
- The no-gdm image: gdm, gnome-keyring, and gnome-keyring-pam are absent, and the four oo7 packages are present.
- The greetd login path as configured: greetd is enabled, `display-manager.service` points at it, the greeter runs `cage -- gtkgreet --command desk-session`, the greeter account exists, and `desk.desktop` runs `desk-session`.
- The oo7 PAM wiring: the three pam_oo7 lines on `/etc/pam.d/greetd` and `/etc/pam.d/login`, the password line on `/etc/pam.d/passwd`, and a clean `system-auth` so sudo cannot receive the unlock payload.
- PAM authentication and rejection: a throwaway user authenticates through the `desk`, `login`, `greetd`, `system-auth`, and `su` stacks with the right password, and each stack rejects a wrong one.
- The Secret Service: oo7 owns `org.freedesktop.secrets`, stores, searches, and reads a secret, migrates a legacy gnome-keyring `login.keyring`, and rejects a wrong keyring password with `Incorrect secret`.
- Portal backend selection: the `/etc/xdg` drop-in selects oo7-portal for Secret, and the running portal exports `org.freedesktop.portal.Secret` with the oo7 backend owning its name.
- DEsk boots under pixman, reaches the running and up states, starts Xwayland, accepts X11 XTest input, keeps regular, primary, and image clipboards, bridges the X11 `CLIPBOARD` selection in both directions, locks on idle, and starts through `desk-session` with autostart and `XDG_CURRENT_DESKTOP=DEsk`.
- Screenshots are valid, non-blank PNGs through both `grim` and DEsk's own cairo dump.

## What it does not prove

- ScreenCast and a Screenshot portal request. Pixman has no `linux-dmabuf`. `xdg-desktop-portal-wlr` 0.9.0 exits in `wlr_screencast_init` with `failed to initialize screencast` before it answers either interface. A positive test needs a GL/DRM host.
- A locked-screen visual capture. `grim` is denied the locked output, and `DESK_LOCK_FILM_DUMP` needs the medium graphics level, which pixman does not reach. The idle checks use DEsk log lines.
- Unlocking the lock screen with a password. That needs a seat and a keyboard, and `DESK_LOCK_PAM_DIR` applies only to a non-session desk. The pam scenario proves the `desk` PAM stack, not the lock UI.
- Real-seat input. The X11 XTest probe is not the compositor seat. It does not test the seat keyboard path, Super+L, unlock by physical input, or a real keyboard layout.
- A graphical greetd login, a greetd-started DEsk session, and first-user setup. The image facts prove the wiring. A TCG spare-disk boot rendered the greeter, but the graphical login and the first-user setup are still owed.
- The PAM session order and a login-time keyring unlock. The pam scenario calls PAM directly, so it does not exercise the session hook, the oo7 helper ordering, or the daemon start order. A real boot is needed. `docs/buildlog.md` section 32 records the real-boot result and the helper ordering fix.
- A password change that re-encrypts the keyring. `passwd` and the pam_oo7 password stack need a real login and a real keyring. `docs/buildlog.md` section 32 records the real-boot result.
- A portal Secret read with a sandboxed application id, a real Flatpak app, its permissions, or its secret store.
- A bootc-deployed disk, a live rollback, IBus input, or a pixel diff between frames.

## Escalation table

| Symptom or goal | Next step |
| --- | --- |
| ScreenCast or a Screenshot portal request | Use a GL/DRM host with a session. Start a session bus, PipeWire, and `xdg-desktop-portal`, then call the portal. Do not use pixman. |
| Locked-screen screenshot | Use a GL/DRM host or a real seat. The headless pixman output is denied by design. |
| Unlock the lock screen, real keyboard, Super+L, or IBus | Use a GL/DRM host with a real seat and keyboard. |
| Graphical greetd login, first-user setup, PAM session order, keyring unlock at login, or a password change | Use `meja-spare-disk-boot` or a real machine. Use the spare-disk skill for a TCG boot when the host has no KVM, QEMU, or bootc. |
| Portal Secret read with a real app id, or a Flatpak app | Use a booted session with a Flathub remote and a sandboxed app. |
| Package, parity, or image contract failure | Fix the manifest, the matrix, the Meja packages OCI, or the `meja:test` build. Rerun the headless suite. |
| A file, preset, PAM, or portal wiring failure in `image-facts` | Treat it as a real image regression. Fix the build or the `scripts/oo7-configure` wiring and rerun. |
| DEsk startup, Xwayland, input, clipboard, idle lock, session, PAM stack, Secret Service, or portal backend failure in the headless suite | Treat it as a real regression. Fix and rerun. Do not dismiss it as a headless limit unless the failure is exactly a named stub. |
| The `suite-map` check fails | The map, the doc, or the harness drifted. Run `python3 scripts/headless-suite-map.py --check` and fix the named id. |
| A headless pass but a product symptom on real hardware | The headless pass did not cover that path. Escalate to the matching GL/DRM or real-boot test. |

## Decision rule

1. If the test is in the headless suite and it fails on a path the suite claims to check, fix it. A pass or fail there is meaningful.
2. If the test is a stub or a `gl-drm` check, do not fake it. Read the reason, then use the matching host or boot workflow.
3. If the goal is ScreenCast, a locked-screen picture, lock-screen unlock, or real-seat input, do not use the pixman headless suite as proof.
4. If the goal is a real boot, a graphical login, the PAM session order, a keyring unlock at login, a password change, or a bootc deployment, use `meja-spare-disk-boot` or a real machine.
5. Record what was proven and what was not in the task log or buildlog.

## References

- `docs/headless-suite-map.md` for the per-check map and the stub list with reasons.
- `docs/headless-testing.md` for the harness description and the latest verification report.
- `docs/decisions.md` D16 for the pixman ScreenCast limit.
- `docs/glossary.md` for DEsk, Xwayland, ScreenCast, linux-dmabuf, and seat terms.
- `meja-spare-disk-boot` for the real boot, console login, PAM, greetd, and Secret Service workflow.
