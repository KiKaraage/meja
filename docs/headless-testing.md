# Headless testing of the Meja image

This document describes the automated headless regression test for the Meja image. It records what the test checks, how to run it, and its known limits. The authoritative check list and stub list is `docs/headless-suite-map.md` with the machine-readable map in `tests/headless/suite-map.toml`. Terms such as DEsk, Xwayland, ScreenCast, and linux-dmabuf are defined in `docs/glossary.md`.

## Run the test

From the repository root:

    ./scripts/test-headless.sh

The test uses the local image name `meja:test`. To use another image:

    ./scripts/test-headless.sh --image my-image:latest

Useful options:

| Option | Effect |
| --- | --- |
| `--list` | Print one line per check: id, status, group. Does not need the image. |
| `--map` | Print the suite-map consistency check, the check list, and the stub list. |
| `--only NAME` | Run the host checks and the named scenario only. Repeat for more. |
| `--no-optional` | Skip the optional `pam` and `portal` scenarios. |
| `--no-build` | Do not rebuild the X11 probes. |

The test builds two small X11 probes on the host: the input client and the clipboard probe. It needs `podman`, `bash`, `python3`, and `gcc` with the X11 development files (and Xtst for the input client). If the host lacks those headers, start the `meja-build` container and run the test there. The harness falls back to that container when the host headers are missing.

The test does not change the runtime image. It does not install packages into `meja:test`. The only build artifacts are the X11 probes under `tests/headless/bin/`.

## The three groups

The suite has three groups. Each check prints PASS, FAIL, or SKIP, and a SKIP always prints its reason.

### Host checks

These run on the host before any container scenario:

- `build-x11-probes`: build or reuse `tests/headless/bin/xwayland-input` and `tests/headless/bin/x11clip`.
- `manifest-contract`: the manifest resolves to 250 contract packages and 0 unavailable.
- `install-contract`: the install list resolves to the same 250 packages and 0 unavailable.
- `parity-matrix`: `docs/matrices/utah-parity.tsv` matches `scripts/utah-parity.py` (444 rows, 382 runtime, 241 present, 141 gaps, 1 P1).
- `image-verifier`: the image carries the recorded 250-package contract and the DEsk session, PAM, and portal files.
- `image-version`: `/usr/bin/desk --version` prints `DEsk v0.2.2 (BETA)`.
- `image-facts`: 34 checks from `tests/headless/image-facts.sh` and `tests/headless/check-image-facts.py`. See the next section.
- `suite-map`: `tests/headless/suite-map.toml`, `docs/headless-suite-map.md`, and the harness agree, and every map check is implemented.

### Image facts

The image-facts group reads files and package queries inside the image and judges them. It proves the no-gdm image composition and the login wiring. It does not log in.

- gdm is not installed, and gnome-keyring and gnome-keyring-pam are not installed.
- The four oo7 packages are installed.
- `systemctl is-enabled greetd` says enabled, and `display-manager.service` points at `greetd.service`. The real boot applies the preset; the image carries the preset decision.
- The greeter runs `cage -- gtkgreet --command desk-session` as the `greeter` user, and all three binaries exist.
- `desk.desktop` runs `desk-session` and names the DEsk desktop.
- `/etc/pam.d/greetd` and `/etc/pam.d/login` each carry the three pam_oo7 lines, and `/etc/pam.d/passwd` carries the password line.
- `system-auth` has no pam_oo7, so sudo cannot receive the unlock payload.
- `/etc/pam.d/desk` includes a password stack for the screen lock.
- The `/etc/xdg` portal drop-in selects oo7-portal for Secret and wlr for ScreenCast. This must win over the desk package file, which still names gnome-keyring.
- The oo7 activation files point at the real binaries, the gnome-keyring Secret portal file is gone, and `/usr/libexec/xdg-desktop-portal-wlr` exists.
- The recorded contract has 250 packages and the image desk reports `DEsk v0.2.2`.
- `dbus-run-session`, `secret-tool`, and `libpam.so.0` are present for the optional scenarios.

### Scenarios

Each scenario runs in its own `meja:test` container with `--network=none`, a temporary runtime directory, and a mounted shot directory. The four required scenarios are `boot`, `interactive`, `idle`, and `session`. The two optional scenarios are `pam` and `portal`.

