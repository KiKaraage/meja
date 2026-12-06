# oo7 replace spike: install, name race, portal, PAM, and the replace plan

Status: committed test record. The spike changed no tracked file. All work ran in throwaway containers (`podman run --rm`) from `localhost/meja:test`. The raw output and scripts are in `build/logs/` (gitignored).

Image under test: `localhost/meja:test`, `podman images` ID `ba5972796c1a`, config digest `3d721ee08215b00024fb3336b7ce453d283d96a45835202991c6d3d1e6742de1`. It ships `gnome-keyring-50.0-1.hum1.bfin` and `gnome-keyring-pam-50.0-1.hum1.bfin`.

oo7 packages come from the pinned utah-packages copy inside the image at `/etc/utah-packages/result/`: `oo7-cli`, `oo7-daemon`, `oo7-portal`, `pam_oo7`, all `0.7.0~beta^1.e91b98a-1.hum1.bfin`. The `ooo7-cli --version` string says `0.7.0-alpha`.

## 1. Install result

`dnf -y install oo7-cli oo7-daemon oo7-portal pam_oo7 <local rpms>` returned 0 and printed exactly:

    Installing: 4 packages
    Total size of inbound packages is 5 MiB. Need to download 0 B.
    After this operation, 19 MiB extra will be used (install 19 MiB, remove 0 B).
    Warning: skipped OpenPGP checks for 4 packages from repository: @commandline
    Complete!

There was no `Removing:` line, no `Replacing:` line, no file conflict, and no obsolete. `rpm -qa` after the install lists all six packages: the two gnome-keyring ones and the four oo7 ones. So the RPM layer is a clean add-on. The conflict is elsewhere.

File ownership, confirmed with `rpm -ql`:

| Package | Files that matter |
| --- | --- |
| `gnome-keyring` | `/usr/share/dbus-1/services/org.freedesktop.secrets.service`, `/usr/share/dbus-1/services/org.freedesktop.impl.portal.Secret.service`, `/usr/share/dbus-1/services/org.gnome.keyring.service`, `/usr/lib/systemd/user/gnome-keyring-daemon.service`, `/usr/lib/systemd/user/gnome-keyring-daemon.socket`, `/etc/xdg/autostart/gnome-keyring-{secrets,ssh,pkcs11}.desktop`, `/usr/share/xdg-desktop-portal/portals/gnome-keyring.portal`, `/usr/bin/gnome-keyring-daemon`, `/usr/lib64/pkcs11/gnome-keyring-pkcs11.so`, `/usr/share/p11-kit/modules/gnome-keyring.module` |
| `gnome-keyring-pam` | `/usr/lib64/security/pam_gnome_keyring.so` only |
| `oo7-daemon` | `/usr/libexec/oo7-daemon`, `/usr/libexec/oo7-daemon-login`, `/usr/lib/systemd/user/oo7-daemon.service`, `/usr/lib/systemd/user/dbus-org.freedesktop.secrets.service -> oo7-daemon.service` |
| `oo7-portal` | `/usr/libexec/oo7-portal`, `/usr/lib/systemd/user/oo7-portal.service`, `/usr/lib/systemd/user/dbus-org.freedesktop.impl.portal.desktop.oo7.service`, `/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.oo7.service`, `/usr/share/xdg-desktop-portal/portals/oo7-portal.portal` |
| `pam_oo7` | `/usr/lib64/security/pam_oo7.so` only. No PAM config, no tmpfiles.d. |
| `oo7-cli` | `/usr/bin/oo7-cli` and docs |

The two important asymmetries: oo7-daemon ships no classic `/usr/share/dbus-1/services/org.freedesktop.secrets.service`, and `oo7-daemon.service` has `BusName=org.freedesktop.secrets`, `Type=dbus`, `PrivateUsers=yes`, `ImportCredential=oo7.keyring-encryption-password`. `oo7-portal`'s classic service file is a trampoline: `Exec=/bin/false` plus `SystemdService=dbus-org.freedesktop.impl.portal.desktop.oo7.service`.

## 2. D-Bus name race, both orders

As root neither daemon starts in an unprivileged container, so the race was run as a normal user (uid 1000). Root fails with capability errors that are container artifacts, not oo7 bugs: `gnome-keyring-daemon: error dropping process capabilities - -5, aborting` and `oo7-daemon: Capability error Operation not permitted (os error 1)`.

