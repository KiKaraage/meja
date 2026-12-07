# Headless suite map

This file is the coverage map for the Meja headless suite. It records every check the suite runs, what the check proves, what it approximates, and what is deliberately not implemented. `scripts/headless-suite-map.py` reads it, and the harness prints the map and the stub list.

The map is the contract between the tests and the docs. If a check is not in this file, it is not part of the suite. If an area is not a check, it is a stub with a reason, not a silent gap.

## Status values

| Status | Meaning |
| --- | --- |
| `active` | The harness runs the check on every pass, under pixman. A failure is a real regression. |
| `optional` | The harness runs the check when the environment can settle it. A skip prints the reason and is counted. A failure is still a real regression. |
| `stub` | The check is not implemented. The reason names the blocker and the workflow that can prove it. A stub is never a pass. |
| `gl-drm` | The check needs a GL/DRM host, a real seat, or a real boot. It is listed as a stub here and escalated from `meja-headless-limits`. |
| `infra` | The check needs test infrastructure that the suite does not have yet, not a different host. It is listed as a stub here. |

## Host checks (`scripts/test-headless.sh`)

These run on the host, before any container scenario. They prove the manifest, the parity matrix, and the image contents, not the desktop.

| Check | Status | Proves | Approximates | Notes |
| --- | --- | --- | --- | --- |
| `build-xwayland-client` | active | `tests/headless/bin/xwayland-input` builds from source with the host X11 and Xtst headers, or reuses a fresh binary | nothing; the probe is a test artifact | Falls back to the `meja-build` container, then fails with the install hint. |
| `manifest-contract` | active | `packages/base.toml` plus `packages/meja.toml` resolve to 250 contract packages, 0 documented unavailable | nothing; this is the manifest as written | Off-image check. |
| `install-contract` | active | the install list resolves to the same 250 packages and 0 unavailable | nothing | Off-image check. |
| `parity-matrix` | active | `docs/matrices/utah-parity.tsv` matches `scripts/utah-parity.py` (444 rows, 382 runtime, 241 present, 141 gaps, 1 P1) | the documented Utah non-GNOME contract, not a live Utah image | `scripts/test-utah-parity.sh`, fast and offline. |
| `image-verifier` | active | the image carries the recorded 250-package contract and the DEsk session, PAM, and portal files | the runtime image, not a booted system | Runs `/usr/local/libexec/meja-verify-rpm-contract` in the image. |
| `image-version` | active | `/usr/bin/desk --version` reports `DEsk v0.2.2 (BETA)` | nothing | Guards an accidental DEsk bump. |
| `image-facts` | active | the no-gdm login path, the oo7 PAM wiring, the portal drop-in, and the contract count, all from files and package queries | the login path as configured, not a login | `tests/headless/image-facts.sh` collects facts; `tests/headless/check-image-facts.py` judges them. 34 checks. |
| `suite-map` | active | `tests/headless/suite-map.toml` and this document agree with the harness, and every map check is implemented | nothing; this is the coverage bookkeeping | `scripts/headless-suite-map.py --check`. |

## Image facts (`tests/headless/check-image-facts.py`)

These are one group inside the `image-facts` host check. Each is a `CHECK` line with its own PASS or FAIL.