#### Boot

The boot scenario runs DEsk with the built-in screenshot and dump path:

    desk --headless --size 1280x800 --dump /shots/boot-dump.png \
      --screenshot /shots/boot.png --delay 3000 --exit-after-screenshot

It checks:

- The process exits with code 0.
- The DEsk log contains the version, the pixman renderer line, the first-frame line, the first-start line, the `DEsk running` line, the screenshot capture line, and the chrome dump line.
- The screenshot is a valid 1280x800 PNG with many colors.
- DEsk's own cairo dump is a valid 1280x800 PNG with many colors. This is a second render path, independent of `grim`.

#### Interactive

The interactive scenario starts DEsk with the session autostart path. It then runs an X11 probe that creates a window named `XWAYLAND-OK`.

It checks:

- DEsk reports a running Wayland display.
- DEsk starts Xwayland and logs the `X11 programs: Xwayland is up` line.
- The X11 probe receives a synthetic key from the XTest extension and writes `XWAYLAND-OK`, `XINPUT-OK`, and `RESULT_OK`.
- The DEsk log contains the `an X11 window comes onto the desk: XWAYLAND-OK` line.
- The desk reaches the `the desk is up` state.
- `wl-copy` and `wl-paste` round-trip a regular clipboard value.
- `wl-copy --primary` and `wl-paste --primary` round-trip a primary selection value.
- A 64x48 `image/png` round-trips byte for byte through the clipboard. This tests the image clipboard and its size limit, a different path from words.
- The X11 clipboard bridge works in both directions under pixman. An X11 client reads a `wl-copy` value as `UTF8_STRING` and `STRING`, and `wl-paste` reads a value owned by an X11 client. The check is `x11-clipboard-bridge`. The probe is `tests/headless/x11clip.c`; it creates a requestor window, waits for DEsk to focus its write window, and never sees `DISPLAY` or `WAYLAND_DISPLAY` before DEsk starts.
- `grim` produces a valid 1280x800 PNG with many colors.

The input probe is a small C program. It focuses the X11 window, clicks it, and sends a key with XTest. The click is needed because DEsk manages X11 windows and may not focus a new window immediately.

#### Idle

The idle scenario sets `DESK_IDLE_TEST_S=3`. It checks:

- The DEsk log contains `lock: locked`.
- The DEsk log contains the idle dark line: `screen: nobody has touched anything for 3 s: dark, the door locked first`.
- DEsk is still running while locked.

The test does not capture the lock screen. The locked output is denied to `grim` by design, and the lock film dump needs the medium graphics level, which pixman does not reach. The check proves the lock transition from DEsk's log lines.

#### Session

The session scenario starts `desk-session`, the login wrapper, with a temporary autostart config. It copies the config to a writable directory because the wrapper may write GTK settings there.

It checks:

- `desk-session` starts DEsk and logs the `DEsk running` line.
- The autostart probe runs and writes its result file.
- The DEsk log contains the `autostart: Meja autostart probe` entry.
- The session exports `XDG_CURRENT_DESKTOP=DEsk` and `XDG_SESSION_TYPE=wayland`. The portal keys its config on the desktop name, so this is what makes the `/etc/xdg` drop-in apply.
- `grim` produces a valid 1280x800 PNG with many colors.

#### PAM and Secret Service (optional)

The pam scenario creates a throwaway local user with a known password, then:

- Calls PAM directly through `tests/headless/pam-probe.py` for the `desk`, `login`, `greetd`, `system-auth`, and `su` stacks. Each stack must accept the right password and reject a wrong one. The probe runs as the throwaway user, so `su` asks for the password instead of accepting root through pam_rootok.
- Starts `oo7-daemon` on a private session bus and checks that it owns `org.freedesktop.secrets`.
- Stores, searches, and reads a secret with `secret-tool`.
- Drops the legacy `login.keyring` fixture from `tests/headless/fixtures/legacy-keyring` in place and checks that oo7 migrates it, writes a `v1` keyring, and reads the old item.
- Repeats the run with a wrong keyring password and checks that the keyring stays locked and oo7 logs `Incorrect secret`.

