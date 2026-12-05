# oo7 Secret Service replacement: design spike

Status: design spike. This note changes no package and no image. It does not modify `packages/meja.toml`, does not change the `meja:test` image, and does not install anything into the main image. The raw commands and outputs are in `build/logs/oo7-spike.log`.

## Bottom line

Do not ship oo7 as an add-on beside gnome-keyring. The RPM install is clean, but the runtime is a two-daemon collision. gnome-keyring owns the classic D-Bus service files and the gnome-keyring portal config. oo7-daemon can register the same Secret Service name, and the first daemon to register it wins. oo7-portal starts, but its portal config is `UseIn=gnome`, so it does not fill the non-GNOME portal gap. The image PAM profile does not enable the gnome-keyring keyring feature, and the authselect ordering can skip a PAM module placed after `sufficient pam_unix`.

Recommendation: defer the swap. The only acceptable path is a replace, not an add-on: remove gnome-keyring and its autostart and units, install oo7-daemon and pam_oo7, rebuild or reconfigure oo7-portal for a non-GNOME session, add a real authselect feature or PAM drop-in, and run the VM test matrix. The risk I would accept is a beta Secret Service regression and a keyring migration failure, but only after the portal and PAM tests pass and a rollback is proven. Without those, I would not accept the risk of a login lockout or two secret stores.

## Evidence and test setup

The image is `localhost/meja:test` with ID `ce7a69e682cea02d800268836794cf981cb9a5f9f465a161b8353a343edb1aee`. It is the U5a image with 1125 packages and 206 contract packages. It has systemd 261.2. It ships `gnome-keyring-50.0-1.hum1.bfin.x86_64` and `gnome-keyring-pam-50.0-1.hum1.bfin.x86_64`. It has no oo7 package.

The utah-packages repository is at `file:///etc/utah-packages` and is disabled in the image. The repo contains these four oo7 packages. There is no `oo7` meta package.

| Package | Exact NEVRA | Key files |
| --- | --- | --- |
| `oo7-cli` | `oo7-cli-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64` | `/usr/bin/oo7-cli`, docs only |
| `oo7-daemon` | `oo7-daemon-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64` | `/usr/libexec/oo7-daemon`, `/usr/libexec/oo7-daemon-login`, `/usr/lib/systemd/user/oo7-daemon.service`, `/usr/lib/systemd/user/dbus-org.freedesktop.secrets.service` |
| `oo7-portal` | `oo7-portal-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64` | `/usr/libexec/oo7-portal`, `/usr/lib/systemd/user/oo7-portal.service`, `/usr/lib/systemd/user/dbus-org.freedesktop.impl.portal.desktop.oo7.service`, `/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.oo7.service`, `/usr/share/xdg-desktop-portal/portals/oo7-portal.portal` |
| `pam_oo7` | `pam_oo7-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64` | `/usr/lib64/security/pam_oo7.so`, docs only |

The `oo7-cli` binary reports `oo7-cli 0.7.0-alpha`. The package version is `0.7.0~beta`. The package is pre-1.0.

The tests ran in throwaway containers started with `podman run --rm`. No container was kept. The container had no systemd user manager, no login seat, no display, and no real login keyring. Those limits are repeated in the test matrix and the known-limits section.

The task install command `dnf install oo7-daemon oo7-portal pam_oo7` resolves three packages and does not install `oo7-cli`. The CLI is a fourth package. The resolution is:

```text
Package     Arch   Version                                         Repository  Size
Installing:
 oo7-daemon x86_64 0:0.7.0~beta^1.e91b98a-1.hum1.bfin             utah-packages  7.5 MiB
 oo7-portal x86_64 0:0.7.0~beta^1.e91b98a-1.hum1.bfin             utah-packages  5.1 MiB
 pam_oo7    x86_64 0:0.7.0~beta^1.e91b98a-1.hum1.bfin             utah-packages  1.0 MiB

Transaction Summary:
Installing:         3 packages
Total size of inbound packages is 4 MiB. Need to download 4 MiB.
After this operation, 14 MiB extra will be used (install 14 MiB, remove 0 B).
```

