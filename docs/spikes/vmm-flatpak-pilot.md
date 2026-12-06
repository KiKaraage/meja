# Flatpak VMM pilot: app choice, permissions, and host test plan

Status: design spike. This note changes no package and no image. It does not modify `packages/meja.toml`, does not change the `meja:test` image, and does not install anything into the main image. The P2 and P3 host packages were only queried in a throwaway container. No libvirt daemon was enabled and no VM was started. The pilot is not started.

Raw evidence is in `build/logs/u9-flatpak-vmm-research.log`, `build/logs/u9-flatpak-vmm-base.log`, and `build/logs/u9-flatpak-vmm-availability.log`. Those logs are local build output and are not part of this commit.

## Bottom line

Recommend `org.virt_manager.virt-manager` (Virtual Machine Manager, version 5.1.0 in the Flathub manifest) for the pilot. The runner-up is `org.gnome.Boxes` (GNOME Boxes, version 50.0 in its manifest). That is the app ID in the Flathub metadata and in the published manifest, whose file is `org.gnome.Boxes.json`. An earlier draft spelled the ID `org.gnome.Boxs`; Flathub returns not found for that spelling.

Choose virt-manager because it is a libvirt-native client, its README documents the host split for the system and user instances, and its manifest uses explicit libvirt socket permissions instead of a whole-host filesystem grant. Choose Boxes as the runner-up because it is easier for guided VM creation and bundles its own QEMU, but its published `--filesystem=host` permission is too broad for a minimal image and its GNOME-specific integrations are a poorer fit for DEsk.

The pilot should use the libvirt system instance, not the unprivileged user session. The system instance uses the host `libvirtd` and host QEMU. The user session requires the separate `org.virt_manager.virt_manager.Extension.Qemu` Flatpak and has a documented virtiofsd limitation. Keeping the pilot on the system instance avoids that extension and keeps the P2 host stack as the minimum.

## App choice and runner-up

### Comparison

| Item | virt-manager | GNOME Boxes |
| --- | --- | --- |
| App ID | `org.virt_manager.virt-manager` | `org.gnome.Boxes` |
| Name | Virtual Machine Manager | Boxes |
| Runtime | `org.freedesktop.Platform/x86_64/25.08` | `org.gnome.Platform/x86_64/50` |
| Manifest source version | virt-manager 5.1.0, libvirt 12.10.0 | GNOME Boxes 50.0, QEMU 7.2.0, libvirt 11.7.0 |
| Libvirt use | Bundles libvirt client libraries, libvirt-glib, and libvirt-python. Uses the host libvirtd for the system instance. | Bundles libvirt 11.7.0 and libvirt-glib. Uses the host libvirtd for a system-style instance, or its bundled QEMU and libvirt for a session-style setup. |
| QEMU use | Does not bundle QEMU. The host libvirtd runs host QEMU for the system instance. | Bundles QEMU 7.2.0 with KVM, SPICE, USB redirection, and related drivers. Can run QEMU inside the sandbox for a session-style setup. |
| Host commands the app depends on | Host `libvirtd`, host QEMU (`qemu-system-*`), and possibly host `virtiofsd` for shared directories. The app does not require host `virsh` or `virt-install`. | Host `libvirtd` for the system-style instance. The bundled QEMU can run inside the sandbox for the session-style path. It needs host `/dev/kvm` and access to host disk paths. |
| Permission style | Explicit libvirt socket directories, common folders, SSH files, standard display and audio sockets, and a few D-Bus talks. | `--filesystem=host`, `--device=all`, dconf files, GNOME D-Bus talks, a system-timedate talk, and the usual display and audio sockets. |
| Runtime fit | Freedesktop runtime, neutral for a wlroots desktop. | GNOME runtime and GNOME-specific services. |
| Flathub installs last month at research time | 8986 | 15727 |
| Flathub verification | Verified by website | Verified by website |

The install counts are from the Flathub search API on 2026-12-06. They change over time and are included only as a popularity signal.

### Why virt-manager

