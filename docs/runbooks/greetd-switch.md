# Switching the login manager from GDM to greetd

Status: runbook only. Not executed. This environment has no seat, no usable DRM device, and no real login, so the switch and its test stay owed.

## Current state, verified in the image

- greetd, agreety, and gtkgreet are installed.
- greetd is disabled. gdm 51.0 is installed and enabled.
- /etc/systemd/system/display-manager.service is a symlink to /usr/lib/systemd/system/gdm.service. The greetd unit declares Alias=display-manager.service but has no WantedBy, so it is pulled in through that alias, not by its own install section.
- /etc/greetd/config.toml is the stock upstream file. Its default session runs `agreety --cmd /bin/sh` as user `greeter` on VT 1. That is a text shell, not the DEsk desktop.
- That stock config does not even start. Running `greetd --config /etc/greetd/config.toml` exits with `error: configured default session user 'greeter' not found`, and there is no `greeter` account on the image.
- /etc/pam.d/greetd is present and is the standard stack.
- /usr/share/wayland-sessions/desk.desktop exists, is owned by root:root, and runs `desk-session`.
- gtkgreet's default session command is `sway`, and sway is not installed. No standalone compositor such as cage, sway, or weston is installed either.

## Target

greetd presents gtkgreet, gtkgreet offers the DEsk Wayland session, and a successful login starts `desk-session`. agreety stays available as a text-login fallback on a VT. GDM stays installed but disabled.

## Preconditions on the test host

- A GL/DRM host with a working DRM seat. A pixman or headless run can only check that greetd starts and parses its config. It cannot prove a greeter renders or that a session starts.
- Console access and a way to recover if the greeter fails. The root account is locked in this image, so console recovery needs a rescue medium or a user with sudo. Plan for that before the switch.
- A known-good backup of /etc/greetd/config.toml and the current display-manager.service link.
- A greeter account, or a decision to reuse an existing account. The stock config names `greeter` and that account does not exist.

## Procedure

1. Back up the config and record the current link: `cp -a /etc/greetd/config.toml /etc/greetd/config.toml.bak` and `readlink -f /etc/systemd/system/display-manager.service`.
2. Create the greeter account if you will keep the stock user name. For example `useradd -M -G video greeter`. Choose the group set for your host; the greeter needs the device and DRM access its seat requires.
3. Replace the default session so it runs gtkgreet with the DEsk session as its command. The shape is a `[default_session]` whose `command` is `gtkgreet --command desk-session` and whose `user` is the greeter account. The explicit `--command desk-session` is required because gtkgreet defaults to `sway`, which is not installed. The file is owned by the switch work; this runbook records the target and one place must make the actual change.
4. Keep agreety as a fallback. Document the manual command `agreety --cmd /bin/sh` for a text login on a spare VT. Do not remove it.
5. Switch the display manager. Disable GDM, which removes its display-manager.service link, then enable greetd, which provides that alias: `systemctl disable gdm.service`, then `systemctl enable greetd.service`.
6. Verify the link before rebooting. `systemctl is-enabled greetd.service` must say `enabled`, and `readlink -f /etc/systemd/system/display-manager.service` must resolve to the greetd unit. The `is-enabled` output for display-manager.service will say `alias`, not `enabled`, because it is an alias; do not treat that as failure. If the link still resolves to GDM, stop and fix it before rebooting.
7. Reboot. Do not test by starting greetd in the foreground on the same seat you are logged into.
8. On the host, check in this order: the greeter renders; a login succeeds; the DEsk session starts; windows, clipboard, and a screenshot work; idle lock and unlock work. Then test the text fallback on a spare VT.
9. Record the result and the exact evidence in the buildlog.

## Rollback

1. Restore the config: `cp -a /etc/greetd/config.toml.bak /etc/greetd/config.toml`.
2. Put GDM back as the display manager: `systemctl disable greetd.service`, then `systemctl enable gdm.service`.
3. Reboot.
If the greeter never appears and there is no working session, switch to a console VT, log in as a sudo-capable user or from a rescue medium, and repeat step 2. If neither is available, boot the previous image.

## Known risks

- The stock config starts a text shell and does not start at all without a greeter account. The switch is not complete until the config runs gtkgreet and DEsk.
- gtkgreet needs a seat and DRM. Without them it fails at startup, which looks like a bad config rather than a missing device.
- The default gtkgreet session command is sway. If the config does not pass `--command desk-session`, the box tries to run sway and fails.
- The greetd unit has no WantedBy of its own. The switch depends on the display-manager.service alias, so verify the link after enabling.
- The root account is locked, so a failed greeter can lock out the host without a rescue plan.
- A pixman or headless test can prove config parsing and process start only. It cannot prove a rendered greeter or a working DEsk session.