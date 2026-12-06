# Switching the login manager from GDM to greetd

Status: runbook only. Not executed. This environment has no seat, no `/dev/dri`
in a usable form, and no real login, so the switch and its test stay owed.

## Current state, verified in the image

- `greetd`, `agreety`, and `gtkgreet` are installed.
- `greetd` is disabled. `gdm` 51.0 is installed and enabled.
- `/etc/systemd/system/display-manager.service` is a symlink to
  `/usr/lib/systemd/system/gdm.service`. The greetd unit declares
  `Alias=display-manager.service` but has no `WantedBy`, so it is pulled in
  through that alias, not by its own install section.
- `/etc/greetd/config.toml` is the stock upstream file. Its default session runs
  `agreety --cmd /bin/sh` as user `greeter`. That is a text shell, not the DEsk
  desktop. Enabling greetd with the stock config gives a login shell, which is
  wrong for this image.
- `/etc/pam.d/greetd` is present and is the standard stack.
- `/usr/share/wayland-sessions/desk.desktop` exists, is owned by `desk`, and
  runs `desk-session`.

## Target

greetd presents gtkgreet, gtkgreet offers the DEsk Wayland session, and a
successful login starts `desk-session`. agreety stays available as a text-login
fallback on a VT. GDM stays installed but disabled.

## Preconditions on the test host

- A GL/DRM host with a working DRM seat. A pixman or headless run can only check
  that greetd starts and parses its config. It cannot prove a greeter renders or
  that a session starts.
- Console access and a way to recover if the greeter fails. The root account is
  locked in this image, so console recovery needs a rescue medium or a user with
  sudo. Plan for that before the switch.
- A known-good backup of `/etc/greetd/config.toml` and the current
  `display-manager.service` link.

## Procedure

1. Back up the config and record the current link:
   `cp -a /etc/greetd/config.toml /etc/greetd/config.toml.bak`
   `readlink -f /etc/systemd/system/display-manager.service`
2. Change the default session to gtkgreet. Keep the terminal section. The exact
   file is a package change and belongs with the switch, not with this runbook.
   The shape is a `[default_session]` whose `command` is `gtkgreet` and whose
   `user` is the greeter account, with the VT set to the first VT.
3. Keep agreety as a fallback. Document the manual command
   `agreety --cmd /bin/sh` for a text login on a spare VT. Do not remove it.
4. Switch the display manager. Disable GDM, which removes its
   `display-manager.service` link, then enable greetd, which provides that alias:
   `systemctl disable gdm.service`
   `systemctl enable greetd.service`
   `systemctl is-enabled greetd.service display-manager.service`
   The last command must show both enabled. If `display-manager.service` still
   points at GDM, stop and fix the link before rebooting.
5. Reboot. Do not test by starting greetd in the foreground on the same seat you
   are logged into.
6. On the host, check in this order: the greeter renders; a login succeeds; the
   DEsk session starts; windows, clipboard, and a screenshot work; idle lock and
   unlock work. Then test the text fallback on a spare VT.
7. Record the result and the exact evidence in the buildlog.

## Rollback

1. Restore the config: `cp -a /etc/greetd/config.toml.bak /etc/greetd/config.toml`
2. Put GDM back as the display manager:
   `systemctl disable greetd.service`
   `systemctl enable gdm.service`
3. Reboot.
If the greeter never appears and there is no working session, switch to a
console VT, log in as a sudo-capable user or from a rescue medium, and repeat
step 2. If neither is available, boot the previous image.

## Known risks

- The stock config starts a shell. The switch is not complete until the config
  runs gtkgreet and DEsk.
- gtkgreet needs a seat and DRM. Without them it fails at startup, which looks
  like a bad config rather than a missing device.
- The root account is locked, so a failed greeter can lock out the host without
  a rescue plan.
- The greetd unit has no `WantedBy` of its own. The switch depends on the
  `display-manager.service` alias, so verify the link after enabling.
- A pixman or headless test can prove config parsing and process start only. It
  cannot prove a rendered greeter or a working DEsk session.