The `--assumeno` run aborted after printing the transaction. The actual `-y` install in an ephemeral container returned 0. It installed three packages, removed none, and replaced none. The image still had `gnome-keyring` and `gnome-keyring-pam`. The install did not conflict on any RPM file path.

## Who should own `org.freedesktop.secrets`

Meja should have exactly one owner for the Secret Service name. The owner should be the implementation that satisfies both the Secret Service API and the portal Secret interface with one keyring and one PAM unlock path. A split between the Secret Service daemon and the portal backend is not an acceptable steady state.

On the current image, gnome-keyring is the effective owner. It owns the classic service files:

```text
/usr/share/dbus-1/services/org.freedesktop.secrets.service
/usr/share/dbus-1/services/org.freedesktop.impl.portal.Secret.service
```

Both contain `Exec=/usr/bin/gnome-keyring-daemon --start --foreground --components=secrets`. gnome-keyring also owns the autostart and systemd user units that start the daemon:

```text
/usr/lib/systemd/user/gnome-keyring-daemon.service
/usr/lib/systemd/user/gnome-keyring-daemon.socket
/etc/xdg/autostart/gnome-keyring-secrets.desktop
```

oo7-daemon is the intended replacement for the Secret Service API. It can register `org.freedesktop.secrets`, but it does not ship the classic service file. It ships a systemd user alias instead:

```text
/usr/lib/systemd/user/dbus-org.freedesktop.secrets.service -> oo7-daemon.service
```

That alias is a different activation path from the classic file. In a container with `dbus-daemon` and no systemd user manager, the classic file won and a client that asked for the name started gnome-keyring even when oo7 packages were installed. In a real systemd user session, systemd may use the `dbus-org` alias instead. The two paths must be tested on the real image.

oo7-portal is the intended replacement for the portal Secret interface, but it does not ship the `org.freedesktop.impl.portal.Secret` service file. It ships a different D-Bus name, `org.freedesktop.impl.portal.desktop.oo7`, and a portal config with `UseIn=gnome`. It therefore cannot take over the portal Secret interface on a non-GNOME session as packaged.

Until oo7 is a complete replace, gnome-keyring should remain the owner. If oo7 is chosen, oo7-daemon should own `org.freedesktop.secrets` and oo7-portal should own the portal Secret interface, and gnome-keyring should be removed or disabled so it cannot autostart or claim the name. Do not leave both active.

## What conflicts between gnome-keyring and oo7

The conflict is not an RPM file conflict. The install succeeds with no file overwrites and no removals. The conflict is name ownership, activation path, and PAM configuration.

### D-Bus names

| Interface | gnome-keyring owner and file | oo7 owner and file | Result |
| --- | --- | --- | --- |
| `org.freedesktop.secrets` | `gnome-keyring` owns `/usr/share/dbus-1/services/org.freedesktop.secrets.service`, which runs `/usr/bin/gnome-keyring-daemon` | `oo7-daemon` owns `/usr/lib/systemd/user/dbus-org.freedesktop.secrets.service` -> `oo7-daemon.service`, and `oo7-daemon.service` has `BusName=org.freedesktop.secrets` | Two activation paths for one name. The classic file points to gnome-keyring. The systemd alias points to oo7. Both daemons can register the name. First owner wins. |
| `org.freedesktop.impl.portal.Secret` | `gnome-keyring` owns `/usr/share/dbus-1/services/org.freedesktop.impl.portal.Secret.service`, which runs `/usr/bin/gnome-keyring-daemon` | `oo7-portal` owns `/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.oo7.service`, which runs `/bin/false` and uses `SystemdService=dbus-org.freedesktop.impl.portal.desktop.oo7.service` | Different names. oo7-portal does not take the portal Secret name. The direct portal Secret file remains gnome-keyring. |
| `org.freedesktop.impl.portal.desktop.oo7` | Not present | `oo7-portal` owns the D-Bus service and the portal config `oo7-portal.portal` with `DBusName=org.freedesktop.impl.portal.desktop.oo7` and `Interfaces=org.freedesktop.impl.portal.Secret` | The oo7 portal backend starts and registers its own name, but it is not the portal Secret name and its config is `UseIn=gnome`. |

The image also has a portal config `gnome-keyring.portal`:

```text
[portal]
DBusName=org.freedesktop.secrets
Interfaces=org.freedesktop.impl.portal.Secret
UseIn=gnome
```