Order A, gnome-keyring started first, then oo7-daemon. gnome-keyring owns `org.freedesktop.secrets` and keeps it. oo7-daemon starts its PAM listener, creates `~/.local/share/keyrings/default.keyring`, then loses:

    ERROR oo7_daemon: There is an instance already running. Run with --replace to replace it.
    ERROR oo7_daemon: Zbus error name already taken on the bus
    Error: Zbus(NameTaken)

Exit status 1. The name owner stays the gnome-keyring connection. Note the side effect: a losing oo7-daemon still writes the keyring directory and the `/run/user/1000/oo7-pam.sock` socket before it gives up.

Order B, oo7-daemon started first, then gnome-keyring. oo7 keeps `org.freedesktop.secrets`. gnome-keyring prints `another secret service is running`, does not take the name, and does not exit: it stayed alive until the 10 s timeout killed it. It is a live daemon with no name.

Order C, no daemon started and a client asks for `org.freedesktop.secrets` on a plain session bus. The classic service file wins: dbus-daemon activates `/usr/bin/gnome-keyring-daemon`, never oo7-daemon, even with all four oo7 packages installed. So while gnome-keyring is installed, plain D-Bus activation always picks gnome-keyring, and oo7 only owns the name if something starts it first (its systemd user unit, or a manual start).

## 3. Portal tests

The image has a portal preference file that the earlier U5a spike predates: `/usr/share/xdg-desktop-portal/desk-portals.conf`, owned by `desk-0.2.2-100.hum1.x86_64`:

    [preferred]
    default=wlr;gtk;
    org.freedesktop.impl.portal.Screenshot=wlr
    org.freedesktop.impl.portal.ScreenCast=wlr
    org.freedesktop.impl.portal.Secret=gnome-keyring;kwallet
    org.freedesktop.impl.portal.Inhibit=none

This changes the analysis. `UseIn=gnome` on `gnome-keyring.portal` and on `oo7-portal.portal` is only a deprecated fallback. When a `-portals.conf` matches the desktop, the config decides and `UseIn` is not consulted. Tests:

- Stock config, gnome-keyring running: the portal logs `Found 'gnome-keyring' in configuration for org.freedesktop.impl.portal.Secret`, `Using gnome-keyring.portal ... (interface specific config)`, `Providing portal org.freedesktop.portal.Secret`. A real `RetrieveSecret` call reached gnome-keyring (it went looking for the `login` keyring) and then hung waiting for an unlock prompt, which a headless container cannot show.
- Stock config, oo7 owning the name, oo7-portal installed: the portal still selects `gnome-keyring.portal`, whose `DBusName=org.freedesktop.secrets` now resolves to oo7-daemon. oo7-daemon does not implement `org.freedesktop.impl.portal.Secret` at `/org/freedesktop/portal/desktop` and answers `UnknownObject`. The client gets `Response code=2` (error) and no secret. This is the split-brain breakage, proven.
- Config `Secret=oo7-portal`, oo7-portal running: the portal selects `oo7-portal.portal`, the frontend is exported, the call reaches oo7-portal, and oo7-portal fails with `Could not retrieve secret Portal error: org.freedesktop.portal.Error.InvalidArgument: A valid App ID is required`. Host app ids come from `sd_pid_get_user_unit`, so they need a systemd user scope named `app-...scope` plus a matching desktop file. A container has no systemd user manager, so the app id is empty. Whether a real DEsk app gets an app id is a VM test.
- Config `Secret=oo7-portal`, oo7-portal not running: `Failed to create secret proxy: Error calling StartServiceByName for org.freedesktop.impl.portal.desktop.oo7: Process ... exited with status 1`, because that service file is `Exec=/bin/false` plus `SystemdService=`, and there is no systemd user manager. The Secret interface is then not exported at all.
- Neither `xdg-desktop-portal-gnome` nor `xdg-desktop-portal-gtk` provides the Secret interface. `gnome.portal` and `gtk.portal` list no Secret. `gnome-keyring.portal` is the only Secret backend today, and the desk package's config file hard-codes it.

