# The oo7 Secret Service switch in Meja

This article records the oo7 switch in the Meja image: what changed, which switch attempts were tried, how each attempt was tested, and what works today. It is the current summary. The earlier design spike is `docs/spikes/oo7-replace-test.md`, the build history is `docs/buildlog.md` section 30 and section 31, and the decisions are `docs/decisions.md` D25. Terms such as DEsk, PAM, D-Bus, and keyring are defined here on first use.

## What the switch is

A Secret Service stores and retrieves passwords and tokens for applications. Meja shipped `gnome-keyring` (`GNOME` keyring) as its Secret Service. This switch replaces it with `oo7`, a Rust rewrite of the Secret Service. Four packages make the switch:

| Package | Role |
| --- | --- |
| `oo7-cli` | Command line client for the Secret Service. Used for tests and repair. |
| `oo7-daemon` | The Secret Service daemon. Owns the D-Bus name `org.freedesktop.secrets`. Ships `/usr/libexec/oo7-daemon-login` and a systemd user unit. |
| `oo7-portal` | The XDG Desktop Portal Secret backend. Owns `org.freedesktop.impl.portal.desktop.oo7`. |
| `pam_oo7` | A PAM module. PAM (Pluggable Authentication Modules) is the login authentication framework. The module passes the login password to the daemon so the keyring unlocks at login. |

The packages come from the pinned `utah-packages` copy, `0.7.0~beta^1.e91b98a-1.hum1.bfin`. The `oo7-cli --version` string says `0.7.0-alpha`.

## What changes in the image

- `packages/meja.toml` adds the four oo7 packages. `packages/base.toml` lists `gnome-keyring` and `gnome-keyring-pam` as excluded. The install step adds `pam_oo7` in the same transaction, so the removal is two packages and about 4 MiB, not the 141-package cascade that a bare removal causes.
- `scripts/oo7-configure` runs after the package transaction and fails the build if gnome-keyring is still installed, if an oo7 package is missing, or if the wiring is incomplete.
- The script installs the classic activation file `/usr/share/dbus-1/services/org.freedesktop.secrets.service` with `Exec=/usr/libexec/oo7-daemon`. It replaces the oo7-portal `/bin/false` plus `SystemdService` trampoline with `Exec=/usr/libexec/oo7-portal`, so the portal can start without a systemd user manager.
- The script installs `/etc/xdg/xdg-desktop-portal/desk-portals.conf` with `org.freedesktop.impl.portal.Secret=oo7-portal;`. The `/etc/xdg` copy wins over the desk package file in `/usr/share`.
- The script appends three PAM lines to `/etc/pam.d/greetd` and `/etc/pam.d/login` only: `auth optional pam_oo7.so`, `session optional pam_oo7.so auto_start`, and `password optional pam_oo7.so`. It does not edit `system-auth`, because `sudo` includes `system-auth` and must not receive the unlock payload.

The three PAM stacks do different jobs. The auth stack stashes the login password. The session stack unlocks the keyring. The password stack re-encrypts the keyrings when the user changes the login password.

## The switch attempts, in order

1. Install oo7 beside gnome-keyring. The install is a clean add, but both providers then claim the same D-Bus name. The spike proved that the first owner of the name wins and that the other implementation stays dormant. This is not shippable.
2. Remove gnome-keyring in the same transaction as the oo7 install. Done without `pam_oo7`, the removal cascades to 141 packages. With `pam_oo7` present first, the removal is two packages.
3. Wire the activation seam, the portal preference, and the PAM lines, then run the container checks and the headless suite. This passed and became the trial image `ef786a212a71`.
4. Boot the trial on a real kernel and real systemd. This proved the console login, wrong-password rejection, the Secret Service, the portal name, and migration. It also found that automatic unlock fails in the plain login sequence.
5. Try a bootc deployment to a spare disk. `bootc install to-disk` cannot re-read a loop partition table inside the container. `bootc install to-filesystem` from an OCI archive started the ostree import but ran out of host space. The spare disk was built directly from the image rootfs instead. This tests the same userspace but not the bootloader or an ostree deployment.
6. Add the password stack line, make the PAM wiring idempotent, rebuild, and re-boot. The new image is `8ce6ec9c096e`. The booted image carries all three PAM lines and the earlier results still hold. The unlock ordering defect did not change, because the fix does not touch the helper or the daemon.