The wlr portal config covers only Screenshot and ScreenCast. The gtk and gnome portal configs do not include the Secret interface. Neither `xdg-desktop-portal-gtk` nor `xdg-desktop-portal-gnome` ships a Secret backend. The only Secret portal backend in the image is gnome-keyring's, and it is `UseIn=gnome`.

### systemd user units and autostart

| gnome-keyring file | oo7 file | Effect |
| --- | --- | --- |
| `/usr/lib/systemd/user/gnome-keyring-daemon.service` with `Requires=gnome-keyring-daemon.socket` and `Exec=/usr/bin/gnome-keyring-daemon --foreground --components="pkcs11,secrets"` | `/usr/lib/systemd/user/oo7-daemon.service` with `Type=dbus`, `BusName=org.freedesktop.secrets`, `ExecStart=/usr/libexec/oo7-daemon`, `PrivateUsers=yes`, `ImportCredential=oo7.keyring-encryption-password` | Both are user units that can start a secrets provider. Installing oo7 does not disable the gnome-keyring unit or socket. |
| `/usr/lib/systemd/user/gnome-keyring-daemon.socket` listening on `%t/keyring/control` | `/usr/lib/systemd/user/dbus-org.freedesktop.secrets.service` symlink to `oo7-daemon.service` | The gnome-keyring control socket and the oo7 D-Bus alias are different mechanisms. The gnome-keyring socket is not removed by the oo7 install. |
| `/etc/xdg/autostart/gnome-keyring-secrets.desktop` with `Exec=/usr/bin/gnome-keyring-daemon --start --components=secrets` | No autostart file for oo7 | gnome-keyring can start at desktop autostart. oo7 relies on systemd activation or manual start. The autostart file remains after the oo7 install. |

The oo7 daemon unit is hardened: `NoNewPrivileges=yes`, `PrivateUsers=yes`, `ProtectSystem=full`, `PrivateTmp=yes`, `PrivateDevices=yes`, `PrivateNetwork=yes`, `MemoryDenyWriteExecute=yes`, and `ImportCredential=oo7.keyring-encryption-password`. The image has systemd 261.2, so the credential option is supported. The container has no systemd user manager, so the sandboxing, the credential import, and the PAM socket behavior were not tested. `PrivateUsers=yes` is a risk for the PAM socket and D-Bus peer credentials and must be tested in a real user session.

### Binaries

| Component | Path |
| --- | --- |
| gnome-keyring daemon | `/usr/bin/gnome-keyring-daemon` |
| oo7 daemon | `/usr/libexec/oo7-daemon` |
| oo7 login helper | `/usr/libexec/oo7-daemon-login` |
| oo7 portal | `/usr/libexec/oo7-portal` |

There is no binary path overlap. The conflict is that both daemons provide the same D-Bus service and both can be started by their respective units or autostart entries.

### PAM modules and stacks

| Component | gnome-keyring | oo7 |
| --- | --- | --- |
| PAM module | `/usr/lib64/security/pam_gnome_keyring.so` from `gnome-keyring-pam` | `/usr/lib64/security/pam_oo7.so` from `pam_oo7` |
| PAM config shipped by the package | None | None |
| Existing references | `/etc/pam.d/passwd`, `/etc/pam.d/newusers`, `/etc/pam.d/chpasswd` each contain `-password optional pam_gnome_keyring.so use_authtok` | No stack references it until an administrator adds it |
| Authselect keyring feature | The `with-pam-gnome-keyring` feature is available in the `local` profile but not enabled. It adds `optional pam_gnome_keyring.so only_if=login auto_start` to the auth and session stacks of `system-auth` and `password-auth` | No authselect feature exists |

The image has no `/etc/pam.d/keyrings` file. The authselect feature inserts the gnome-keyring module directly into `system-auth` and `password-auth`; it does not create a keyrings include. The current profile is `local` with only `with-silent-lastlog` and `with-mdns4`. `authselect show local` lists `with-pam-gnome-keyring` as an available optional feature.