- It is a libvirt frontend by design. The pilot is a libvirt pilot, so the application model matches the host stack.
- Its README states the host prerequisites directly. A remote libvirt connection needs nothing else. A libvirt system instance needs `libvirtd` on the host. A libvirt user instance needs the separate QEMU extension. That gives the pilot a clear path and a clear fallback.
- Its manifest exposes `/run/libvirt` and `xdg-run/libvirt` for the local libvirt Unix sockets. It does not use `--filesystem=host`, and it does not include a `flatpak-spawn` wrapper. The system-instance path should work through the Unix socket without a host command bridge.
- It uses the freedesktop runtime, which is a better fit for a minimal DEsk desktop than the GNOME runtime.
- Its permission set is narrower in the dimensions that matter for a minimal image: no whole-host filesystem, no system bus, no `org.libvirt` D-Bus talk, and no `--filesystem=/var/lib/libvirt/images`.

### Why Boxes is the runner-up, not the first pilot

- Boxes is the easier guided workflow. It can download and install operating systems, share the clipboard, share files by drag and drop, and set up shared folders. For a pilot whose main goal is a quick working VM, that is attractive.
- Boxes bundles QEMU 7.2.0 and libvirt 11.7.0. That gives it an in-sandbox QEMU path and reduces the number of host commands it needs for a session-style setup. It also means the pilot would be testing a different host integration from the P2 stack, not the documented virt-manager system-instance path.
- Its published `--filesystem=host` grants the sandbox the host filesystem. That is a much larger permission than the pilot needs. It also grants access to host secrets and configuration files that a VM management app does not need.
- Its manifest has GNOME-specific D-Bus talks for `org.gnome.ControlCenter`, `org.gnome.Settings`, and dconf, plus a system talk to `org.freedesktop.timedate1`. Those integrations are tuned for GNOME. DEsk is not GNOME. The app may still work, but the pilot would be debugging GNOME assumptions on a non-GNOME desktop.
- The Boxes manifest does not document the host system-versus-session split as clearly as the virt-manager README. The pilot would have to discover whether the app expects the host libvirtd or a bundled session daemon. That is extra uncertainty for a first pilot.

The pilot should start with virt-manager. If virt-manager cannot reach the host libvirt socket or authenticate under the sandbox, or if its QEMU and shared-directory paths fail, the fallback is to retry with Boxes after narrowing its filesystem permission to the directories the pilot actually uses. That fallback would be a design change, not a silent switch.

### What would change the recommendation

- The virt-manager system instance cannot authenticate or reach `/run/libvirt/libvirt-sock` in the sandbox, and the only workaround is a broad host bridge that the pilot should not accept.
- The virt-manager system instance works for libvirt but cannot start a VM because host QEMU or KVM is missing or mislabeled. That is a host stack problem, not an app problem, but it would change the test plan.
- The pilot's primary use case becomes guided ISO download and installation, and virt-manager's manual workflow proves too slow. In that case, Boxes could become the pilot app if its permission set is narrowed and the GNOME integration gaps are acceptable.
- Boxes is repackaged with a permission set that excludes `--filesystem=host` and uses only the needed directories and the libvirt socket. That would remove the main objection to Boxes and could make it the better pilot app.
- The Flathub build for virt-manager is unavailable, broken, or pinned to a runtime that the image cannot support. Boxes would be the fallback.
- A future app or a host helper provides a cleaner integration than either candidate. The pilot should revisit the choice if that happens.

## Flatpak permissions and host commands

### virt-manager manifest finish-args

The Flathub manifest pins these finish arguments. They are the source of the permission findings.

```text
--device=all
--filesystem=xdg-documents
--filesystem=xdg-download
--filesystem=xdg-music
--filesystem=xdg-pictures
--filesystem=xdg-public-share
--filesystem=xdg-videos
--filesystem=/run/libvirt
--filesystem=xdg-run/libvirt
--filesystem=~/.ssh
--socket=ssh-auth
--env=PATH=/app/bin:/usr/bin:/app/lib/extensions/bin
--own-name=org.virt-manager.virt-manager
--share=ipc
--share=network
--socket=fallback-x11
--socket=pulseaudio
--socket=wayland
--talk-name=org.freedesktop.secrets
--talk-name=org.kde.StatusNotifierWatcher
```