Seam proven: an `/etc/xdg/xdg-desktop-portal/desk-portals.conf` with `org.freedesktop.impl.portal.Secret=oo7-portal` wins over the `/usr/share` file and makes the portal log `Using oo7-portal.portal for org.freedesktop.impl.portal.Secret (interface specific config)`. A drop-in in `/etc/xdg` is the clean override, because the desk package owns the `/usr/share` file and the portal reads the first matching config per directory.

Harness note: setting `XDG_DESKTOP_PORTAL_DIR` hides `desk-portals.conf`, because xdg-desktop-portal uses that variable for the config directory too and returns early. My first matrix run was wrong for that reason. All results above are from runs without it.

`xdg-desktop-portal` 1.22.1 was used. `gdbus` cannot marshal the `h` (UnixFD) argument of `RetrieveSecret`, so the client was a small PyGObject script (`build/logs/oo7-secret-client.py`).

## 4. PAM tests

A container has no pamtester, no compiler, and no PAM headers, so the harness is a ctypes client (`build/logs/pam-client.py`) that calls `pam_start`, `pam_authenticate`, `pam_acct_mgmt`, `pam_open_session`, and `pam_close_session` against throwaway stacks, plus a fake socket listener.

What pam_oo7 writes. The module writes one frame to the target user's socket: a 4-byte little-endian length, then a GVariant struct `(u8 operation, string username, byte[] old_secret, byte[] new_secret)`. Observed bytes for username `spike`, password `correcthorse`: operation 0 (Unlock), username, the typed password in the new-secret field, empty old secret. It sends the typed password even when pam_unix already rejected it, because `pam_sm_authenticate` only stashes and always returns success.

Socket rules, from the observed behaviour and the 0.7.0 source. The module forks, drops supplementary groups, and `setuid`/`setgid`s to the target user before connecting. It validates the socket: it must not be a symlink, must be a socket, and must be owned by the target uid. My first fake socket was owned by root and was rejected with `socket owned by UID 0 but expected 1000`. So a third party cannot plant a socket, and the module will only talk to the user's own daemon.

No daemon, `auto_start` in the session stack: the module spawns `/usr/libexec/oo7-daemon-login`, which listens on `/run/user/1000/oo7-daemon-login.sock`, and it logs `Timed out after 120s, no daemon connected` and exits when nothing connects. No daemon, no `auto_start`: the module logs an error and still returns `PAM_SUCCESS`.

`pam_oo7` never fails the session. With `required pam_oo7.so` in both auth and session and no daemon, `pam_authenticate` and `pam_open_session` both returned 0. With `optional`, correct password returned 0 and wrong password returned 7 from pam_unix, as it should. So the module cannot cause a lockout by returning failure; it can only fail to unlock.

Real daemon, PAM unlock path: with a session bus owned by the user, oo7-daemon running, and a PAM session with the correct login password, the daemon logged `Accepted PAM connection from same user (UID 1000, PID ...)`, `Received unlock request for user: spike`, `Received secret of length 12 bytes`, `Attempting to unlock collection: /org/freedesktop/secrets/collection/login`, `Collection ... is unlocked`, `Successfully unlocked collections for user: spike`. The delivery and the unlock call are proven end to end without a login seat.

What this did not prove: I could not lock the oo7 collection (`oo7-cli -s correcthorse lock` returns `Error: Keyring file doesn't support locking`), so the collection was already unlocked and the wrong-password run produced no unlock attempt at all. The rejection of a wrong keyring password is therefore not proven. I also could not create a real gnome-keyring login keyring to migrate, because `gnome-keyring-daemon --start` is incompatible with `--unlock` and the prompter dies headless (`Process org.gnome.keyring.SystemPrompter exited with status 1`).

Missing service guard, demonstrated: with `pam_oo7.so` added to `system-auth`, both the `login` service and the `sudo` service sent the same unlock payload to the user's socket, each from a forked child running as uid 1000. `su` short-circuited on `pam_rootok` because the test ran as root, and `desk` did not send in this harness for a reason I did not isolate. The finding stands: `pam_oo7` has no service guard and accepts no `only_if` style argument, so a rule in `system-auth` also runs for `sudo`, and `sudo -i` with the target user's password unlocks that user's keyring. That is a policy choice, not a lockout, but it must be decided on purpose.