The PAM service names are the stack names: `login`, `passwd`, `newusers`, `chpasswd`, `sudo`, `desk`, and the system services that include `system-auth`. The gnome-keyring authselect feature uses `only_if=login`, so it is scoped to the login service. The upstream `pam_oo7` README example uses `auth optional pam_oo7.so` and does not show a service guard. If that example is inserted into `system-auth` without a guard, the module will also run for `sudo` and other services. That is the PAM configuration conflict.

### What the install actually did

The install left both providers installed:

```text
gnome-keyring-50.0-1.hum1.bfin.x86_64
gnome-keyring-pam-50.0-1.hum1.bfin.x86_64
oo7-daemon-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64
oo7-portal-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64
pam_oo7-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64
```

The file `/usr/share/dbus-1/services/org.freedesktop.secrets.service` is still owned by `gnome-keyring`. The file `/usr/share/dbus-1/services/org.freedesktop.impl.portal.Secret.service` is still owned by `gnome-keyring`. The oo7 packages added systemd aliases, binaries, the PAM module, and the oo7 portal files. They did not remove the gnome-keyring files or edit the PAM stacks.

### Runtime collision test

The container has no systemd user manager, so the test uses `dbus-run-session` and a real session bus. The results are first-owner-wins:

- Start gnome-keyring first, then oo7-daemon. gnome-keyring owns `org.freedesktop.secrets`. oo7-daemon exits with:

  ```text
  ERROR oo7_daemon: There is an instance already running. Run with --replace to replace it.
  ERROR oo7_daemon: Zbus error name already taken on the bus
  Error: Zbus(NameTaken)
  ```

  The owner remains `gnome-keyring-d`.

- Start oo7-daemon first, then gnome-keyring. oo7 owns `org.freedesktop.secrets`. gnome-keyring does not take the name. The owner remains `oo7-daemon`.

- Start a session bus with no secrets daemon and run `oo7-cli list`. The classic D-Bus service file activates `gnome-keyring-daemon`, not oo7-daemon. The client then fails on a keyring prompt because the container has no display. This shows that the classic activation path still goes to gnome-keyring after the oo7 packages are installed.

The oo7 portal starts manually and registers `org.freedesktop.impl.portal.desktop.oo7`. The portal Secret name `org.freedesktop.impl.portal.Secret` remains `(activatable)` and is backed by the gnome-keyring service file. The oo7 portal config is `UseIn=gnome`, so the portal daemon should not select it on a DEsk session.

## PAM wiring

### Current image stacks

The effective `/etc/pam.d/desk` is:

```text
#%PAM-1.0
# DEsk's screen lock: the password of whoever is at the desk, checked the
# way it is at login.
auth       include      login
```

`/etc/pam.d/login` includes `system-auth` and `postlogin` in the auth stack, and includes `system-auth` and `postlogin` in the session stack. `/etc/pam.d/sudo` includes `system-auth` for auth, account, password, and session, plus `pam_keyinit` and `pam_limits`. `/etc/pam.d/passwd` uses `system-auth` and has its own gnome-keyring line:

```text
password   substack     system-auth
-password   optional    pam_gnome_keyring.so use_authtok
password   substack     postlogin
```

`/etc/pam.d/newusers` and `/etc/pam.d/chpasswd` have the same `-password optional pam_gnome_keyring.so use_authtok` line.

The current `system-auth` and `password-auth` are generated by the authselect `local` profile. The auth and password stacks are:

```text
auth        required     pam_env.so
auth        required     pam_faildelay.so delay=2000000
auth        sufficient   pam_unix.so nullok
auth        required     pam_deny.so

password    requisite    pam_pwquality.so
password    sufficient   pam_unix.so yescrypt shadow nullok use_authtok
password    required     pam_deny.so
```

The session stack is:

```text
session     optional     pam_keyinit.so revoke
session     required     pam_limits.so
-session    optional     pam_systemd.so
session     [success=1 default=ignore] pam_succeed_if.so service in crond quiet use_uid
session     required     pam_unix.so
```

There is no gnome-keyring line in the current stacks because the `with-pam-gnome-keyring` feature is not enabled.

### The authselect keyring feature

In a throwaway container, `authselect select -f local with-pam-gnome-keyring` succeeded and changed the generated stacks. It added these lines to both `system-auth` and `password-auth`:

