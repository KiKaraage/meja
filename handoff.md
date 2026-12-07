# Handoff: Meja current state

Status: 2026-12-07. Image `21ade72b6093`, 250 contract packages, 0 unavailable. Utah parity: 444 contract rows, 382 non-GNOME runtime rows, 241 present, 141 gaps (1 P1, 122 P2, 18 P3). gdm and the GNOME stack are removed. greetd is the only display manager; gtkgreet on cage is the greeter. The oo7 replace is merged and tested. The headless suite is 93 checks (70 active, 22 optional, 15 stubs) and passes with one recorded skip: portal-screencast-interface (GL/DRM host required). The walkthrough is 16 kept and 4 not-captured, re-captured from `21ade72b6093` with 16/16 current.

## What is done

- U1 to U12 are merged and verified: package batches, matrix, IBus and input, sudo-rs coexistence, greetd and gtkgreet, the oo7 replace, Flathub, and the GNOME removal.
- oo7 replace: 4 oo7 packages, no gnome-keyring, PAM and portal wiring, the activation seam, and a pam_oo7 rebuilt with the upstream detach fix. Password-change re-encryption works. TCG spare-disk boots prove the boot, greetd enabled and active, the greeter render, console login, wrong-password rejection, oo7 automatic unlock and migration, and password-change re-encryption.
- sudo-rs coexistence, decision: Meja follows Utah and ships GNU sudo at `/usr/bin/sudo` plus the utah-packages `sudo-rs` 0.2.15 coexistence package. The package requires `sudo` and ships only `/usr/bin/sudo-rs`, `/usr/bin/visudo-rs`, and `/usr/bin/su-rs`. It ships no `/usr/bin/sudo`, no `/usr/bin/sudoedit`, and no PAM file. No Meja-built package is needed and no `[swap]` entry exists. The swap is not pursued.
- sudo-rs coexistence, tests: container tests on `21ade72b6093` prove the wheel gate, `sudo-rs -u`, `sudo-rs -i`, `sudo-rs -l`, the `/etc/sudoers.d` drop-in, the PAM service mapping, and wrong-password rejection. GNU `sudo` and `/usr/bin/sudo` still work. A TCG spare-disk boot proves the boot, greetd enabled and active, the greeter render, console login with wrong-password rejection, the same package and command facts, and a first user added with `useradd -G wheel`. The image has no first-user onboarding flow. A human graphical login is still owed. The evidence is in `docs/buildlog.md` section 36, `build/logs/coexist-functional.log`, `build/logs/coexist-boot-console.log`, and `build/logs/coexist-greeter-tcg.png`.
- GNOME removal: gdm leaves `[services]` and the 20 non-GNOME packages it pulled enter `[desk]`. The image is composed without gdm. Three GNOME rows remain as library dependencies: `gtk4`, `gsettings-desktop-schemas`, and `localsearch`.
- Headless suite: 93 checks (70 active, 22 optional), 15 stubs. It passes with one recorded skip: `portal-screencast-interface`, which needs a GL/DRM host. See `docs/headless-suite-map.md` and `docs/headless-testing.md`.
- X11 clipboard bridge, result: measured working under pixman on `localhost/meja:test` (`21ade72b6093`) in both directions. With Xwayland up, an X11 client read a `wl-copy` value as `UTF8_STRING` and as `STRING`, and the X11 `CLIPBOARD` owner was the Xwayland XWM window (`0x200001`). In the other direction, `wl-paste` read a value owned by an X11 client, and DEsk logged `clipboard: kept words, 10 bytes`. The same holds when the Wayland copy happens before Xwayland starts. The interactive suite now asserts both directions as `x11-clipboard-bridge`, and both pass under pixman.
- X11 clipboard bridge, mechanism: the bridge is wlroots' XWM. DEsk calls `wlr_xwayland_set_seat` in `xwayland_ready` (`src/wm.c`), and `xwayland/selection/selection.c` links the seat's `set_selection` event to the X11 selection owner. DEsk's `src/clips.c` reads the same seat event to keep the words. No bridge package is needed, and the image has no `xclip` or `xsel`. The X11 owner follows the Wayland selection, so it is cleared when the Wayland client drops the selection. The X11 to Wayland direction is wlroots `xwayland/selection/incoming.c`: Xwayland requests the Wayland seat selection when an X11 client owns `CLIPBOARD`, and it denies the transfer unless an X11 surface has focus.
- X11 clipboard bridge, probe caveat: the old `NO_SELECTION` was not reproduced, and the original probe command is not recorded, so that result is not explained. One way to get it: a probe must create its own requestor window, wait for `Xwayland is up`, and not export `WAYLAND_DISPLAY` or `DISPLAY` before DEsk starts. DEsk then names its socket `desk-N` instead of `wayland-0`, and a `wl-copy` against `wayland-0` then does nothing. The permanent check runs after `start_desk` sets the names, keeps one X11 client connected so Xwayland does not restart, and the write probe waits for DEsk to focus its window. The probe is `tests/headless/x11clip.c` and the check is `x11-clipboard-bridge`.
- Walkthrough: `docs/walkthrough.md`, the TSV, 16 frames, the manifest, the tool, and the skills. Corrected to 16 kept and 4 not-captured as `2e69366`. Re-captured from `21ade72b6093` on 2026-12-07: `capture` produced 15 frames with `fail=0`, `build` copied the greeter for 16 docs frames, and `check` and `freshness` report 16/16 current. The TSV now records the producer output size (`size`) and the preview input size (`in_size`) separately. The contact-sheet outputs are calendar 20480x5400, agenda 10240x6400, memo 17280x3200, book 10240x6400, lock 10240x2700, and boot 10240x800; the inputs are 5120x1800, 5120x3200, 5760x1600, 5120x3200, 5120x1800, and 5120x800. The clock, drawer, on-screen keyboard, and ScreenCast remain not-captured.
- Flathub is the only and default system remote (`2f78f96`).
- Power profiles: the decision is to keep `tuned-ppd`. The image ships `tuned-ppd`, which provides `ppd-service`. `power-profiles-daemon` is not installed because the two packages conflict. The parity P1 gap for `power-profiles-daemon` is a deliberate trade-off, not a missing interface.