The manifest does not include `--socket=system-bus`, `--talk-name=org.libvirt`, `--filesystem=host`, or a `flatpak-spawn` wrapper. Those absences are important. The app is expected to use the local libvirt Unix socket, not a system D-Bus name, and not a host command bridge.

### Permission notes

| Permission | Purpose | Pilot note |
| --- | --- | --- |
| `--device=all` | Exposes all host devices to the sandbox, including `/dev/kvm` and USB devices. | Needed for USB redirection and some direct device use. It is broad. Test with SELinux enforcing. If the pilot does not need USB, a narrower device permission may be possible after the baseline. |
| `--filesystem=xdg-documents`, `xdg-download`, `xdg-music`, `xdg-pictures`, `xdg-public-share`, `xdg-videos` | Common folders for ISOs, media, and shared files. | Put ISOs and pilot files in one of these folders. This is the safe way to give the app file access without a whole-host grant. |
| `--filesystem=/run/libvirt` | The system libvirtd Unix socket and its directory. | This is the key host integration for the system instance. Test `qemu:///system`. If the socket path differs on the test host, record the exact path and add the narrowest override. |
| `--filesystem=xdg-run/libvirt` | The session libvirtd Unix socket and its directory. | This is for `qemu:///session`. The virt-manager README says the user session needs the QEMU extension. The pilot should use the system instance and treat this permission as available but not the primary path. |
| `--filesystem=~/.ssh` | SSH configuration and keys for remote libvirt connections. | Security relevant. The README says the app has full access to `~/.ssh` and describes an override to persist `.ssh` in the app directory or use an SSH agent. The pilot should use a test key or the SSH agent, not a personal key, until the permission is minimized. |
| `--socket=ssh-auth` | The SSH agent socket. The README says the default is the `xdg-run/ssh-auth` location used by gnome-keyring's SSH agent. | If the test host does not use that agent, force the agent socket to that directory or add a narrow filesystem permission. The README warns not to bind-mount the socket directly. |
| `--socket=fallback-x11`, `--socket=wayland`, `--socket=pulseaudio`, `--share=ipc`, `--share=network` | Display, audio, inter-process communication, and network. | Standard desktop integration. The app needs Wayland or X11 fallback and audio for the guest console. |
| `--talk-name=org.freedesktop.secrets` | Secret Service access for VM passwords and tokens. The manifest comment says virt-manager fetches secrets over D-Bus without importing libsecret. | Test the host Secret Service owner. The image has gnome-keyring as the only Secret Service backend in its current package set, but the pilot host may differ. If no Secret Service is available, VM password storage may fail or fall back. |
| `--talk-name=org.kde.StatusNotifierWatcher` | StatusNotifierWatcher and notification support. The manifest has a TODO about notifications. | Optional for core VM work. If the host has no StatusNotifierWatcher, the app should degrade. Test that VM start and stop still work without it. |
| `--env=PATH=/app/bin:/usr/bin:/app/lib/extensions/bin` | The app's PATH for bundled tools and the QEMU extension. | This is not host command access. The paths are inside the Flatpak sandbox. It does not expose host `/usr/bin`. |
| `--own-name=org.virt-manager.virt-manager` | Single-instance D-Bus name. | Not a host integration. |

### Sandbox versus host integration

The sandbox can do these things:

- Connect to the local libvirtd Unix socket through the explicit `/run/libvirt` and `xdg-run/libvirt` permissions.
- Define, start, stop, and inspect VM domains through libvirt.
- Read ISOs and media from the exposed common folders.
- Use the guest console through Wayland or the X11 fallback, and audio through PulseAudio.
- Access the Secret Service and the StatusNotifierWatcher for the features those services provide.

The sandbox cannot do these things:

- Run the host `/usr/bin/qemu-system-x86_64` binary directly. The host `libvirtd` runs QEMU for the system instance. The sandbox's `--device=all` exposes devices, but it does not replace the host daemon or the host QEMU install.
- Run host `virsh` or `virt-install` unless the app calls them through `flatpak-spawn` or a host helper. The manifest has neither. The README's suggestion to use the sandboxed Bash for CLI tools is a convenience note, not a proof that the CLI tools are bundled. Treat host `virsh` and `virt-install` as host-side or optional tools.
- Access arbitrary host paths. The manifest does not include `--filesystem=host` or `/var/lib/libvirt/images`. The default libvirt image pool is managed by libvirtd. A custom pool or an ISO outside the exposed folders needs a narrow `flatpak override`.
- Use the unprivileged user session without the QEMU extension. The user session path requires `org.virt_manager.virt_manager.Extension.Qemu`. The README says virtiofsd directory passthrough is not supported with unprivileged user session connections. The pilot should avoid that path.

The host commands the app causes are different from the commands it must have in its own PATH. For the system instance, the host `libvirtd` runs `qemu-system-x86_64`, and the host may run `virtiofsd` for a shared directory and `qemu-img` for image operations. The app itself talks to libvirt over the Unix socket. The P2 host stack supplies the daemon, KVM support, the default network, Virtiofsd, and the guest agent. The app does not need the host `virt-install` package. The host `libvirt-client` package provides `virsh` for host-side inspection and troubleshooting.

### Disk images and shared directories

The virt-manager system connection normally uses `/var/lib/libvirt/images` as the default storage pool. The Flatpak manifest does not expose that directory. The app can still use the default pool for a system VM because libvirtd creates and manages the image. The app does not need direct read or write access for every operation, but it may need access depending on the operation and the storage backend. Test the default pool and record the exact result.

For an ISO, put the image in an exposed folder such as `~/Downloads` or `~/Documents`. The app can read it. The host QEMU process must also be able to read it. If the ISO is readable only by the user, the libvirt or QEMU process may fail. Test the permissions and, if needed, copy the ISO to a location with the right access or use a libvirt ISO pool with the correct labels and permissions.

For a custom disk pool, create a user-owned directory and a libvirt storage pool. If the directory is outside the exposed common folders, add a narrow `flatpak override --filesystem=<path>` for the app. The override is per-user and is not part of the manifest. Document the exact override in the pilot notes.

For a shared directory, use virtiofs. The host runs `virtiofsd` from the P2 stack. The app must be allowed to access the host directory through an exposed folder or a narrow override. The guest needs a virtiofs driver. The QEMU user session has a documented virtiofsd limitation, so use the system instance. If virtiofs is not available, test 9p or SPICE folder sharing and record the fallback.

### GNOME Boxes permissions for comparison

The Boxes manifest uses a different permission style:

```text
--share=ipc
--socket=fallback-x11
--socket=wayland
--socket=pulseaudio
--share=network
--device=all
--system-talk-name=org.freedesktop.timedate1
--talk-name=org.gnome.ControlCenter
--talk-name=org.gnome.Settings
--filesystem=xdg-run/dconf
--filesystem=~/.config/dconf:ro
--filesystem=host
--talk-name=ca.desrt.dconf
--env=DCONF_USER_CONFIG_DIR=.config/dconf
```

The important differences are:

- `--filesystem=host` gives the sandbox the host filesystem. That is the main reason Boxes is not the first pilot app.
- `--device=all` is also present. It exposes all host devices.
- The app has GNOME-specific talks and dconf access. It does not explicitly expose `/run/libvirt` or `xdg-run/libvirt`; it relies on `--filesystem=host` for host socket and path access.
- The manifest bundles QEMU 7.2.0 and libvirt 11.7.0, so it has an in-sandbox QEMU path. That changes the host-command analysis. The pilot would have to test both the host system daemon path and the bundled session path.
- The app's manifest does not document whether the pilot should use the host libvirtd or a bundled session daemon. That is a research gap.

If Boxes is used later, the first design step would be to replace `--filesystem=host` with the specific directories the pilot uses. Without that, the broad grant is a security regression for a minimal image.