```text
auth        optional     pam_gnome_keyring.so only_if=login auto_start
...
session     optional     pam_gnome_keyring.so only_if=login auto_start
```

It did not create `/etc/pam.d/keyrings`. It did not change `/etc/pam.d/passwd`, which kept its own gnome-keyring line. It did not change `/etc/pam.d/sudo` directly, but `sudo` includes `system-auth`. The `only_if=login` argument scopes the module to the login service, so the `sudo` service would not run it.

This is the closest existing model for the oo7 wiring. The model has two important limits. First, it inserts the module after `auth sufficient pam_unix.so`. A probe with a logging PAM module after `sufficient pam_unix` showed that the module after it does not run on a successful login: the stack succeeds and the order log is empty. Second, the module is gnome-keyring-specific. The oo7 module may not accept `only_if=login` or `auto_start`.

### Proposed oo7 PAM wiring

The package ships no PAM configuration. The upstream README says to add the module to the auth, session, and password stacks and to use `optional` so that authentication does not fail if the oo7 daemon is not running. Its example includes:

```text
auth       optional     pam_oo7.so
password   optional     pam_oo7.so
session    optional     pam_oo7.so auto_start
```

The README also says to add the module to `/etc/pam.d/system-auth` or `common-auth` and to the three stacks. It does not document a service guard. The module's PAM arguments are not fully specified in the package.

A safe replace of the current `system-auth` and `password-auth` stacks would use `required pam_unix` rather than `sufficient pam_unix`, remove the trailing `required pam_deny` that would otherwise run after a successful required module, and add `pam_oo7` as `optional`. The proposed auth stack is:

```text
auth        required     pam_env.so
auth        required     pam_faildelay.so delay=2000000
auth        required     pam_unix.so nullok
auth        optional     pam_oo7.so
# No trailing pam_deny: required pam_unix is the final failure.
```

The proposed session stack adds:

```text
session     optional     pam_oo7.so
```

The proposed password stack for the password-change path follows the same ordering rule as the auth stack. It uses `required pam_unix` and no trailing deny, so pam_oo7 runs after the password change. This is a stack restructure, not a simple insertion, because the existing password stack uses `sufficient pam_unix` and a trailing deny.

```text
password    requisite    pam_pwquality.so
password    required     pam_unix.so yescrypt shadow nullok use_authtok
password    optional     pam_oo7.so
```

The `passwd`, `newusers`, and `chpasswd` stacks should replace the existing `pam_gnome_keyring.so use_authtok` line with the oo7 equivalent if the module supports the same argument. The module must be verified to accept `use_authtok`. If it does not, a password change can leave the keyring with the old password. The user can still log in, but the keyring is stale. The design needs a clear warning and a recovery command.

The `/etc/pam.d/desk` stack should not be edited directly if it is only a screen lock. It includes `login`, which includes `system-auth`, so the login path applies transitively. If the screen locker uses a different service name, the `only_if=login` guard would skip the module. Verify the screen locker's service name before relying on the include. Do not add pam_oo7 to `/etc/pam.d/desk` as a separate required module.

The `/etc/pam.d/sudo` stack should not add pam_oo7 directly. `sudo` includes `system-auth`. If the module is in `system-auth` without a service guard, it will run for `sudo` and may prompt or fail. The authselect `only_if=login` guard prevents this for the gnome-keyring module. Verify that pam_oo7 supports the same guard. If it does not, use a login-only include that is not pulled in by `sudo`. `sudo -i` and `sudo -u` must be tested with the daemon stopped and running.

### PAM ordering and fail-open rules

The real authenticator is `pam_unix`. pam_oo7 must be `optional` in the auth stack. If the daemon is not running, the PAM socket is missing, or the module fails, the stack must still use `pam_unix` and a correct password must still log the user in. The keyring remains locked. The session stack must also be `optional`; a failure to unlock the keyring must not log out the user or kill the session. The password stack should be `optional` for the keyring update so a stale keyring cannot block a password change, but the user must be warned.

Do not put pam_oo7 in `/etc/pam.d/other` or as `required` or `requisite` anywhere. Keep `pam_unix` as the authenticator. Do not remove the existing gnome-keyring PAM lines until the oo7 path is proven. Use a custom authselect feature or a package-maintained PAM drop-in, not a direct edit to the generated `system-auth` file, because authselect may overwrite the file.