This proves the PAM stacks and the Secret Service code paths. It does not prove a login, a session, the PAM session order, or a keyring unlock at login.

#### Portal backend selection (optional)

The portal scenario starts DEsk headless, then starts `xdg-desktop-portal` on a private session bus with `XDG_CURRENT_DESKTOP=DEsk`. It checks:

- DEsk created a Wayland socket, and the private bus and the portal exited cleanly.
- The portal exports `org.freedesktop.portal.Secret`. The interface exists only when a Secret backend was selected, which proves the `/etc/xdg` drop-in wins.
- `org.freedesktop.impl.portal.desktop.oo7` owns the Secret backend name.
- The GTK fallback backend starts.
- ScreenCast and Screenshot: SKIP with the observed reason. `xdg-desktop-portal-wlr` exits with `failed to initialize screencast` because pixman has no `linux-dmabuf`. A positive test needs a GL/DRM host.

## Where the logs are

Each scenario writes two files under `build/logs/`:

- `headless-<mode>.log` contains the CHECK lines and the final RESULT line.
- `headless-<mode>-desk.log` contains the full DEsk log.

The image facts write `headless-image-facts.log`. The host checks write `headless-host.log`. A full run can be recorded with `build/logs/headless-suite-run.log`.

The screenshots are under `build/headless/shots/`. They are test output and are not committed.

The test runs each scenario in a tmux session named `meja-headless-<pid>-<mode>`. The tmux session ends when the scenario ends. The host script kills the session after it finishes. The container uses `--network=none`.

If tmux is not available, the harness falls back to a direct `timeout` run. The logs are still written under `build/logs/`.

## The suite map and the stubs

`docs/headless-suite-map.md` records every check, what it proves, what it approximates, and every stub with a reason. `tests/headless/suite-map.toml` is the machine-readable copy. `scripts/headless-suite-map.py` reads both:

    python3 scripts/headless-suite-map.py --list
    python3 scripts/headless-suite-map.py --stubs
    python3 scripts/headless-suite-map.py --check

The full run also calls `--check-run` over the run logs. It fails when a check that ran is not in the map, or an active check did not run. A skip is recorded, so a silent skip cannot pass.

The stubs are the coverage the suite does not claim. They are:

- ScreenCast and a Screenshot portal request: need a GL/DRM host.
- A locked-screen picture, and unlocking the lock screen with a password: need a real seat or a GL/DRM host.
- Real-seat keyboard and pointer input: the input check is an X11 XTest probe.
- A graphical greetd login, a greetd-started DEsk session, and first-user setup: need a real boot.
- The PAM session order and a keyring unlock at login: need a real login. Covered on a real boot in `docs/buildlog.md` section 32.
- A password change that re-encrypts the keyring: needs a real login. Covered on a real boot in `docs/buildlog.md` section 32.
- A portal Secret read with a sandboxed application id, and a real Flatpak app: need a real session and a Flathub remote.
- A bootc-deployed disk, a live rollback, and IBus input: need a real deployment or a real seat.
- A pixel diff between frames: needs a stable scene and a GL renderer.

## Known limits

The headless pixman backend is a CPU renderer. It has these limits:

- No ScreenCast positive test. A pixman renderer has no `linux-dmabuf`, and `xdg-desktop-portal-wlr` 0.9.0 exits in `wlr_screencast_init` before it answers ScreenCast or Screenshot. A positive test needs a GL/DRM host. See `docs/decisions.md` D16.
- No locked-screen visual capture. When the screen locks, `grim` is denied the output. The idle-lock test checks DEsk's log lines, not a picture of the lock screen.
- No real seat. The test runs without a real seat, keyboard, or mouse. The input test is an X11 XTest key probe through Xwayland. It does not test the compositor seat's keyboard path, the Super+L binding, or unlock by physical input.
- No full login services. The test does not start greetd or logind. It starts the compositor directly or through `desk-session` with a temporary runtime directory. The image facts prove the greetd wiring; a graphical login needs a real boot.
- The PAM scenario calls PAM directly. It proves the stacks accept and reject, not the session order, the login-time unlock, or the lock UI.
- The X11 clipboard bridge check runs under pixman, not on a real seat. The X11 `CLIPBOARD` owner is the Xwayland XWM window, and it clears when the Wayland client drops the selection. The probe must create a requestor window and must not export `WAYLAND_DISPLAY` or `DISPLAY` before DEsk starts, because DEsk then uses a `desk-N` socket and a `wl-copy` against `wayland-0` does nothing. The check runs after `start_desk` sets the names. It also keeps one X11 client connected so Xwayland does not restart between the short probes, and its write probe waits for DEsk to focus its window because Xwayland refuses an X11 to Wayland transfer without a focused X11 surface. The check proves the bridge path, not a paste between two real applications.