## Measured probe

The X11 clipboard result above came from a probe that is now committed as `tests/headless/x11clip.c`. The interactive suite runs it as `x11-clipboard-bridge`. The original sequence inside `meja:test` under pixman:

```sh
export XDG_RUNTIME_DIR=/tmp/runtime
desk --headless --size 1280x800 >/tmp/desk.log 2>&1 &
# wait for "DEsk running on WAYLAND_DISPLAY=wayland-0", then set the names:
export WAYLAND_DISPLAY=wayland-0 DISPLAY=:0
/probe/x11clip hold &             # a window, so Xwayland starts and stays
# wait for "X11 programs: Xwayland is up on DISPLAY=:0"
wl-copy WL-TO-X11 & sleep 2
/probe/x11clip owner              # CLIPBOARD owner=0x200001, the XWM window
/probe/x11clip read UTF8_STRING   # type=UTF8_STRING fmt=8 n=9: bytes=WL-TO-X11
/probe/x11clip read STRING        # type=STRING fmt=8 n=9: bytes=WL-TO-X11
/probe/x11clip write X11-TO-WL /tmp/ready & sleep 2
wl-paste                          # X11-TO-WL
```

The probe has `hold`, `owner`, `read TARGET`, and `write TEXT FILE` modes. It creates a requestor window for every read. The `hold` mode keeps one X11 client connected so Xwayland and its XWM stay up across the short probes. The `write` mode maps a window and waits for DEsk to focus it before it takes `CLIPBOARD` ownership, because Xwayland denies an X11 to Wayland transfer without a focused X11 surface. The suite builds the probe to `tests/headless/bin/x11clip`. The earlier probe logs are `build/logs/x11-clipboard-probe.log`, `build/logs/x11-clipboard-probe4.log`, and `build/logs/x11-clipboard-probe5.log`. `build/logs/headless-interactive.log` records the current pass of `x11-clipboard-bridge`: the X11 owner is `0x200001`, the X11 reads return `MEJA-X11-BRIDGE` as `UTF8_STRING` and `STRING`, and `wl-paste` returns `MEJA-X11-BACK`.

## Open items

- A graphical greetd login. This needs a human display and keyboard. The greeter renders under TCG, but no human has logged in graphically. The image has no first-user onboarding flow; the usable console flow is `useradd -G wheel`, and the TCG boot tested it.
- A portal Secret app-id read through a sandboxed GTK or Flatpak app, and a real Screenshot or ScreenCast request. ScreenCast needs linux-dmabuf.
- A bootc-deployed disk, the bootloader, a bootc update, and a live rollback. The spare-disk rootfs boot is not a bootc deployment.
- The VMM Flatpak pilot. This needs `/dev/kvm`, virt-manager, and the app and permission choice. The full VM and guest-agent stack is P3.
- An IBus functional test and the first language list. This needs a GL/DRM host, a session, and a real keyboard.
- Hardware QA for fingerprint, TPM, smartcard, FIDO2, printing, scanning, audio, and firmware.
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