Password change: `pam_sm_chauthtok` sends old and new secrets on `PAM_UPDATE_AUTHTOK` and returns `PAM_IGNORE` in `PAM_PRELIM_CHECK`. It reads `PAM_OLDAUTHTOK` and `PAM_AUTHTOK`, so it needs a stack that sets both. I did not run a real `passwd` flow.

## 5. Replace plan

Prerequisite finding: the packaging path exists. `gdm` requires `(pam_oo7 or gnome-keyring-pam)`, so installing `pam_oo7` first satisfies it. Then `dnf remove gnome-keyring` removes exactly two packages, `gnome-keyring` and `gnome-keyring-pam`, 4 MiB, with no gdm and no gnome-session cascade. Without `pam_oo7` installed, the same removal cascades to 141 packages (479 MiB) because `gnome-keyring-pam` requires `gnome-keyring` exactly and gdm then has no alternative. Order matters.

1. Install `pam_oo7` and `oo7-daemon` and `oo7-portal` first, in one transaction with `gnome-keyring` still present. Record the transaction id for rollback.
2. Remove `gnome-keyring`. This takes `/usr/share/dbus-1/services/org.freedesktop.secrets.service`, `org.freedesktop.impl.portal.Secret.service`, `org.gnome.keyring.service`, the two gnome-keyring user units, the three autostart entries, `gnome-keyring.portal`, the p11-kit module, and the PKCS#11 library. Keep `gnome-keyring-pam` if gdm is kept and `pam_oo7` is not accepted as the alternative for some reason; otherwise it goes with the daemon.
3. Replace the PAM references. `/etc/pam.d/passwd`, `/etc/pam.d/newusers`, and `/etc/pam.d/chpasswd` each carry `-password optional pam_gnome_keyring.so use_authtok`. Change each to `-password optional pam_oo7.so use_authtok`. The files are owned by `shadow-utils`, so this needs a Meja-owned `%post` or a patched spec, not a manual edit that an update will erase. `pam_oo7` ignores unknown arguments, so `use_authtok` is inert but keeps the intent.
4. Add the unlock wiring. Put `auth optional pam_oo7.so` and `session optional pam_oo7.so auto_start` in the login path, not unconditionally in `system-auth` if `sudo` must not unlock. `authselect` has no oo7 feature, so either add a custom authselect profile with those lines or ship a PAM include that only `login` and `desk` pull in. Do not edit `/etc/pam.d/system-auth` directly: authselect regenerates it from profile `local` with `with-silent-lastlog` and `with-mdns4`.
5. Ship the activation seam. After removing gnome-keyring there is no classic activation file: `secret-tool` and `oo7-cli` both fail with `The name org.freedesktop.secrets was not provided by any .service files`. Either ship `/usr/share/dbus-1/services/org.freedesktop.secrets.service` with `Exec=/usr/libexec/oo7-daemon` (proven: dbus-daemon then activates oo7-daemon on demand and the clients connect), or rely on a systemd user manager activating `dbus-org.freedesktop.secrets.service`. Ship the file: it makes a plain session bus behave like today's image, and it makes container tests real.
6. Do the same for the portal if the session may lack a systemd user manager: replace `/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.oo7.service` with a real `Exec=/usr/libexec/oo7-portal`, or accept that the Secret portal only works under systemd. `oo7-daemon-login` also needs the daemon to be reachable at login for the `auto_start` path to be useful.
7. Move the portal preference. Ship `/etc/xdg/xdg-desktop-portal/desk-portals.conf` with the same keys as the desk package's file but `org.freedesktop.impl.portal.Secret=oo7-portal;`. The `/etc/xdg` copy wins over `/usr/share`, proven. Do not rely on `UseIn=gnome`, which is only a fallback. Keep `default=wlr;gtk;`, `Screenshot=wlr`, and `ScreenCast=wlr`. Do not use `gnome` as the desktop name.
8. Decide the app-id question. `oo7-portal` refuses `RetrieveSecret` when the caller has no app id, so Flatpak and portal secret retrieval needs apps launched in systemd `app-*.scope` with a matching desktop file. gnome-keyring accepted an empty app id.
9. Migration. oo7-daemon scans `~/.local/share/keyrings` for v0 keyrings and logs `Found v0 keyring: login`, `Discovered 1 keyring(s), 0 pending migration(s)` when a `login.keyring` exists. With an empty directory it creates `default.keyring` in the gnome-keyring v0 format (magic `GnomeKeyring`) and names the collection Login with alias default. The two file names differ, so a mixed deployment can leave two files. Back up `~/.local/share/keyrings` before the first boot of the new image, and run `oo7-cli migrate` or `oo7-cli repair` if the discovery count is wrong.
10. Verify in order: name owner, secret write, secret read, PAM unlock, portal RetrieveSecret, then the GNOME-session alternative (gdm still installed) if that session is still supported.