The order probe is important. A stack with `auth sufficient pam_unix.so` followed by an optional logging module and an optional pam_oo7 module succeeded on the correct password, but the logging module did not run. The stack short-circuited at `pam_unix`. The generated gnome-keyring stack has the same shape. If pam_oo7 is placed after `sufficient pam_unix`, it will not run on a successful login. The design must either use `required pam_unix` without a trailing deny, or place pam_oo7 before `sufficient pam_unix` and verify that it receives the password, or use a separate keyrings stack that runs in the session phase. The choice must be tested on the real image.

The valid PAM container test used a synthetic SHA-512 user, a logging PAM module, and these stacks:

- `required pam_unix` plus `optional pam_log` plus `optional pam_oo7`, with no trailing deny. The correct password returned success. The wrong password returned authentication failure. The logging module ran. pam_oo7 did not block the correct password.
- `required pam_oo7` with the daemon absent also returned success in this container. The container did not reproduce a pam_oo7 failure. The upstream README still recommends `optional`; the container result does not prove the module is safe in all environments.
- `sufficient pam_unix` plus optional modules after it succeeded, but the modules after it did not run. This is the ordering risk.

The positive pam_oo7 unlock path with a real login session and a keyring password matching the login password was not tested. The container has no real login session and no login keyring. The PAM listener does start when `/run/user/$UID` exists. The log shows:

```text
PAM listener started on /run/user/1000/oo7-pam.sock
```

The `pam_oo7` README says the socket is `$XDG_RUNTIME_DIR/oo7/pam.sock`. The binary uses `/run/user/$UID/oo7-pam.sock`. The README path is inaccurate. The package does not ship a tmpfiles.d entry for the socket; the daemon creates it at runtime. In a real session, systemd-logind creates `/run/user/$UID`, so this should work, but it must be tested.

## Desktop portal preference

The portal backend is selected from the `.portal` files in `/usr/share/xdg-desktop-portal/portals/`. The image has:

| Portal file | DBus name | Interfaces | UseIn |
| --- | --- | --- | --- |
| `gnome-keyring.portal` | `org.freedesktop.secrets` | `org.freedesktop.impl.portal.Secret` | `gnome` |
| `gnome.portal` | `org.freedesktop.impl.portal.desktop.gnome` | Many interfaces, no Secret | `gnome` |
| `gtk.portal` | `org.freedesktop.impl.portal.desktop.gtk` | Many interfaces, no Secret | `gnome` |
| `wlr.portal` | `org.freedesktop.impl.portal.desktop.wlr` | Screenshot and ScreenCast only | `wlroots;sway;Wayfire;river;phosh;Hyprland` |
| `oo7-portal.portal` | `org.freedesktop.impl.portal.desktop.oo7` | `org.freedesktop.impl.portal.Secret` | `gnome` |

Neither `xdg-desktop-portal-gtk` nor `xdg-desktop-portal-gnome` ships a Secret backend. The only Secret portal backend in the image is gnome-keyring's `gnome-keyring.portal`, and it is `UseIn=gnome`. The oo7 portal adds another `UseIn=gnome` Secret backend. It does not fill the non-GNOME gap. The direct D-Bus file `/usr/share/dbus-1/services/org.freedesktop.impl.portal.Secret.service` still points to gnome-keyring and is available regardless of the portal daemon.

On a DEsk session, the portal daemon may select no Secret backend. Direct D-Bus clients may still reach gnome-keyring through the service file. That is the current state. The design should make the oo7 portal config session-agnostic or add a Meja/wlroots entry, and then test which backend the portal daemon actually selects. The test must inspect the portal daemon logs and the selected backend, not just check that oo7-portal starts.

If oo7 is absent, gnome-keyring still owns the direct Secret Service name and the direct portal Secret service file. Basic Secret Service reads and writes through D-Bus still work. The portal daemon's non-GNOME Secret portal gap remains. The image's existing `passwd` and `chpasswd` gnome-keyring lines still update the keyring password. The system remains functional with the legacy keyring.

To move the portal preference from gnome-keyring to oo7, three things must change together:

1. The oo7-portal package or a Meja override must make the Secret portal eligible for the DEsk session. The current `UseIn=gnome` is wrong for DEsk.
2. The `org.freedesktop.impl.portal.Secret` D-Bus name or the portal backend selection must point at oo7-portal. The oo7 package does not ship the service file that currently points to gnome-keyring.
3. The `org.freedesktop.secrets` name must be owned by oo7-daemon, and gnome-keyring must be disabled or removed. Otherwise the portal and the Secret Service can point to different backends.

Changing only one of these creates a split-brain. Changing all three is a replace, not an add-on.

## Rollback

The known-good rollback target is the pre-oo7 image tag `localhost/meja:test` with ID `ce7a69e682cea02d800268836794cf981cb9a5f9f465a161b8353a343edb1aee`. This is the current image before any oo7 swap. The swap must not change this tag until the replacement is validated. For a future oo7 build, keep the previous release tag and use it as the rollback target.

Before the swap, back up:

- `/etc/pam.d` and the authselect profile and `/var/lib/authselect/backups`.
- `/usr/share/dbus-1/services` and `/usr/share/dbus-1/system-services`.
- `/usr/share/xdg-desktop-portal/portals` and any `/etc/xdg-desktop-portal` configuration.
- The package transaction ID and the image digest.

The rollback procedure is:

1. If the desktop is usable, log in as root or a known administrator. If it is not, use the boot menu to select the previous image tag or a rescue ISO. Do not repeatedly reboot into a broken PAM stack.
2. Boot the previous image tag for a clean rollback. If you must fix the running system, boot `rescue.target` or `emergency.target`, or use the rescue ISO. Keep a root shell that does not depend on the broken stack.
3. Remove the oo7 packages: `dnf remove oo7-daemon oo7-portal pam_oo7 oo7-cli`. Remove `oo7-cli` if it was installed as a test aid. This removes the binaries, units, PAM module, and portal files. It does not restore gnome-keyring if gnome-keyring was removed.
4. If gnome-keyring was removed, reinstall it: `dnf install gnome-keyring gnome-keyring-pam`. Verify that the classic service files, the autostart file, and the systemd user units return.
5. Restore the PAM stacks. If the change used an authselect feature, run `authselect select` with the pre-oo7 profile or restore the authselect backup from `/var/lib/authselect/backups`. If the change was manual, restore `/etc/pam.d` from the backup. Check `/etc/pam.d/passwd`, `system-auth`, `password-auth`, `login`, `sudo`, and `desk`. Run a PAM client or a real login test with a known user. If the stack is broken, stop and restore the backup before rebooting.
6. Remove any oo7 portal config and D-Bus override: `/usr/share/xdg-desktop-portal/portals/oo7-portal.portal`, `/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.oo7.service`, any `/etc/dbus-1` override, and any custom portal configuration. If the package is removed, its files go away. If a file was modified, restore it.
7. Reboot. Verify that `busctl --user list` shows gnome-keyring as the owner of `org.freedesktop.secrets`, that `oo7-cli` is absent, that the portal backend is the expected one, and that a secret write and read work. Verify login, `sudo -i`, `sudo -u`, screen unlock, and a password change.
8. If PAM is broken at boot and there is no root shell, use the previous image tag or the rescue ISO. Mount the root filesystem read-write, restore `/etc/pam.d` and the authselect profile from the backup, fix the boot entry if needed, and reboot. Do not run `authselect select` or `passwd` on a broken stack without a known-good root shell. Keep a rescue ISO and a second known-good image. Test this procedure before the swap.

`dnf history undo <id>` can undo the package transaction, but it may not restore modified PAM files. Use the PAM backup and the authselect profile as the primary rollback. The package transaction is a secondary step.

## Test matrix