## How it is tested, in layers

| Layer | What it proves |
| --- | --- |
| Static checks | The manifest contract is 231 packages with 0 unavailable. The parity matrix is 444 rows with 241 present, 141 gaps, and 1 P1 gap (`power-profiles-daemon`). |
| Container checks | The install diff is plus 4 and minus 2 packages. The activation files, the portal drop-in, and the PAM lines are present. gnome-keyring is absent. |
| Headless suite | The image boots and the DEsk session files are correct. 5 of 5 host checks and 4 of 4 scenarios pass. |
| Real boot | The image boots on a real kernel and systemd from a spare disk. The console login, PAM stack, Secret Service, portal name, systemd user unit, and keyring migration work. |

The headless suite is `./scripts/test-headless.sh`. Its limits are in `docs/headless-testing.md`. It does not test PAM, a real login, or a keyring.

## The real boot test

The host had no `/dev/kvm`, no QEMU, and no bootc. QEMU 8.2 was installed from the Ubuntu archive and runs with TCG (Tiny Code Generator, the software CPU emulator). The image kernel is `7.3.5-200.fc44.x86_64`, and it has ext4, `virtio_blk`, and `sd_mod` built in. A spare 14 GiB ext4 disk was built from the image rootfs:

    podman create --name meja-trial localhost/meja:test
    podman export meja-trial | sudo tar -x --numeric-owner -C /mnt/meja-trial

The disk also got a test account, a serial getty on `ttyS0`, and a gnome-keyring `login.keyring` fixture. It boots with the image kernel and no initramfs:

    qemu-system-x86_64 -machine q35 -cpu max -smp 2 -m 3072 \
      -kernel vmlinuz -append "root=/dev/vda rw console=ttyS0 selinux=0" \
      -drive file=meja-trial.raw,format=raw,if=virtio \
      -net none -display none -serial mon:stdio

The boot reached the login prompt in about 53 s under TCG. The only failed unit was `bootloader-update.service`, which is expected on a disk that is not a bootc deployment. The console logs are `build/logs/boot-console.log` and `build/logs/boot-console5.log`.

## What works

| Check | Result | Evidence |
| --- | --- | --- |
| Boot | systemd 261 runs as PID 1 and reaches the login prompt. | Boot console log. |
| Login | A correct password logs in on the console. | Audit `PAM:authentication grantors=pam_unix,pam_oo7 res=success`. |
| Wrong password | Rejected with `Login incorrect` and a new prompt. | Boot console log. |
| PAM stacks | `pam_oo7` runs in auth, session, and password on the real `login` stack and does not break it. | Audit `session_open` shows `pam_oo7`, and both PAM files carry three lines. |
| Secret Service | `oo7-cli store`, `lookup`, and `list` work with an explicit secret. | `secret = final-secret-value` on the booted image. |
| Portal | `oo7-portal` claims `org.freedesktop.impl.portal.desktop.oo7` on the session bus. | `busctl --user list` on the booted image. |
| User unit | The shipped `oo7-daemon.service` runs under `PrivateUsers=yes` and owns `org.freedesktop.secrets`. | `systemctl --user` on the booted image. |
| Migration | A gnome-keyring 50.0 `login.keyring` with one item migrates. | `Migrated v0 keyring 'login' (1 items)`, `rc=0`. |
| Wrong keyring secret | Rejected with `Incorrect secret or corrupted keyring data`. | Booted image, wrong fixture password. |
| Unlock with the helper first | The daemon logs `Secret delivered to daemon`, migrates, and the secret reads with no password. | Manual helper, then daemon, then `oo7-cli lookup`. |