## Host stack: P2 minimum and P3 full

### P2 minimum

The P2 minimum from the handoff and the decisions document is:

| Package | Role |
| --- | --- |
| `qemu-kvm` | KVM acceleration and the QEMU/KVM package surface. |
| `qemu-guest-agent` | Guest agent for host-guest commands, file operations, and guest lifecycle support. |
| `libvirt-client` | libvirt client library and `virsh` for host-side inspection and troubleshooting. |
| `libvirt-daemon-kvm` | The libvirt daemon with the KVM/QEMU driver. |
| `libvirt-daemon-config-network` | The default libvirt network and its NAT/dnsmasq configuration. |
| `virtiofsd` | The shared-directory daemon for virtiofs. |

The P2 stack also needs a host with `/dev/kvm`, virtualization enabled in the firmware or hypervisor, a usable libvirt group or polkit policy, SELinux support, a storage pool, and a way to reach the host from the Flatpak sandbox. The handoff says to keep the libvirt daemon off by default. The pilot should start it on a disposable test host, not in the Meja image.

### P3 full stack

The P3 full stack from the handoff is:

| Package | Role |
| --- | --- |
| `waypipe` | Wayland proxy over SSH for remote display. |
| `spice-vdagent` | SPICE guest agent for clipboard, folder sharing, resize, and related integration. |
| `open-vm-tools` | VMware guest tools. |
| `hyperv-daemons` | Hyper-V guest services. |

The P3 stack is for the full VM and guest-agent use case. The pilot should not add it. The P2 stack is the minimum for a local system-instance VM with a shared directory and guest-agent file operations. Clipboard may need a guest-side SPICE agent or a P3 host package. If the pilot finds that it cannot meet the clipboard or file-transfer criteria with P2 only, record the gap and make a separate P3 decision. Do not add P3 silently to make the test pass.

### P2/P3 boundary in this pilot

The pilot's success criteria are:

- One app, one tiny guest.
- `/dev/kvm` is visible and KVM acceleration is used, not TCG.
- The libvirt system socket works and the app can list and connect to `qemu:///system`.
- A disk image can be created and the guest can boot.
- A shared directory works with virtiofs or a documented fallback.
- Clipboard or file transfer works with a P2 component or a guest-side component. If it needs P3, record that as a P3 requirement.
- The host and image can be returned to their prior state.

If a test requires `waypipe`, `spice-vdagent`, `open-vm-tools`, or `hyperv-daemons`, the pilot has crossed the P3 boundary. That is a finding, not a reason to add the package in the same step.

## Shared directory, clipboard, and file-transfer test plan

| Test | Setup | Steps | Expected | P2/P3 |
| --- | --- | --- | --- | --- |
| Shared directory | P2 `virtiofsd`, a Linux guest with a virtiofs driver, a host directory in an exposed folder or a narrow override, and the system libvirt instance. | Add a virtiofs share to the guest. Write a file from the host and read it in the guest. Write a file from the guest and read it in the guest. Check permissions, case sensitivity, and a subdirectory. | The file appears on both sides and survives a VM stop and start. Permissions and mount options are recorded. If virtiofs fails, test 9p or SPICE folder sharing and record the fallback. | P2 for virtiofsd. The guest driver may be part of the guest image. |
| Clipboard | A Linux guest with a SPICE guest agent if available. The host P2 stack does not include `spice-vdagent`; the P3 stack includes it. | Use the VM console. Copy text in the host and paste it in the guest. Copy text in the guest and paste it in the host. Try a larger text value and a non-ASCII value. | Clipboard works when the guest agent and the host side support it. If the guest lacks the agent, record the gap. Do not claim clipboard works from P2 alone. | P2 if the guest has its own agent. P3 `spice-vdagent` if the host or guest needs the package. |
| File transfer, method one | P2 `qemu-guest-agent` and a guest with the agent running. | Use the app or the host guest-agent interface to transfer a small text file and a larger binary file. Compare SHA-256 sums on both sides. | The file transfers and the checksums match. Record any size or permission limits. | P2. |
| File transfer, method two | P2 `virtiofsd` and a shared directory. | Transfer the same small and large files through the shared directory. Compare checksums. | The files transfer and the checksums match. Record mount and permission behavior. | P2. |
| File transfer, method three | P3 `spice-vdagent` or a SPICE webdav/remotedesktop path. | If the pilot uses a SPICE file-transfer path, transfer a small and a large file and compare checksums. | The file transfers and the checksums match. This path is outside the P2 minimum. | P3. |
| Integration with the app | The chosen app's UI and the host and guest tooling. | Use the app's own shared-folder, clipboard, and transfer controls. Record which method the app exposes and whether it matches the host and guest tests. | The app can perform at least one shared-directory or file-transfer operation without a host shell workaround. If it cannot, record the gap and the fallback. | P2 for the core path. P3 if the app's path needs a P3 component. |