Rollback:

    dnf install -y gnome-keyring gnome-keyring-pam        # restores service files, units, autostart, portal file
    dnf remove -y oo7-daemon oo7-portal pam_oo7 oo7-cli
    dnf history undo <transaction id from step 1>
    rm -f /usr/share/dbus-1/services/org.freedesktop.secrets.service      # the seam from step 5
    rm -f /etc/xdg/xdg-desktop-portal/desk-portals.conf                   # the drop-in from step 7
    authselect select -f local with-silent-lastlog with-mdns4             # regenerate PAM stacks
    sed -i 's/pam_oo7\.so/pam_gnome_keyring.so/' /etc/pam.d/passwd /etc/pam.d/newusers /etc/pam.d/chpasswd

Then verify `busctl --user list | grep org.freedesktop.secrets`, `secret-tool store` and `secret-tool lookup`, a fresh login, `sudo -i`, `sudo -u <user>`, and the screen lock. Keep the previous image tag as the primary rollback target; `dnf history undo` does not restore hand-edited PAM files.

## 6. Blockers

Hard blocker, packaging order: installing the oo7 packages after removing gnome-keyring, or removing gnome-keyring before `pam_oo7` is installed, removes 141 packages. The fix is order, not patching.

Hard blocker, activation: oo7 ships no classic `org.freedesktop.secrets.service`, so with no systemd user manager nothing activates the Secret Service. Proven failure text: `The name org.freedesktop.secrets was not provided by any .service files`. The image runs greetd with `cage gtkgreet --command desk-session`, and `system-auth` contains `-session optional pam_systemd.so`, so a real boot with logind should have a systemd user manager and the `dbus-org` alias should work. That must be proven on a real boot; it cannot be proven in a container.

Hard blocker, portal activation: `oo7-portal`'s classic service file is `Exec=/bin/false` plus `SystemdService=`, so without systemd the Secret portal cannot be activated at all.

Behavioural blocker, app id: `oo7-portal` requires a valid app id. No app id means `InvalidArgument: A valid App ID is required`, where gnome-keyring accepted the call.

Unproven, migration: I could not lock an oo7 collection (`Keyring file doesn't support locking`) and could not create a gnome-keyring login keyring headless, so the wrong-password rejection, the encrypted-unlock proof, and the real migration of gnome-keyring items into oo7 remain unproven.

Unproven, one keyring: if both daemons are ever installed and something starts gnome-keyring first, gnome-keyring wins activation and oo7 exits with `Zbus(NameTaken)`. A losing oo7-daemon still writes `default.keyring` and `oo7-pam.sock` before it exits.

Container limits, stated precisely: no systemd user manager, no logind seat, no real login keyring, no flatpak app id, and root cannot run either daemon (capability drop). The portal tests used the real DEsk headless Wayland session (`desk --headless`, pixman), so the display was present; the unlock prompt still could not be satisfied.

## 7. Test matrix for the spare image or VM

