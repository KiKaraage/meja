---
name: meja-oo7-replace
description: Use when rebuilding, configuring, booting, or rolling back the oo7 Secret Service replacement in Meja. Covers the manifest order, the greetd preset fix, the pam_oo7 detach rebuild, the unlock ordering, migration, password change, and rollback.
---

# Meja oo7 replace workflow

Use this skill for work on the oo7 Secret Service replacement in Meja. It records the state that is on `main` and the image `505185388c8a`, and the steps that produced it.

Terms such as PAM, Secret Service, oo7, pam_oo7, oo7-daemon-login, greetd, and bootc are defined in `docs/glossary.md`.

## When to use

- Changing `packages/meja.toml`, `packaging/pam_oo7.spec`, `packaging/greetd.spec`, `scripts/oo7-configure`, or the Containerfile oo7 and greetd wiring.
- Rebuilding the Meja packages OCI or `meja:test` after an oo7 or PAM change.
- Running a spare-disk boot to test login, unlock, migration, password change, or rollback.
- Deciding whether a reported unlock failure is a PAM order problem, a daemon timing problem, or an upstream daemon limit.

## Current state

- `main` has the oo7 replace and the greetd preset fix. The image is `localhost/meja:test` at `505185388c8a`.
- The image has the four oo7 packages and no gnome-keyring or gnome-keyring-pam. The contract is 231 packages, 0 unavailable.
- `localhost/meja:pre-oo7` at `3d721ee08215` is the rollback image. Keep this tag.
- The headless suite passes 5/5 host checks and 4/4 scenarios. Log: `build/logs/headless-final.log`.
- A spare-disk boot proved console login, wrong-password rejection, automatic unlock, migration, and password-change re-encryption. It also proved that greetd starts and gtkgreet renders (`build/logs/greeter-e2e.png`).
- Not proven: a human graphical login, first-user setup, a portal app-id read, a bootc-deployed disk, and live rollback. Do not claim these.

## Manifest order and the D-Bus race

The Secret Service bus name is first-owner-wins. gnome-keyring and oo7-daemon cannot both own it. This is a replace, not an add.

1. Install `pam_oo7` first. It is a small package. This makes the later removal of gnome-keyring a two-package transaction of gnome-keyring and gnome-keyring-pam, about 4 MiB, instead of a large removal.
2. Remove gnome-keyring and gnome-keyring-pam. Disable their autostart and units.
3. Install `oo7-daemon`, `oo7-cli`, and `oo7-portal`. Keep the factory builds for daemon, CLI, and portal at `-1.hum1.bfin`.
4. Rebuild only `pam_oo7` locally from the pinned commit with the detach patch. See below.

The important files are `packages/meja.toml`, `scripts/install-packages.py`, `scripts/oo7-configure`, and `packaging/pam_oo7.spec`.

## The greetd preset fix

An image build has no running systemd. `systemctl enable greetd.service` in the build only writes `/etc/systemd/system/display-manager.service`. On first boot, PID 1 runs the preset pass. `99-default-disable.preset` disables every unit that no earlier preset enables, so the alias is removed and greetd stays off. cups and bluetooth lost their enablement the same way.

The fix is `packages/meja.preset`, installed as `/usr/lib/systemd/system-preset/50-meja.preset`. It enables `greetd.service`, `cups.service`, and `bluetooth.service`. The number must sort before `90-default.preset` and `99-default-disable.preset`, because the first match wins.

`Containerfile` now uses `systemctl preset` instead of `systemctl enable`, and the build fails unless the display-manager alias resolves to greetd, greetd is enabled, and the greeter command is correct. This is decision D28. The other greetd defect was cage 0.2.0 argument parsing: `cage gtkgreet --command desk-session` stopped at getopt. The config now writes `command = "cage -- gtkgreet --command desk-session"`.

## The pam_oo7 detach rebuild

The pinned `pam_oo7` from oo7 `0.7.0~beta^1.e91b98a` starts `oo7-daemon-login` inside login's session with the console as its controlling terminal. When login hands the terminal to the user's shell, the hangup sends SIGHUP and the helper dies before `oo7-daemon` can collect the secret.

Upstream commit `e55a1b1` fixes this by calling `setsid()` and ignoring SIGHUP in the forked child before `execve`. That commit is after the pinned commit, so Meja rebuilds only the PAM module from the pinned source with `packaging/pam_oo7-detach-login-helper.patch`.

- `packaging/pam_oo7.spec` builds `pam_oo7-0.7.0~beta^1.e91b98a-100.hum1`. Release 100 makes `meja-local` win over the factory copy.
- `packaging/build.sh` fetches the GitHub archive with its SHA-256 and vendors the workspace crates in `%prep`.
- The daemon, CLI, and portal stay at the factory build. The socket protocol did not change.