The test plan should use one tiny Linux guest for the first pass. A small cloud image or a minimal installation is enough. Record the guest OS, version, architecture, RAM, disk size, and the exact app version. Use a disposable host or a disposable VM so that libvirt, storage pools, and network configuration can be changed and rolled back.

## Risk: the sandbox cannot reach the host QEMU or libvirt socket

The main integration risk is that the Flatpak sandbox cannot reach the host libvirt socket or the host QEMU path. The manifest includes the socket directories, but that is not the same as a working connection.

The known failure modes are:

- The socket path is different from `/run/libvirt/libvirt-sock` or the session path under `xdg-run/libvirt`. The manifest includes both, but the test host may use a different libvirt build or a modular daemon layout.
- The app uses the system bus or the `org.libvirt` D-Bus name instead of the Unix socket. The manifest does not include `--socket=system-bus` or `--talk-name=org.libvirt`, so a D-Bus-only path would fail. The normal system and session connections use the Unix socket, but the pilot must confirm which URI the app selects.
- Polkit authentication blocks a privileged operation. The virt-manager README notes that polkit rules cannot work entirely in the sandbox and that polkit helpers should be available on the host. The pilot must test a read-only connection and a start/stop operation. If the host has no polkit agent, the app may fail at the first privileged action.
- SELinux denies access to the libvirt socket, the QEMU process, or the shared directory. The image has SELinux support. The pilot must run with SELinux enforcing and check for AVC denials in the audit log. A denial that appears only in the sandbox is an integration problem, not a guest problem.
- The host `libvirtd` is not running, is not enabled, or is using a different URI. The handoff says to keep the daemon off by default. The pilot starts it on a test host and records the exact command and socket path.
- The app uses the user session and does not have the QEMU extension. The README is explicit that the user session needs the extension. The pilot should use the system instance. If the app defaults to the session URI, the pilot must change the connection URI or install the extension and accept the virtiofsd limitation.
- The app starts QEMU inside the sandbox instead of using the host daemon. The manifest does not bundle QEMU for virt-manager, so this should not happen on the system path. If it does, the app is using the user-session path and the QEMU extension is missing.
- The shared directory is not accessible to the host `virtiofsd` or the QEMU process because the app or the host directory permissions are wrong. The sandbox permission and the host permission are separate. Test both.

The fallback order is:

1. Fix the connection URI and the socket path. Use `qemu:///system` and confirm `/run/libvirt/libvirt-sock`. Check the app's connection settings and the host logs.
2. Use a narrow host helper. A small helper service or script can perform the privileged libvirt operation and expose a narrow interface to the sandbox. The helper should not give the sandbox a general shell. This is a host-side change and needs its own security review.
3. Use `flatpak-spawn --host` only if the app supports it and the command surface is narrow. The app manifest does not include a `flatpak-spawn` wrapper today. A wrapper would be a host integration and a new permission surface. It should be a last resort before a different app.
4. Use a different app. GNOME Boxes is the runner-up, but its `--filesystem=host` is too broad. A different Flatpak VMM app with a documented host socket permission would be the next choice. If no Flatpak app works, the pilot can run the VMM outside the sandbox as a host application, but that changes the pilot question.
5. If none of the above works, stop and record the finding. Do not add the full VM stack or enable the image's libvirt service to work around a sandbox integration problem. The pilot is meant to find out whether this integration path is viable.

