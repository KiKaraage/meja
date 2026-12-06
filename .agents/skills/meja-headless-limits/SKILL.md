---
name: meja-headless-limits
description: Use when deciding what a pixman/headless Meja test proves, what it does not prove, and whether to escalate to a GL/DRM host or a real spare-disk boot. Covers ScreenCast, locked-screen capture, real-seat input, login, and known limits.
---

# Meja headless limits and escalation

Use this skill when a headless test passes or fails and you need to decide what the result proves, what it does not prove, and whether the next step is a GL/DRM host or a real boot. It is the companion to `meja-headless-testing`.

## Rule

A pixman/headless pass proves the containerized DEsk desktop path. It does not prove ScreenCast, a real seat, a physical keyboard or mouse, Super+L, unlock by physical input, a locked-screen screenshot, GDM or logind login, or a real boot. Do not claim those from a headless pass.

## What the headless suite proves

- The image contract: the manifest count, 0 unavailable packages, the image verifier, and the desk version.
- DEsk boots under the pixman headless backend and reaches the running and up states.
- Xwayland starts and an X11 client can appear.
- X11 input can reach a client through XTest.
- Regular and primary clipboard selections work.
- Idle lock transitions and the lock-first dark log line.
- `desk-session` starts DEsk and autostart runs.
- Screenshots are valid, non-blank PNGs.

## What it does not prove

- ScreenCast or screencast capture. Pixman has no `linux-dmabuf`. `xdg-desktop-portal-wlr` 0.9.0 needs it for its screencast path. A positive test needs a GL/DRM host.
- A locked-screen visual capture. `grim` is denied the locked output. The idle check uses DEsk log lines.
- Real-seat input. The X11 XTest probe is not the compositor seat. It does not test the seat keyboard path, Super+L, unlock by physical input, or a real keyboard layout.
- A real login. The suite starts DEsk directly or through `desk-session` with a temporary runtime directory. It does not start GDM or logind or a full seat.
- A real boot. It does not test the bootloader, systemd units, greetd, PAM, or a real seat.
- IBus or other input-method behavior. The current suite does not test IBus input. A real keyboard and a GL/DRM host are needed for that.
- Flatpak or portal app behavior. The headless suite does not run a real Flatpak app or a portal app id.

## Escalation table

| Symptom or goal | Next step |
| --- | --- |
| ScreenCast positive test | Use a GL/DRM host with a session. Start a session bus, PipeWire, and `xdg-desktop-portal`, then call the ScreenCast portal. Do not use pixman. |
| Locked-screen screenshot | Use a GL/DRM host or a real seat. The headless pixman output is denied by design. |
| Real keyboard, Super+L, unlock, or IBus | Use a GL/DRM host with a real seat and keyboard. |
| greetd login, PAM, oo7, keyring migration, or a real boot | Use `meja-spare-disk-boot` or a real machine. Use the spare-disk skill for a TCG boot when the host has no KVM, QEMU, or bootc. |
| Package or image contract failure | Fix the manifest, the Meja packages OCI, or the `meja:test` build. Rerun the headless suite. |
| DEsk startup, Xwayland, clipboard, idle lock, or session failure in the headless suite | Treat it as a real DEsk regression. Fix and rerun. Do not dismiss it as a headless limit unless the failure is exactly a known limit. |
| A headless pass but a product symptom on real hardware | The headless pass does not cover that path. Escalate to the matching GL/DRM or real-boot test. |

## Decision rule

1. If the test is in the headless suite and it fails on a path the suite claims to check, fix it. A pass or fail there is meaningful.
2. If the test is a known limit, do not fake it. Document the limit and use the matching host or boot workflow.
3. If the goal is ScreenCast, a locked-screen image, or real-seat input, do not use the pixman headless suite as proof.
4. If the goal is a real boot, login, PAM, greetd, or Secret Service, use `meja-spare-disk-boot` or a real machine.
5. Record what was proven and what was not in the task log or buildlog.

## References

- `docs/headless-testing.md` for the harness check list.
- `docs/decisions.md` D16 for the pixman ScreenCast limit.
- `docs/glossary.md` for DEsk, Xwayland, ScreenCast, linux-dmabuf, and seat terms.
- `meja-spare-disk-boot` for the real boot and login workflow.