This is decision D29. A measured plain console login after the rebuild: helper starts at 19:07:33, daemon logs `Connected to login helper` at 19:07:34.753, `Received login secret from helper` at 19:07:34.763, and `Unlocked keyring 'login'` at 19:07:37.2. No manual helper start.

## PAM wiring and unlock ordering

`scripts/oo7-configure` adds `password optional pam_oo7.so` to `/etc/pam.d/passwd`. The login and greetd stacks carry three `pam_oo7` lines each: auth, session, and the password line. The module is never added to `system-auth`, because sudo includes that stack and would receive the login password.

The daemon must also start at session start. The RPM postinstall cannot enable a user unit without a user manager, so `Containerfile` runs `systemctl --global enable oo7-daemon.service` and the build checks the user wants link. Without this, the daemon starts only on the first D-Bus client request and loses the PAM secret.

Order on a plain login:

1. PAM auth collects the password and `pam_oo7` starts the detached helper.
2. The session hook writes the secret to `$XDG_RUNTIME_DIR/oo7-pam.sock`.
3. `oo7-daemon` starts from the user unit and connects to the helper.
4. The daemon unlocks the login keyring.

A password change goes through `passwd`, which reads only `/etc/pam.d/passwd`. That is why the `passwd` line is required. The measured boot changed the password, the daemon logged `Successfully changed password for collection: /org/freedesktop/secrets/collection/login`, and a reboot with the new password unlocked the migrated keyring. The old password returned nothing.

One upstream limit remains. When more than one keyring exists and a keyring is locked with a secret the module was not given, the daemon skips it with `Failed to unlock collection ... with old password`. Re-encrypting every keyring needs the daemon to try the old secret per keyring, which the pinned build does only when the keyring is locked and the old secret matches.

## Migration

The pinned daemon migrates a legacy gnome-keyring `login.keyring` fixture. On the clean boot, `oo7-cli store`, `lookup`, and `list` worked with an explicit secret, and the migrated item read back with the login secret. With no password and only `DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus`, `oo7-cli lookup meja.migrate.test=1` returned the migrated secret and `locked = false`.

Keep the migration fixture and its log under `build/`. Do not commit it.

## Verification after a change

Run these after any oo7, PAM, greetd, or packages change:

```sh
python3 scripts/verify-rpm-contract.py --check packages/base.toml packages/meja.toml
python3 scripts/install-packages.py --check packages/base.toml packages/meja.toml
./scripts/test-utah-parity.sh
./scripts/test-headless.sh
```

The contract must report 231 packages and 0 unavailable. The headless suite must pass 5/5 host checks and 4/4 scenarios. Use tmux for the headless suite and keep the log under `build/logs/`.

For PAM and login facts, use `meja-spare-disk-boot`. A container cannot prove a real login, a systemd user manager, or an automatic unlock in the plain login sequence.

## Build and rollback

A rebuild follows `AGENTS.md`:

```sh
# inside the meja-build container
packaging/build.sh

podman build -t meja-packages:latest -f packaging/meja-packages.Containerfile .
podman build -t meja:test .
```

Use a named tmux session and a log under `build/logs/` for all three commands.

Rollback uses the kept tag. Do not retag or delete it:

```sh
podman tag localhost/meja:pre-oo7 localhost/meja:rollback-test
```

A live rollback to a bootc-deployed disk has not been run. Do not claim it. The pre-oo7 image is kept for rollback only.

## Failure playbook

- Greetd not enabled after boot: check `/usr/lib/systemd/system-preset/50-meja.preset`. It must sort before `90-default.preset` and `99-default-disable.preset`, and must enable `greetd.service`.
- Greeter stops before the screen: check for `--` after `cage`. cage 0.2.0 needs `cage -- gtkgreet --command desk-session`.
- Unlock fails after login: check that the helper survives the terminal hangup (`setsid` and `SIGHUP` patch), that `oo7-daemon.service` is enabled globally, and that the PAM socket is at `$XDG_RUNTIME_DIR/oo7-pam.sock`.
- Password change does not re-encrypt: check `/etc/pam.d/passwd` for `password optional pam_oo7.so`. Do not add the module to `system-auth`.
- Secret Service name conflict: check that gnome-keyring and gnome-keyring-pam are absent. The name is first-owner-wins.
- Portal app-id read fails: this is an owed test. Do not infer it from `oo7-cli` results.

See `docs/oo7-switch.md`, `docs/decisions.md` D28 and D29, `docs/buildlog.md` sections 31 and 32, `docs/spikes/oo7-replace-test.md`, and `handoff.md` for the full record.
