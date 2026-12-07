# Handoff: Meja current state

Status: 2026-12-07. Image `21ade72b6093`, 250 contract packages, 0 unavailable. Utah parity: 444 contract rows, 382 non-GNOME runtime rows, 241 present, 141 gaps (1 P1, 122 P2, 18 P3). gdm and the GNOME stack are removed. greetd is the only display manager; gtkgreet on cage is the greeter. The oo7 replace is merged and tested. The headless suite is 92 checks (69 active, 22 optional, 16 stubs) and passes. The walkthrough is 16 kept and 4 not-captured, re-captured from `21ade72b6093` with 16/16 current.

## What is done

- U1 to U12 are merged and verified: package batches, matrix, IBus and input, sudo-rs coexistence, greetd and gtkgreet, the oo7 replace, Flathub, and the GNOME removal.
- oo7 replace: 4 oo7 packages, no gnome-keyring, PAM and portal wiring, the activation seam, and a pam_oo7 rebuilt with the upstream detach fix. Password-change re-encryption works. TCG spare-disk boots prove the boot, greetd enabled and active, the greeter render, console login, wrong-password rejection, oo7 automatic unlock and migration, and password-change re-encryption.
- GNOME removal: gdm leaves `[services]` and the 20 non-GNOME packages it pulled enter `[desk]`. The image is composed without gdm. Three GNOME rows remain as library dependencies: `gtk4`, `gsettings-desktop-schemas`, and `localsearch`.
- Headless suite: 92 checks, 16 stubs, full pass. See `docs/headless-suite-map.md` and `docs/headless-testing.md`.
- Walkthrough: `docs/walkthrough.md`, the TSV, 16 frames, the manifest, the tool, and the skills. Corrected to 16 kept and 4 not-captured as `2e69366`. Re-captured from `21ade72b6093` on 2026-12-07: `capture` produced 15 frames with `fail=0`, `build` copied the greeter for 16 docs frames, and `check` and `freshness` report 16/16 current. The TSV now records the producer output size (`size`) and the preview input size (`in_size`) separately. The contact-sheet outputs are calendar 20480x5400, agenda 10240x6400, memo 17280x3200, book 10240x6400, lock 10240x2700, and boot 10240x800; the inputs are 5120x1800, 5120x3200, 5760x1600, 5120x3200, 5120x1800, and 5120x800. The clock, drawer, on-screen keyboard, and ScreenCast remain not-captured.
- Flathub is the only and default system remote (`2f78f96`).
- Power profiles: the decision is to keep `tuned-ppd`. The image ships `tuned-ppd`, which provides `ppd-service`. `power-profiles-daemon` is not installed because the two packages conflict. The parity P1 gap for `power-profiles-daemon` is a deliberate trade-off, not a missing interface.

## Open items

- A graphical greetd login and first-user setup. This needs a human display and keyboard. The greeter renders under TCG, but no human has logged in graphically.
- A portal Secret app-id read through a sandboxed GTK or Flatpak app, and a real Screenshot or ScreenCast request. ScreenCast needs linux-dmabuf.
- A bootc-deployed disk, the bootloader, a bootc update, and a live rollback. The spare-disk rootfs boot is not a bootc deployment.
- A sudo-rs swap. This is a separate gate. It needs a Meja-built package that provides `/usr/bin/sudo` without requiring sudo, a protection override, and a GL/DRM boot and first-user test. The coexistence package is in place and `/usr/bin/sudo` is still GNU sudo.
- The VMM Flatpak pilot. This needs `/dev/kvm`, virt-manager, and the app and permission choice. The full VM and guest-agent stack is P3.
- An IBus functional test and the first language list. This needs a GL/DRM host, a session, and a real keyboard.
- Hardware QA for fingerprint, TPM, smartcard, FIDO2, printing, scanning, audio, and firmware.
- The X11-to-Wayland clipboard bridge. A manual X11 read returned `NO_SELECTION`; it is unresolved.
- Password-change re-encryption for a second keyring that holds a different secret.

Open questions: the first IBus language list; the Flatpak VMM app and permissions; the Flatpak app set and remote policy; and the PipeWire migration trigger.

## Utah parity

The full matrix and component table are in `docs/matrices/UTAH-PARITY.md` and `docs/matrices/utah-parity.tsv`. The runtime has 382 rows, 241 present, and 141 gaps (1 P1, 122 P2, 18 P3). The P1 gap is `power-profiles-daemon`, which conflicts with `tuned-ppd`. That single P1 gap is a deliberate trade-off: the image keeps `tuned-ppd`, and the matrix count stays honest at 1 P1. The main P2 areas are networking (22), power (22), configuration and service files (22), command-line tools (13), file systems (10), virtual machines (6), audio (6), base and boot (6), desktop integration (5), printing (5), security (2), device support (2), and input (1). GNOME has 46 rows, 3 present, and 43 gaps. Build tooling has 10 rows, 1 present, and 9 gaps. Five installer names are documented unavailable. Containers, firmware, and fonts are complete.

## Key commands

Check the matrix without changing files:

```sh
./scripts/test-utah-parity.sh
python3 scripts/utah-parity.py --check
```

Run the headless suite:

```sh
./scripts/test-headless.sh
```

Check the walkthrough:

```sh
./scripts/meja-walkthrough check
./scripts/meja-walkthrough freshness
```

The spare-disk boot workflow is in `.agents/skills/meja-spare-disk-boot/SKILL.md` and `docs/buildlog.md` sections 31 to 34.

## References

- `docs/decisions.md` for D13 to D31.
- `docs/buildlog.md` for the oo7 boots and the GNOME removal (sections 31 to 34).
- `docs/headless-suite-map.md` and `docs/headless-testing.md` for the suite map, the stubs, and the limits.
- `docs/matrices/UTAH-PARITY.md` and `docs/matrices/utah-parity.tsv` for the matrix.
- `docs/runbooks/greetd-switch.md` for the greetd runbook.
- `docs/spikes/` for the oo7 and VMM designs.
- `.agents/skills/` for the headless, spare-disk, walkthrough, and oo7 workflows.

## Working rules

- Commit atomically to `main`. No pull requests and no feature branches while GitHub Actions and container publishing are not set up.
- Use one apply subagent, then one independent verify subagent. Use `kenari/deepseek-v4-1-flash` unless told otherwise. The verifier recomputes from the source of truth and must not modify files.
- Use tmux for long builds, boots, and tests. Logs go under `build/logs/` and sessions detach cleanly.
- No em dashes. No hard-wrapped Markdown. One paragraph or list item per line. Use Simplified Technical English.
- Do not claim a test that was not run. A pixman or headless run proves configuration and code paths, not a graphical login, ScreenCast, an app-id portal read, a bootc deployment, or a live rollback. A TCG spare-disk boot proves console-level login, PAM, and migration, not a human graphical login or a bootc deployment.