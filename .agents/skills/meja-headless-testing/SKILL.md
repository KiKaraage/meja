---
name: meja-headless-testing
description: Use when running or changing the automated pixman/headless DEsk regression suite for the Meja image. Covers the host contract checks, the four scenarios, logs, failure triage, and how to add a check.
---

# Meja headless testing workflow

Use this skill for the automated pixman/headless DEsk regression suite. It is the fast workflow for package manifest changes, image rebuilds, DEsk or wlroots changes, portal config changes, and desktop regressions. It does not prove ScreenCast, a real seat, or a locked-screen screenshot.

Terms such as DEsk, Xwayland, ScreenCast, and linux-dmabuf are defined in `docs/glossary.md`.

## When to use

- After changing `packages/base.toml`, `packages/meja.toml`, or a Meja package.
- After rebuilding `meja:test`.
- After changing DEsk, wlroots, Xwayland, portal, clipboard, or session config.
- Before handing a change that touches the desktop stack.
- When you need a repeatable regression pass without a GPU or a physical seat.

Use `meja-spare-disk-boot` for a real boot, login, PAM, greetd, or Secret Service test. Use a GL/DRM host for ScreenCast or real-seat input. See `meja-headless-limits` for the boundary.

## Facts

- The default image name is `meja:test`.
- The harness checks the current manifest contract. It expects 231 packages and 0 unavailable entries at the time of writing.
- It runs four scenarios: boot, interactive, idle, and session.
- It prints host check counts, scenario counts, and `OVERALL: PASS` or `OVERALL: FAIL`.
- It exits 0 only when every check passes. A missing image or a missing required tool exits 2.
- It uses tmux for long runs and keeps logs under `build/logs/`.
- It does not modify the runtime image. It builds only the X11 input probe under `tests/headless/bin/`.

## Prerequisites

- `meja:test` exists. Build it with `podman build -t meja:test .` if needed.
- `podman`, `bash`, and `python3`.
- `gcc` with X11 and Xtst development files, or the `meja-build` container.
- `tmux` is preferred. The harness falls back to `timeout` if it is missing.
- Free space for logs and screenshots under `build/`.

## Run the workflow

1. Confirm the image is current. If you rebuilt the image, use the new tag or rebuild `meja:test`. Check the image ID if a failure looks stale.
2. Run the full suite from the repository root:

   ```sh
   ./scripts/test-headless.sh
   ```

   Use `--image NAME` for another image. Use `--no-build` when the X11 probe is already built and you only want to rerun the checks.
3. Read the summary. A pass looks like:

   ```text
   Host checks: 5 passed, 0 failed
   Scenarios:   4 passed, 0 failed
   OVERALL: PASS
   ```

   The run contains 23 scenario checks: boot 8, interactive 8, idle 3, session 4.
4. If it passes, the pixman/headless baseline is good for the changed scope. Record the result in the task log or buildlog if the change needs a record.
5. If it fails, use the failure playbook below. Do not weaken a check to make it pass. Add a known-limit note only when the limit is real and documented.

## What each scenario proves

### Boot

- Runs DEsk with the built-in `--screenshot` and `--exit-after-screenshot` path.
- Checks exit 0.
- Checks the pixman renderer line, the first-frame line, the first-start line, the `DEsk running` line, and the capture line.
- Checks a valid 1280x800 PNG with many colors.

### Interactive

- Starts DEsk with the session autostart path.
- Starts an X11 probe named `XWAYLAND-OK`.
- Waits for Xwayland, sends an XTest key, and checks the window log line.
- Checks regular and primary clipboard roundtrips with `wl-copy` and `wl-paste`.
- Takes a `grim` screenshot and checks it.
- Waits for `the desk is up`.

### Idle

- Sets `DESK_IDLE_TEST_S=3`.
- Checks `lock: locked` and the idle dark line with `the door locked first`.
- Checks that DEsk is still running.

### Session

- Starts `desk-session` with a temporary autostart config.
- Checks that DEsk starts, the autostart probe runs and logs, and a screenshot is valid.

## Where the logs are

- `build/logs/headless-<mode>.log`: the scenario CHECK lines and the final RESULT.
- `build/logs/headless-<mode>-desk.log`: the full DEsk log.
- `build/logs/headless-test-run.log`: a single full record when you tee the harness output.
- `build/headless/shots/`: screenshots. These are test output and are not committed.

The harness runs each scenario in a tmux session named `meja-headless-<pid>-<mode>` and kills it after the run. The container uses `--network=none`.

## Failure playbook

- Manifest count mismatch: the manifest changed and the harness still expects the old count. Update the harness header and the three grep strings together, plus the current-state docs. The buildlog records this pattern. Then rerun.
- Image verifier failure: the image does not contain the recorded contract or the DEsk session files. Rebuild `meja:test` from the current manifest and Meja packages OCI. Check that the Meja packages OCI is current.
- Boot fails before `DEsk running`: check the pixman and backend lines in the DEsk log. A missing pixman line means the headless backend or renderer is not active. A backend failure is an image or DEsk build regression.
- `Xwayland did not become ready` or the input probe fails: check the interactive DEsk log for the X11 and Xwayland lines. The X11 probe opens the display and triggers Xwayland. A display or Xwayland build regression shows here.
- Clipboard fails: check the interactive log for the clipboard owner and the `wl-paste` result. A data-device regression or a missing `wl-clipboard` install is likely.
- `grim failed` or a missing PNG: check `WAYLAND_DISPLAY`, `XDG_RUNTIME_DIR`, and the screenshot path. The scenario sets both. Each scenario uses a fresh container, so a stale runtime directory is unlikely.
- `desk-session did not report a running display`: check whether the autostart config was copied to a writable directory. The wrapper may write GTK settings there. A read-only config can stop the wrapper.
- PNG is blank or the wrong size: check the screenshot delay and the DEsk log. A blank PNG can mean the desktop was not up when the capture ran. The interactive and session scenarios wait for the up state.
- Any failure: read the full DEsk log, not just the CHECK line. The harness prints the DEsk log path. On failure it also prints the last 80 lines.

## Adding a check

- Add a host check in `scripts/test-headless.sh` for manifest, image, or version facts.
- Add a scenario check in `tests/headless/scenario.sh` for DEsk log lines, exit codes, clipboard, or screenshots.
- Keep checks deterministic and within the pixman limits. Do not fake a ScreenCast or real-seat result.
- Use the existing log lines or a new test-only probe. Do not add runtime packages just for the test unless the test requires it and the image composition is reviewed.
- If you add a scenario, update the docs and the summary counts.
- If you change the manifest count, update the harness header and the three grep strings, plus the current-state docs.
- Run the full suite after the change. Keep the log under `build/logs/`.

## Known limits

This workflow proves the pixman/headless desktop, not the full product. The limits are:

- No ScreenCast positive test. Pixman has no `linux-dmabuf`. `xdg-desktop-portal-wlr` 0.9.0 needs it for its screencast path. Do not claim ScreenCast works headless.
- No locked-screen visual capture. `grim` is denied on the locked output. The idle check uses DEsk log lines.
- No real seat, keyboard, or mouse. The input check is an X11 XTest probe through Xwayland. It does not test the compositor seat keyboard path, Super+L, or unlock by physical input.
- No full login services. The test starts the compositor directly or through `desk-session` with a temporary runtime directory. It does not start GDM, logind, or a real seat.

See `meja-headless-limits` for when to escalate to a GL/DRM host or the spare-disk boot skill. See `docs/headless-testing.md` for the detailed check list and `AGENTS.md` for the repo rules.