| Check | Status | Proves | Approximates |
| --- | --- | --- | --- |
| `image-no-gdm` | active | gdm is not installed | nothing; the removal as built |
| `image-no-gnome-keyring` | active | gnome-keyring and gnome-keyring-pam are not installed | nothing; the oo7 switch as built |
| `image-oo7-packages` | active | the four oo7 packages are installed | nothing |
| `greetd-enabled` | active | `systemctl is-enabled greetd` says enabled | the preset decision in the image, not a boot. The real boot applies the preset; a TCG boot verified it in `docs/buildlog.md` section 33. |
| `display-manager-greetd` | active | `display-manager.service` points at `greetd.service` | nothing |
| `greeter-command` | active | the greeter runs `cage -- gtkgreet --command desk-session` | greetd parses the command at start; the greeter does not render here |
| `greeter-user` | active | the greeter account is `greeter` | nothing |
| `binary-cage`, `binary-gtkgreet`, `binary-greetd` | active | the three greetd binaries exist | nothing |
| `session-file` | active | `desk.desktop` runs `desk-session` and names the DEsk desktop | the session entry a display manager would offer |
| `pam-greetd-auth`, `pam-greetd-session`, `pam-greetd-password` | active | `/etc/pam.d/greetd` has each pam_oo7 line once | the stack as configured, not a login |
| `pam-login-*` | active | `/etc/pam.d/login` has each pam_oo7 line once | the stack as configured, not a login |
| `pam-passwd-password` | active | `/etc/pam.d/passwd` has the pam_oo7 password line | the password stack as configured |
| `pam-system-auth-clean` | active | `system-auth` has no pam_oo7, so sudo cannot receive the unlock payload | nothing |
| `pam-desk-service` | active | `/etc/pam.d/desk` includes a password stack for the screen lock | nothing |
| `portal-secret-backend` | active | the `/etc/xdg` drop-in selects oo7-portal for Secret | the config, not a portal call |
| `portal-screencast-backend` | active | the drop-in selects wlr for ScreenCast | the config, not a screencast |
| `portal-dropin-wins` | active | the desk package file still names gnome-keyring, so the `/etc/xdg` copy must win | nothing |
| `portal-file-*` | active | `gtk.portal`, `oo7-portal.portal`, and `wlr.portal` are installed | nothing |
| `portal-secret-activation` | active | `org.freedesktop.secrets` activates oo7-daemon directly | the activation file, not an activation |
| `portal-oo7-activation` | active | the oo7 portal activates its real binary, not the `/bin/false` trampoline | nothing |
| `portal-no-stale-secret-file` | active | the gnome-keyring Secret portal file is gone | nothing |
| `portal-wlr-binary` | active | `/usr/libexec/xdg-desktop-portal-wlr` is installed | presence, not behavior |
| `contract-count` | active | the recorded contract has 250 packages | the image file, not the manifest |
| `desk-version` | active | the image desk reports `DEsk v0.2.2` | nothing |
| `secret-service-ready` | active | `dbus-run-session` and `secret-tool` are in the image | presence, not a round trip |
| `pam-probe-ready` | active | `libpam.so.0` loads through ctypes | presence, not an authentication |

## Scenarios (`tests/headless/scenario.sh`, `pam-secret.sh`, `portal.sh`)

Each scenario runs in its own container with `--network=none`, a temporary runtime directory, and a mounted shot directory.

### `boot`

| Check | Status | Proves | Approximates |
| --- | --- | --- | --- |
| `boot-exit` | active | `desk --headless --screenshot --exit-after-screenshot` exits 0 | the screenshot path of a real start |
| `boot-version` | active | the log has the DEsk version | nothing |
| `boot-pixman` | active | the pixman renderer line | the CPU path |
| `boot-first-frame` | active | the first frame is drawn | a frame, not a full desktop |
| `boot-start` | active | the first-start line | a new home directory |
| `boot-running` | active | `DEsk running on WAYLAND_DISPLAY=wayland-0` | the compositor is up |
| `boot-capture` | active | the screenshot capture line | nothing |
| `boot-screenshot` | active | the grim PNG is 1280x800 with many colors | the visible scene, not a specific layout |
| `boot-dump-log` | active | DEsk's own cairo dump line | nothing |
| `boot-dump` | active | the cairo dump PNG is 1280x800 with many colors | the scene as DEsk drew it |

### `interactive`

| Check | Status | Proves | Approximates |
| --- | --- | --- | --- |
| `interactive-start` | active | DEsk reports a running display with `DESK_SESSION=1` | the session environment, not the login wrapper |
| `xwayland-up` | active | Xwayland starts on `DISPLAY=:0` | Xwayland on a real seat |
| `input-probe` | active | an X11 XTest key reaches the client | X11 input, not the compositor seat keyboard |
| `xwayland-window` | active | DEsk logs the `XWAYLAND-OK` window | window management for an X11 client |
| `desktop-up` | active | the desk reaches `the desk is up` | the rendered desk |
| `clipboard-regular` | active | `wl-copy` and `wl-paste` round-trip a value | the Wayland clipboard |
| `clipboard-primary` | active | the primary selection round-trips | middle-click paste data |
| `clipboard-image` | active | an `image/png` round-trips byte for byte | the image clipboard and its size limit |
| `interactive-screenshot` | active | `grim` produces a valid PNG | the visible scene |

### `idle`

| Check | Status | Proves | Approximates |
| --- | --- | --- | --- |
| `idle-lock` | active | DEsk logs `lock: locked` after `DESK_IDLE_TEST_S` | the idle transition, not the lock screen |
| `idle-dark` | active | the idle dark line says the door locked first | the ordering of lock and dark |
| `idle-alive` | active | DEsk keeps running while locked | the compositor survives the lock |