| Test | Container testable | What the container showed | What the VM must show |
| --- | --- | --- | --- |
| Boot with the replace | No | Not booted. `desk --headless` boots and screenshots with gnome-keyring removed. | Boots, greetd login works, one owner for `org.freedesktop.secrets`, no `Zbus(NameTaken)` in the journal. |
| First-user setup, password set, first login | No | pam_oo7 delivery and daemon unlock logged, but no real login keyring and no PAM unlock proof. | First login creates a keyring, the PAM password unlocks it, a second login reuses it, `~/.local/share/keyrings` has one file. |
| `sudo -i` | Partly | The sudo service ran pam_oo7 when it was in `system-auth` and sent the target user's password. | Sudo works with and without the daemon. Decide whether sudo may unlock the keyring. |
| `sudo -u <user>` | Partly | Same payload path. | Works, no lockout, no unexpected keyring prompt, no keyring change. |
| Secret write and read through a CLI | Yes | `secret-tool store` failed only for the locked collection; `oo7-cli -s "" store/lookup/list` worked; after adding the classic service file, D-Bus activation started oo7-daemon. | `secret-tool store`, `secret-tool lookup`, and `oo7-cli lookup` succeed with the PAM-unlocked login keyring. |
| Secret read by a GTK or Flatpak app | No | Not testable: no flatpak, no display beyond pixman, no app id. | A GTK app reads and writes through libsecret; a Flatpak app gets a portal secret, which also tests the app-id path. |
| Portal preference | Yes | `desk-portals.conf` selects the backend by name; `/etc/xdg` drop-in wins; stock config plus oo7-owns-the-name returns `Response code=2`. | `RetrieveSecret` returns a secret through `oo7-portal.portal`, with `busctl --user introspect` and the portal log naming the backend. |
| Rollback | No | Package transaction and file lists checked with `--assumeno` only. | Remove oo7, reinstall gnome-keyring, restore PAM, reboot, everything works, one owner again. |

## 8. Verdict

The RPM install is clean and the package transaction can be made a clean two-package replace if `pam_oo7` is installed first. The D-Bus name race is first-owner-wins with clear errors on the loser. The PAM module delivers the login password to the daemon and the daemon unlocks the collection; the module never fails a session, so it cannot cause a lockout, but it has no service guard.

This is not safe to ship yet, and it cannot be proven in a container. Before any image change, three things need a real image with a systemd user manager and a real login: that `dbus-org.freedesktop.secrets.service` is honoured so the Secret Service activates, that `oo7-portal` can be activated and gets an app id from a real desktop launch, and that the keyring created by gnome-keyring migrates to one file that the login password unlocks. Without those three, the replace risks a desktop with no Secret Service at all, which is worse than the current gnome-keyring state.

## 9. Second Deepseek run

A second Deepseek run re-tested the same questions from a clean container. Its detailed findings agree with the first run: the install is clean (4 packages, 0 removed), the D-Bus owner is first-owner-wins, `pam_oo7` has no service guard and must stay `optional`, and the swap needs a real image with a systemd user manager and a login. It adds two specifics: wire the PAM lines into `/etc/pam.d/login` and `greetd` after the system-auth substack, and into `postlogin`, and keep them out of `system-auth` because sudo includes it.

Two claims in its summary are not supported by its own tests and contradict the first run. Its detailed section uses `session optional pam_oo7.so auto_start`, and the first run observed that `auto_start` spawns `/usr/libexec/oo7-daemon-login`, which logs a 120s timeout when nothing connects, so the option is supported. Its detailed portal section never sets up an `/etc/xdg` drop-in, but the first run did (`oo7-etc-precedence.sh`, `oo7-etc-precedence.log`) and the portal chose `oo7-portal.portal` with `Using oo7-portal.portal for org.freedesktop.impl.portal.Secret (interface specific config)`, so the `/etc/xdg/xdg-desktop-portal/desk-portals.conf` drop-in does override the `/usr/share` desk file. Prefer that drop-in over patching `UseIn` or the desk package. The practical order is: install `pam_oo7`, remove gnome-keyring, add the classic activation file, ship the `/etc` drop-in with `Secret=oo7-portal`, and keep the drop-in if a future image keeps a stock config.

The second run also reports that `oo7 --replace` does not displace gnome-keyring (it exits with `Zbus(NameTaken)`), which the first run did not test. Treat `--replace` as unavailable and use the install-then-remove sequence.

## Artifacts in build/logs

`oo7-install-test.log`, `oo7-filelist.log`, `oo7-configs.log`, `oo7-race-user.log`, `oo7-portal-desk.log`, `oo7-portal-matrix.log`, `oo7-portal-call.log`, `oo7-portal-client.log`, `oo7-portal-unlocked.log`, `oo7-portal-verbose.log`, `oo7-pam-test.log`, `oo7-remove-check.log`, `oo7-remove2.log`, `oo7-transaction.log`, `oo7-runtime-replace.log`, `oo7-fix-seam.log`, `oo7-etc-precedence.log`, `oo7-migration-probe.log`, and the scripts `oo7-secret-client.py` and `pam-client.py`.
