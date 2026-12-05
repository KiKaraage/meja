# Headless testing of the Meja image

This document describes the automated headless regression test for the Meja image. It records what the test checks, how to run it, and its known limits. Terms such as DEsk, Xwayland, ScreenCast, and linux-dmabuf are defined in `docs/glossary.md`.

## Run the test

From the repository root:

    ./scripts/test-headless.sh

The test uses the local image name `meja:test`. To use another image:

    ./scripts/test-headless.sh --image my-image:latest

The test builds a small X11 input probe on the host. It needs `podman`, `bash`, `python3`, and `gcc` with the X11 and Xtst development files. If the host lacks those headers, start the `meja-build` container and run the test there. The harness falls back to that container when the host headers are missing.

The test does not change the runtime image. It does not install packages into `meja:test`. The only build artifact is the X11 probe under `tests/headless/bin/`.

## What the host checks

The host checks run before the container scenarios:

- The package manifest contract. The check must report 206 contract packages and 0 unavailable entries.
- The install manifest check. It must report the same 206 packages and 0 unavailable entries.
- The installed image contract. The image verifier must report 206 verified contract packages and the DEsk session files.
- The desk version. `/usr/bin/desk --version` must print `DEsk v0.2.2 (BETA)`.
- The X11 input probe build. The harness builds `tests/headless/bin/xwayland-input` from `tests/headless/xwayland-input.c`.

## What the container scenarios check

Each scenario runs in its own `meja:test` container with `--network=none`. The container has a temporary runtime directory and a mounted shot directory.

### Boot scenario

The boot scenario runs DEsk with the built-in screenshot path:

    desk --headless --size 1280x800 --screenshot /shots/boot.png --delay 3000 --exit-after-screenshot

It checks:

- The process exits with code 0.
- The DEsk log contains the version, the pixman renderer line, the first-frame line, the first-start line, the `DEsk running` line, and the screenshot capture line.
- The screenshot is a valid 1280x800 PNG (Portable Network Graphics) with many colors. The check rejects a blank, frozen, or truncated image.

### Interactive scenario

The interactive scenario starts DEsk with the session autostart path. It then runs an X11 probe that creates a window named `XWAYLAND-OK`.

It checks:

- DEsk reports a running Wayland display.
- DEsk starts Xwayland and logs the `X11 programs: Xwayland is up` line.
- The X11 probe receives a synthetic key from the XTest extension and writes `XWAYLAND-OK`, `XINPUT-OK`, and `RESULT_OK`.
- The DEsk log contains the `an X11 window comes onto the desk: XWAYLAND-OK` line.
- The desk reaches the `the desk is up` state.
- `wl-copy` and `wl-paste` round-trip a regular clipboard value.
- `wl-copy --primary` and `wl-paste --primary` round-trip a primary selection value.
- `grim` produces a valid 1280x800 PNG with many colors.

The input probe is a small C program. It focuses the X11 window, clicks it, and sends a key with XTest. The click is needed because DEsk manages X11 windows and may not focus a new window immediately.

### Idle lock scenario

The idle scenario sets `DESK_IDLE_TEST_S=3`. It checks:

- The DEsk log contains `lock: locked`.
- The DEsk log contains the idle dark line: `screen: nobody has touched anything for 3 s: dark, the door locked first`.
- DEsk is still running while locked.

The test does not capture the lock screen. The locked output is denied to `grim` by design. The check proves the lock transition from DEsk's log lines.

### Session scenario

The session scenario starts `desk-session`, the login wrapper, with a temporary autostart config. It copies the config to a writable directory because the wrapper may write GTK settings there.

It checks:

- `desk-session` starts DEsk and logs the `DEsk running` line.
- The autostart probe runs and writes its result file.
- The DEsk log contains the `autostart: Meja autostart probe` entry.
- `grim` produces a valid 1280x800 PNG with many colors.

The test exercises the wrapper and the freedesktop autostart path. It does not start GDM (the GNOME display manager), logind (the systemd seat and login service), or a full seat.

## Where the logs are

Each scenario writes two files under `build/logs/`:

- `headless-<mode>.log` contains the CHECK lines and the final RESULT line.
- `headless-<mode>-desk.log` contains the full DEsk log.

The screenshots are under `build/headless/shots/`. They are test output and are not committed.

The test runs each scenario in a tmux session named `meja-headless-<pid>-<mode>`. The tmux session ends when the scenario ends. The host script kills the session after it finishes. The container uses `--network=none`.

If tmux is not available, the harness falls back to a direct `timeout` run. The logs are still written under `build/logs/`.

## Known limits

The headless pixman backend is a CPU renderer. It has these limits:

- No ScreenCast positive test. A pixman renderer has no `linux-dmabuf`. The `xdg-desktop-portal-wlr` 0.9.0 screencast path needs `linux-dmabuf`. This harness does not test ScreenCast and makes no claim that it works. A positive ScreenCast test needs a GL/DRM host.
- No locked-screen visual capture. When the screen locks, `grim` is denied the output. The idle-lock test checks DEsk's log lines, not a picture of the lock screen.
- No real seat. The test runs without a real seat, keyboard, or mouse. The input test is an X11 XTest key probe through Xwayland. It does not test the compositor seat's keyboard path, the Super+L binding, or unlock by physical input.
- No full login services. The test does not start GDM, logind, or a full seat. It starts the compositor directly or through `desk-session` with a temporary runtime directory.

These limits are intentional. They keep the test repeatable on a machine without a GPU or a physical seat. A GL/DRM host is still needed for the positive ScreenCast and real-seat tests. See `docs/decisions.md` D16.

## Verification report

Date: 2026-12-05 (UTC). This is the earlier pre-U4 report. It records the 185-package contract before the Flatpak and container batch. The current-state contract is 191; see the host checks above. Image: `meja:test`, built from this checkout. Host: Ubuntu 24.04 work machine.

Command:

    ./scripts/test-headless.sh

Result:

    Host checks: 5 passed, 0 failed
    Scenarios:   4 passed, 0 failed
    OVERALL: PASS

The run contains 23 scenario checks:

- `boot`: 8 checks, 0 failed. The process exits 0. The log has the DEsk version, pixman renderer, first-frame, first-start, running, and screenshot-capture lines. The PNG is 1280x800 with about 2760 colors.
- `interactive`: 8 checks, 0 failed. The log has Xwayland up, the `XWAYLAND-OK` window line, and the `the desk is up` line. The X11 probe received the XTest key and wrote `XINPUT-OK` and `RESULT_OK`. The regular and primary clipboard roundtrips passed. The `grim` PNG is 1280x800 with about 18500 colors.
- `idle`: 3 checks, 0 failed. The log has `lock: locked` and the idle dark line with `the door locked first`. DEsk was still running.
- `session`: 4 checks, 0 failed. `desk-session` started DEsk, the autostart probe ran, the log contains the autostart entry, and the screenshot is a valid 1280x800 PNG with about 650 colors.

The host checks reported:

- `build-xwayland-client`: built the test probe.
- `manifest-contract`: validated 185 contract packages; 0 unavailable.
- `install-contract`: validated 185 contract packages; 0 unavailable.
- `image-verifier`: verified 185 contract packages and the DEsk session files.
- `image-version`: `DEsk v0.2.2 (BETA)`.

The per-scenario logs and the full DEsk logs are under `build/logs/`. The last run was made after building the X11 probe from source.

Not tested in this report: ScreenCast, a locked-screen screenshot, real-seat input, Super+L, and unlock by physical input. Those are the known limits above.