These limits are intentional. They keep the test repeatable on a machine without a GPU or a physical seat. A GL/DRM host or a real boot is still needed for the other stubs above.

## Verification report

Date: 2026-12-07 (UTC). Image: `localhost/meja:test` (`21ade72b6093`), 9.07 GB, 1128 installed packages, contract 250. Host: Ubuntu 24.04 work machine.

Command:

    ./scripts/test-headless.sh

Result:

    Host checks: 8 passed, 0 failed, 0 skipped
    Image facts: 34 passed, 0 failed, 0 skipped
    Scenarios:   6 passed, 0 failed, 0 skipped
    suite map run: 93 checks matched the map, 1 skipped
    OVERALL: PASS

The run contains 50 scenario checks:

- `boot`: 10 checks. The process exits 0. The log has the DEsk version, pixman renderer, first-frame, first-start, running, screenshot-capture, and chrome-dump lines. The grim screenshot and the cairo dump are both 1280x800 PNGs with thousands of colors.
- `interactive`: 10 checks. The log has Xwayland up, the `XWAYLAND-OK` window line, and `the desk is up`. The X11 probe received the XTest key. The regular, primary, and image clipboard roundtrips passed. The X11 clipboard owner was `0x200001`, the Xwayland XWM window. The X11 client read the Wayland value as `UTF8_STRING` and `STRING`, and `wl-paste` read the X11 value. The `grim` PNG is 1280x800 with about 18500 colors.
- `idle`: 3 checks. The log has `lock: locked` and the idle dark line with `the door locked first`. DEsk was still running.
- `session`: 5 checks. `desk-session` started DEsk, the autostart probe ran with `XDG_CURRENT_DESKTOP=DEsk` and `XDG_SESSION_TYPE=wayland`, the log has the autostart entry, and the screenshot is a valid 1280x800 PNG.
- `pam`: 17 checks. The `desk`, `login`, `greetd`, `system-auth`, and `su` stacks accepted the right password and rejected a wrong one. oo7 owned `org.freedesktop.secrets`, stored and read a secret, migrated the legacy `login.keyring`, and rejected a wrong keyring password with `Incorrect secret`.
- `portal`: 5 checks and 1 skip. DEsk created the Wayland socket, the private bus and the portal exited cleanly, the portal exported `org.freedesktop.portal.Secret`, the oo7 backend owned its name, and the GTK fallback started. ScreenCast and Screenshot were skipped with the pixman reason.

The host checks reported:

- `build-x11-probes`: used the existing `xwayland-input` and `x11clip` binaries.
- `manifest-contract`: 250 contract packages, 0 unavailable.
- `install-contract`: 250 contract packages, 0 unavailable.
- `parity-matrix`: 444 rows, 382 runtime, 141 gaps.
- `image-verifier`: 250 contract packages and the DEsk session files.
- `image-version`: `DEsk v0.2.2 (BETA)`.
- `image-facts`: 34 passed, 0 failed, 0 skipped.
- `suite-map`: 93 checks (70 active, 22 optional), 15 stubs, 0 warnings.

The per-scenario logs and the full DEsk logs are under `build/logs/`. The harness builds each X11 probe from source when it is missing or older than its `.c` file.

Not tested in this report: ScreenCast, a Screenshot portal request, a locked-screen screenshot, unlocking the lock screen, real-seat input, Super+L, a graphical greetd login, first-user setup, a login-time keyring unlock, password-change re-encryption, a portal app-id secret read, a Flatpak app, a bootc-deployed disk, a live rollback, and IBus. Those are the stubs in `docs/headless-suite-map.md`.