| Test | Setup | Expected | Spike result |
| --- | --- | --- | --- |
| Boot with oo7 add-on | Install the three oo7 packages on the U5a image, boot or start a session, check the Secret Service owner | System boots, one daemon owns the name, no boot failure | Not booted in a VM. Container start tests only. The systemd user activation path is not exercised. |
| Boot with oo7 replace | Remove gnome-keyring, install oo7-daemon and pam_oo7, boot and log in | System boots, oo7 owns the name, login works, keyring unlocks or prompts correctly | Not tested. Requires a VM and a real session. |
| First-user setup | Create a user, set a password, log in, check the keyring and the PAM stack | Correct password logs in, wrong password fails, a missing oo7 daemon does not block login | Partially tested with a synthetic PAM user and a logging module. Correct password succeeded, wrong password failed, optional pam_oo7 did not block. Real login and keyring unlock not tested. |
| `sudo -i` | Run sudo with the daemon stopped and running, with the proposed PAM stack | Sudo works, no login lockout, no unexpected keyring prompt | Not tested. The container has no real sudo session with the oo7 PAM stack. |
| `sudo -u <user>` | Run sudo to another user with the daemon stopped and running | Sudo works, pam_oo7 is scoped to login or optional, no keyring change | Not tested. |
| Secret write and read through a CLI | Start oo7-daemon, create a session bus, use `oo7-cli store`, `lookup`, and `list` with the keyring secret | Store and lookup return the secret; list shows the item | Store and lookup succeeded with an empty-password Login keyring. `list -s ""` showed the item. `list` without `-s ""` exited 0 with no item. The container has no real login keyring. |
| Secret read by a GTK app | Use a GTK4 or libsecret app on a GL/DRM host with a real session and a login keyring | The app reads and writes the secret through the owning daemon | Not tested. The pixman container has no display and no login keyring. |
| Portal preference | Start the portal daemon with `XDG_CURRENT_DESKTOP=DEsk` and `XDG_SESSION_TYPE=wayland`, request the Secret portal, inspect the selected backend | With a correct oo7 config, oo7-portal is selected. With the current config, gnome-keyring or no backend is selected. | Not fully tested. oo7-portal starts and registers its own name. The portal config is `UseIn=gnome`, so it should not be selected on DEsk. The direct Secret file still points to gnome-keyring. |
| Rollback | Install oo7, break a PAM stack deliberately, boot or recover, restore the backup, verify gnome-keyring and login | Rollback restores the pre-oo7 owner and a working login | Not tested. Requires a VM or a throwaway boot test. The procedure is documented. |

## Known limits

- The container has no systemd user manager, no login seat, no display, and no real login keyring. The systemd unit activation path, the `PrivateUsers=yes` sandbox, the credential import, the PAM unlock path, and the GTK app path are not tested.
- The oo7 packages are pre-1.0. The CLI reports `0.7.0-alpha`. The `list` command needs the keyring secret in the non-TTY container. The `change-secret` command prompts and cannot be run without a TTY.
- The `oo7-portal` config is `UseIn=gnome`. It is not a non-GNOME portal backend as packaged.
- The image's authselect profile does not enable the gnome-keyring keyring feature. The oo7 design needs a new feature or a PAM drop-in.
- The container PAM test did not reproduce a pam_oo7 failure. The optional rule is still required by the upstream README and by defense in depth.
- The positive pam_oo7 unlock path with a real login password and a matching keyring password is not tested.
- The portal daemon selection for a non-GNOME Secret request is not tested. The direct D-Bus file and the portal config are different paths.

## Recommendation

Defer the swap. Do not ship oo7 as an add-on. The RPM install resolves cleanly, but the runtime has a two-daemon collision, the portal is still on gnome-keyring, and the PAM path needs a new authselect feature or drop-in and a real session test.

The only acceptable shipping path is a replace:

1. Remove gnome-keyring and its autostart and systemd user units.
2. Install oo7-daemon and pam_oo7.
3. Rebuild or reconfigure oo7-portal so the Secret portal is eligible for the DEsk session, and make the portal and the Secret Service point to the same owner.
4. Add an authselect feature or a package-maintained PAM drop-in that uses `required pam_unix` and `optional pam_oo7`, with a service guard that keeps the module out of sudo and other non-login services.
5. Run the full VM test matrix, including the first-user setup, sudo, the GTK app, the portal preference, and a deliberate PAM failure.
6. Prove the rollback with the previous image tag and the PAM backup.

The risk I would accept is a beta Secret Service regression and a keyring migration failure, but only after the portal and PAM tests pass and the rollback is proven. Without those, I would not accept the risk of a login lockout, a split-brain secret store, or a keyring that the user cannot unlock after a password change.