### `session`

| Check | Status | Proves | Approximates |
| --- | --- | --- | --- |
| `session-start` | active | `desk-session` starts DEsk | the login wrapper, not a display manager |
| `session-autostart` | active | the freedesktop autostart probe runs | the autostart path |
| `session-autostart-log` | active | DEsk logs the autostart entry | nothing |
| `session-desktop` | active | the session exports `XDG_CURRENT_DESKTOP=DEsk` and `XDG_SESSION_TYPE=wayland` | the desktop identity the portal config keys on |
| `session-screenshot` | active | `grim` produces a valid PNG | the visible scene |

### `pam` (optional)

Runs `pam-secret.sh` with `tests/headless/fixtures/legacy-keyring` mounted at `/fixture`.

| Check | Status | Proves | Approximates |
| --- | --- | --- | --- |
| `pam-desk-*`, `pam-login-*`, `pam-greetd-*`, `pam-system-auth-*`, `pam-su-*` (`-right`) | optional | the `desk`, `login`, `greetd`, `system-auth`, and `su` stacks accept the right password for a real user | PAM authentication, not a session or a login |
| `pam-desk-*`, `pam-greetd-*`, `pam-system-auth-*`, `pam-su-*` (`-wrong`) | optional | the same stacks reject a wrong password | PAM rejection, not a lockout policy |
| `secret-bus` | optional | oo7-daemon owns `org.freedesktop.secrets` on a private session bus | the Secret Service D-Bus name, not a login unlock |
| `secret-roundtrip` | optional | `secret-tool store` and `lookup` round-trip a secret | the Secret Service API through a normal client |
| `secret-search` | optional | `secret-tool search` finds exactly one matching item | attribute search |
| `secret-migration` | optional | oo7 migrates a legacy gnome-keyring `login.keyring` and reads its item | the migration code path, with a real v0 fixture |
| `secret-migration-file` | optional | the migrated keyring is a `v1` file | the on-disk format |
| `secret-wrong-password` | optional | a wrong keyring password leaves the keyring locked | keyring decryption and rejection |
| `secret-wrong-reason` | optional | oo7 logs `Incorrect secret` for the wrong keyring password | the rejection reason |

The `pam` scenario is optional: it skips with a reason when `python3`, `secret-tool`, or `oo7-daemon` is missing, and it skips the migration checks when the fixture is not mounted.

### `portal` (optional)

Runs `portal.sh` with DEsk headless and a private session bus.

| Check | Status | Proves | Approximates |
| --- | --- | --- | --- |
| `portal-desk` | optional | DEsk creates a Wayland socket and a running display for the portal to talk to | the compositor under the portal, not a seat |
| `portal-bus` | optional | the private session bus and the portal run finish cleanly | a session bus, not a systemd user manager |
| `portal-secret-interface` | optional | `xdg-desktop-portal` exports `org.freedesktop.portal.Secret` | that a Secret backend was selected from the `/etc/xdg` drop-in |
| `portal-oo7-backend` | optional | `org.freedesktop.impl.portal.desktop.oo7` owns the backend name | the oo7 portal starts and claims its name |
| `portal-gtk-backend` | optional | the GTK fallback backend starts | a GTK backend on the headless seat |
| `portal-screencast-interface` | gl-drm | the portal exports ScreenCast and Screenshot | skipped on pixman: the wlr backend exits when it cannot initialize screencopy. See the stubs below. |

The `portal` scenario is optional: it skips with a reason when the portal, DEsk, or the D-Bus tools are missing.

## Stubs (not implemented, with a reason)

These are coverage gaps, not silent passes. Each names the blocker and the workflow that can settle it. `scripts/headless-suite-map.py` prints this list, and the harness prints it at the end of a run.