## What does not work yet

### Automatic unlock in the plain login sequence

The unlock path works only when the `oo7-daemon-login` helper is listening before the daemon starts. In a plain login the order is wrong. On the TCG host the measured timeline was:

    pam_oo7 session hook            14:46:02.13  starts the helper, sends the secret
    oo7-daemon.service starts       14:46:03.39
    PAM listener on oo7-pam.sock    14:46:03.95
    legacy migration attempt        14:46:05.xx  fails, no secret

The daemon never receives the login secret, so the legacy keyring is not migrated and the collection stays locked. The helper exits at once with `No secret provided on stdin` when it has no secret on stdin, and the daemon looks for the helper at `$XDG_RUNTIME_DIR/oo7-daemon-login.sock`. This is an ordering and helper contract defect in oo7 0.7.0 beta, not a missing file or a manifest problem. Enabling `oo7-daemon.service` at session start does not close the gap, because the unit still starts after the PAM session hook. A fix belongs upstream, or in a session start order that puts the daemon before the PAM session hook. Until then, the PAM lines are inert but harmless.

The PAM module README also gives the socket as `$XDG_RUNTIME_DIR/oo7/pam.sock`. This build uses `$XDG_RUNTIME_DIR/oo7-pam.sock`, so trust the journal, not the README.

### greetd does not start

`/etc/systemd/system/display-manager.service` points at `/usr/lib/systemd/system/greetd.service`, and `systemctl is-enabled greetd` still says `disabled` on a real boot. The unit has no `WantedBy`, and nothing pulls `display-manager.service` into the boot transaction. The `greeter` account exists (uid 973), and `cage` and `gtkgreet` are installed. The U8c runbook says the account is missing; that statement is stale. Starting the greeter needs a wants link such as `graphical.target.wants/greetd.service`, or a `WantedBy` on the unit. The greeter also needs a GL (OpenGL) and DRM (Direct Rendering Manager) host.

### Not proven

- A graphical greetd login and first-user setup through the greeter.
- PAM unlock through the greetd stack. It shares the helper ordering defect.
- A GTK or Flatpak secret read through the portal Secret interface with a real application id.
- Password-change re-encryption. The password stack line is wired, and `passwd` works, but the keyring was not re-encrypted in the test because the daemon could not unlock it.
- A bootc-deployed disk, the bootloader, and a bootc update.
- A live rollback.

## Limits of this evidence

The real boot used a disk built with `podman export`, not a bootc install. The kernel and systemd are real, and the PAM, Secret Service, and portal code is the image code, but the bootloader and the ostree deployment are not exercised. The test host is a cloud virtual machine with two emulated CPUs, so the daemon start time is slower than on real hardware. The ordering defect is still real on this host, but the exact timings will differ elsewhere.

## Rollback

The rollback image is `localhost/meja:pre-oo7` (`3d721ee08215`). It is the image from before the switch. On a booted trial system the file-level rollback is: install `gnome-keyring` and `gnome-keyring-pam`, remove the four oo7 packages, restore the PAM files from a backup or run `authselect select local`, remove the two added service files and the `/etc/xdg` drop-in, and reboot. Keep a PAM backup before the first boot. The image tag is the reliable rollback; file-level rollback is error prone. The full runbook is in `docs/buildlog.md` section 30.

## Where the code is

- Manifest: `packages/meja.toml`, `packages/base.toml`.
- Build steps: `Containerfile`.
- Wiring: `scripts/oo7-configure`.
- Drop-ins: `packages/oo7-secrets.service`, `packages/oo7-portal.service`, `packages/desk-portals.conf`.
- Tests: `scripts/test-headless.sh`, `scripts/verify-rpm-contract.py`, `scripts/test-utah-parity.sh`.
- History: `docs/buildlog.md` sections 30 and 31, `docs/decisions.md` D25, `handoff.md`.