## Test matrix from the handoff

The handoff checklist has four items. The table below maps those items to the test IDs and adds the details the pilot needs.

| Handoff item | Test IDs | What the pilot must record |
| --- | --- | --- |
| Choose one Flatpak VMM app and one tiny guest. Record the host commands the app needs. | V1, V14 | The app ID, version, runtime, the one tiny guest, the guest OS, and the host commands the app causes. |
| Add the minimum P2 host stack: QEMU/KVM, libvirt, the default network, Virtiofsd, and the guest agent. | V2, V3, V4, V9 | The exact P2 package set, the daemon start method, the default network, the Virtiofsd path, and the guest agent path. |
| Test `/dev/kvm`, the libvirt socket or D-Bus name, disk image paths, a shared directory, and clipboard or file transfer. | V2, V3, V4, V5, V6, V7, V8 | The KVM evidence, the socket or D-Bus result, the disk image path and permissions, the shared-directory result, and the clipboard or file-transfer result. |
| Do not add the full VM and guest-agent stack. | V9, V10 | The P2-only result, any P3 requirement, and the cleanup state. |

### Detailed matrix

| ID | Test | Setup | Steps | Expected | Stack |
| --- | --- | --- | --- | --- | --- |
| V1 | Install the app and confirm the runtime | Test host with Flatpak and a Flathub remote. No app installed yet. | Add the Flathub remote if it is not present. Install `org.virt_manager.virt-manager`. Launch it. Record the app version, runtime, and any first-run permission or connection error. | The app launches and shows the connection dialog. No missing runtime or permission error blocks the first screen. | None for the install. P2 for the first VM. |
| V2 | Check `/dev/kvm` and virtualization | Host with virtualization. The build machine in this spike has no `/dev/kvm`. | Check `ls -l /dev/kvm`, the CPU virtualization flag in `/proc/cpuinfo`, and the host virtualization detection. Use `virt-host-validate` or `kvm-ok` if installed. | The KVM device is present and the CPU exposes virtualization. If the host is a container or a VM without nested KVM, record that the test needs a real KVM host. | P2 prerequisite. |
| V3 | Start libvirtd and test the system socket | Disposable test host. P2 packages installed. libvirtd stopped by default before the pilot. | Start `libvirtd` or `virtqemud` in the test configuration. Check `/run/libvirt/libvirt-sock`. Run `virsh -c qemu:///system list`. Connect the app to the same URI. | The daemon responds. The app lists the connection and can read the node and pool list. The socket path is recorded. | P2. |
| V4 | Check the libvirt D-Bus name and the session socket | Same host. | Check the system D-Bus name if present. Check `xdg-run/libvirt` and the session URI. Connect the app to `qemu:///session` in a separate test. | The system socket is the primary path. The session path either works with the QEMU extension or documents the extension requirement. The manifest does not need a system bus or `org.libvirt` talk for the system path. | P2 for the system path. P3 or the QEMU extension for the session path. |
| V5 | Create and boot a tiny guest | P2 host. One tiny Linux guest. A small disk and an ISO in an exposed folder. | Create a domain with a small disk. Start it. Confirm the guest boots and the console is reachable. Stop it. Check the disk image path and permissions. Test a second boot. | The guest boots with KVM acceleration. The disk image is created where expected. The app can start and stop the domain. The path and permissions are recorded. | P2. |
| V6 | Shared directory | P2 `virtiofsd`. A host directory in an exposed folder or a narrow override. A Linux guest with a virtiofs driver. | Add a virtiofs share. Write and read files in both directions. Test a subdirectory and a file with non-ASCII characters. Stop and restart the VM and repeat. | Files appear on both sides and survive a restart. Permissions and mount options are recorded. If virtiofs fails, test 9p or SPICE folder sharing and record the fallback. | P2. |
| V7 | Clipboard | A Linux guest with a SPICE guest agent if available. | Copy text in the host and paste it in the guest. Copy text in the guest and paste it in the host. Try a non-ASCII value. | Clipboard works when the guest agent and host side support it. If not, record the gap. Do not claim P2 alone provides clipboard. | P2 with a guest agent. P3 `spice-vdagent` if the package is needed. |
| V8 | File transfer | P2 guest agent and P2 Virtiofsd. The same tiny guest. | Transfer a small text file and a larger binary file through the guest agent and through the shared directory. Compare SHA-256 sums. Test the app's own transfer control if it has one. | The files transfer and the checksums match. Record which method the app exposes and any size or permission limit. | P2. P3 if the only working path needs `spice-vdagent`. |
| V9 | P2-only boundary | The full matrix with only the P2 stack. | Run V1 through V8 without adding P3 packages. Record any test that needs `waypipe`, `spice-vdagent`, `open-vm-tools`, or `hyperv-daemons`. | The core VM, disk, shared-directory, and guest-agent file-transfer tests pass. Any clipboard or transfer gap that needs P3 is recorded as a P3 requirement. | P2 only. P3 findings are recorded, not installed. |
| V10 | Cleanup and rollback | The disposable test host. | Remove the app and its overrides. Stop and disable the test libvirt daemon. Remove the test storage pool and disks. Verify the host returns to its prior state. Verify the Meja image and manifest are unchanged. | No leftover VM, pool, network, or enabled libvirt service on the test host. The image and manifest are unchanged. | P2. |
| V11 | Permission minimization | The working system-instance test. | Start with the manifest permissions. Try removing unnecessary ones, such as `--device=all` if USB is not used, `~/.ssh` if there is no remote, and the StatusNotifierWatcher talk if notifications are not needed. | Record the minimum working permission set. Any removal that breaks a core feature is kept and documented. | P2. |
| V12 | SELinux and polkit | The disposable test host with SELinux enforcing and a polkit agent if available. | Check for AVC denials when the app connects, starts a VM, and uses a shared directory. Test a privileged operation with and without a polkit agent. | The working path is documented. If SELinux or polkit blocks the sandbox, record the denial and the fallback. Do not disable SELinux as the pilot answer. | P2. |
| V13 | Connection URIs | The disposable test host. | Test `qemu:///system`, `qemu:///session`, and a remote URI if the pilot includes one. | The system URI works. The session URI either works with the QEMU extension or documents the limitation. The remote path is documented if tested. | P2 for the system path. P3 or the QEMU extension for the session path. |
| V14 | One app, one guest, reproducible record | The pilot start. | Record the app ID and version, the runtime, the guest OS and version, the architecture, the RAM, the disk size, the host kernel, and the exact commands. | Another engineer can repeat the test from the record. | P2. |