| Stub | Needs | Reason |
| --- | --- | --- |
| `screencast-positive` | gl-drm | A pixman renderer has no `linux-dmabuf`. `xdg-desktop-portal-wlr` 0.9.0 exits in `wlr_screencast_init` with `failed to initialize screencast` before it answers ScreenCast or Screenshot. A positive test needs a GL/DRM host with a session, PipeWire, and `xdg-desktop-portal`. See `docs/decisions.md` D16. |
| `locked-screen-capture` | gl-drm | `grim` is denied the locked output by design, and the lock film dump needs the medium graphics level, which pixman does not reach. The idle checks assert DEsk's lock and dark log lines instead. A picture needs a GL/DRM host or a real seat. |
| `lock-screen-unlock` | gl-drm | Unlocking needs a password typed into the lock screen. The headless container has no seat and no keyboard, and DEsk only honours `DESK_LOCK_PAM_DIR` for a non-session desk. The PAM scenario proves the `desk` stack accepts and rejects a password, but not the lock UI path. Needs a real seat or a spare-disk boot. |
| `real-seat-input` | gl-drm | The input check is an X11 XTest key through Xwayland. It does not exercise the compositor seat keyboard, the Super+L binding, a real keymap, or a physical pointer. Needs a GL/DRM host with a real seat. |
| `greeter-render` | gl-drm | `greetd` starts `cage` and `gtkgreet`, which need GL and DRM. The image facts prove the configuration and the binaries, not that the greeter draws. A TCG spare-disk boot rendered it (`docs/buildlog.md` section 33); a headless container cannot. |
| `graphical-login` | gl-drm | A graphical greetd login, a DEsk session started by greetd, and first-user setup need a real boot. `meja-spare-disk-boot` covers console login, PAM, and oo7; the graphical path is still owed. |
| `pam-unlock-at-login` | gl-drm | The PAM session hook, the oo7 helper ordering, and the keyring unlock at login need a real login sequence. The PAM scenario calls PAM directly, so it proves the stacks but not the session order. Covered on a real boot in `docs/buildlog.md` section 32. |
| `password-change-reencrypt` | gl-drm | `passwd` and the pam_oo7 password stack need a real login and a real keyring. The image facts prove the wiring; the PAM scenario does not run `chauthtok`. Covered on a real boot in `docs/buildlog.md` section 32. |
| `portal-secret-app-id` | gl-drm | A Secret read through `org.freedesktop.portal.Secret` with a sandboxed application id needs a Flatpak app, a real portal call, and a login keyring. The portal scenario proves the interface and the backend name only. |
| `portal-screenshot-request` | gl-drm | A real `org.freedesktop.portal.Screenshot` request needs a working wlr backend and a session. The pixman container cannot initialize the backend. |
| `flatpak-app` | gl-drm | Running a real Flatpak app, its portal permissions, and its secret store needs a booted session and a Flathub remote. Not part of this image's test scope yet. |
| `bootc-deployed-disk` | gl-drm | `bootc install` and an ostree deployment need a real disk and a bootloader. The spare-disk boot builds a rootfs with `podman export`, which is not a bootc deployment. |
| `live-rollback` | gl-drm | A live rollback needs a deployed bootc system with two deployments. |
| `ibus-input` | gl-drm | IBus input needs a real keyboard and a GL/DRM host. The suite does not test input methods. |
| `x11-clipboard-bridge` | infra | A temporary probe measured the bridge working under pixman in both directions: an X11 client read a `wl-copy` value as `UTF8_STRING` and `STRING`, and `wl-paste` read a value owned by an X11 client. The suite has no permanent check. Adding one needs an X11 probe that creates a requestor window, waits for `Xwayland is up`, and starts DEsk without `WAYLAND_DISPLAY` or `DISPLAY` in its environment. No GL/DRM host is needed. |
| `screenshot-diff` | gl-drm | A pixel diff between two frames needs a stable scene and a GL renderer. The clock and the rendered room make a pixman diff flaky. The PNG checks assert size and color variety instead. |

## How to run

- `./scripts/test-headless.sh` runs every active host check and the four required scenarios, then the two optional scenarios.
- `./scripts/test-headless.sh --map` prints this map and the stub list, then exits.
- `./scripts/test-headless.sh --list` prints one line per check with its status.
- `./scripts/test-headless.sh --only pam` runs the host checks and the named scenario.
- `./scripts/test-headless.sh --no-optional` skips the optional scenarios.
- `python3 scripts/headless-suite-map.py --check` verifies this file against the harness. It fails when a check in the harness is missing from the map, or a map check is not implemented.

## Boundaries

A pixman/headless pass proves the containerized DEsk desktop, the image's files, and the PAM and Secret Service code paths that do not need a seat. It does not prove ScreenCast, a locked-screen picture, real-seat input, a graphical greeter login, a login-time keyring unlock, a password-change re-encryption, a portal app-id secret read, a bootc deployment, or a live rollback. Those are the stubs above. See `docs/headless-testing.md` and `.agents/skills/meja-headless-limits/SKILL.md`.