## Recommendation: when to add the P2 host stack

Do not add the P2 host stack to the Meja manifest or the `meja:test` image now. The pilot is not started. The image should stay at 225 contract packages and keep the VM stack out.

The app choice and the permission set are now confirmed enough for a disposable test host. The next step is to add the P2 stack to that test host, not to the image. That follows the rule in the task: add the P2 stack after the app is chosen and the permissions are confirmed. Both conditions are met for virt-manager. If the pilot shows a different app or a different permission need, stop and revise before adding packages.

The P2 stack is the minimum. The P3 stack stays deferred. If the pilot needs `waypipe`, `spice-vdagent`, `open-vm-tools`, or `hyperv-daemons`, record the gap and make a separate decision. The pilot can use a guest-side SPICE agent for clipboard or a shared directory for file transfer, but it should not add P3 just to make the test pass.

The next unit should also decide the remote and runtime policy. The image has Flatpak 1.19.0 but no Flathub remote and no apps. The pilot needs the Flathub remote on the test host, not in the image, unless the project later decides to preinstall the app. The app set, remote, and runtime policy remain a separate workstream.

## Status

The pilot is NOT started. No host stack was added. No libvirt daemon was enabled. No VM was started. The manifest and the `meja:test` image are unchanged. This commit adds only the two Markdown files for the spike.
