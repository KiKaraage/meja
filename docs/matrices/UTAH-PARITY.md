# Utah parity matrix for Meja: non-GNOME components

Status: batches 1, 2a, the U5a security tools, the U7 IBus and input set, the U10 `sudo-rs` package, and the GDM and GNOME removal are implemented and verified. The oo7 replace is merged to main at `a6bc989`: the image passes the headless suite, and a spare-disk boot test proved the console login, wrong-password rejection, the Secret Service, the portal name, and gnome-keyring migration. That boot found a PAM helper ordering defect that still blocks automatic unlock, so a graphical login and a rollback test are still owed. Date: 2026-12-07. Scope: Meja's runtime image and the non-GNOME part of Utah's package contract. This is a package matrix, not a functional test report.

The machine-readable appendix is [`utah-parity.tsv`](utah-parity.tsv). It has one row for every Utah contract package. The inputs are [`utah-rpms.txt`](utah-rpms.txt) and [`meja-rpms.txt`](meja-rpms.txt). The generator is [`scripts/utah-parity.py`](../scripts/utah-parity.py).

## 1. What this matrix is for

Meja is a DEsk image on wlroots 0.18. Utah is a GNOME image on a newer stack. They do not share a desktop. The useful parity target is the non-GNOME operating-system surface: firmware, networking, audio, printing, input methods, security, media, virtualisation, power, storage, command-line tools, fonts, and the service and configuration packages around them.

This matrix does not ask Meja to become GNOME. It asks: for each non-GNOME component Utah ships, does Meja provide it, where would it come from, and what is the cheapest safe way to close the gap.

In scope:

- Utah's `[parity]`, `[hardware]`, `[services]`, and non-GNOME `[base]` packages.
- The non-GNOME `[factory].parity` packages.
- Configuration packages that configure non-GNOME services. Most `dakota-config-*` packages qualify. The GNOME extension-specific one does not.
- The five `[unavailable]` names, recorded as documented debt rather than gaps.

Out of scope:

- The GNOME desktop stack: `gnome-shell`, `mutter`, `gnome-session`, `gnome-control-center`, `gtk4`, `libadwaita`, `nautilus`, and related packages.
- GNOME apps and accessibility front ends: `orca`, `papers-*`, `gnome-disk-utility`, `gnome-epub-thumbnailer`, and `speech-dispatcher`. They are recorded as GNOME-adjacent, not as non-GNOME gaps.
- Build-time tools that exist to build GNOME extensions: `meson`, `sassc`, `dbus-devel`, `glib2-devel`, `gcc`, `make`, and the rest of the build closure.
- Any package that needs a Fedora runtime repository. Meja does not enable one.

### 1.1. Scope decisions

These are the owner's decisions for the next matrix pass.

- Flatpak is in scope. The P1 packages are `flatpak` and `flatpak-spawn`. The app set, remote, runtime policy, and preinstall hooks are a separate workstream.
- Start with PulseAudio. The PipeWire migration is P3. The P1 PipeWire diagnostics remain P1 because they are diagnostics, not the server.
- Containers are first-class. The P1 packages are `buildah`, `distrobox`, `toolbox`, and `systemd-container`. The minimum VM host stack for a Flatpak VMM pilot is P2. The full VM and guest-agent stack is P3.
- Multilingual input is in scope, starting with IBus. The P1 stack is the IBus framework integration, `ibus-gtk4`, `ibus-typing-booster`, `emoji-picker`, and the Korean, Japanese, and Chinese engines. Confirm the first language list. Fcitx is P3.
- `kanata`, `ydotool`, and `brltty` are P1.
- The auth packages are P1: `fprintd`, `fprintd-pam`, `tpm2-tools`, `pcsc-lite`, `pcsc-lite-ccid`, `opensc`, `pkcs11-helper`, `pam-u2f`, `pamu2fcfg`, `fido2-tools`, and the GnuPG utilities.
- `sudo-rs` is P1 and ships beside GNU `sudo`, as Utah ships both. The image keeps GNU `sudo` and `/usr/bin/sudo`. The package is present. Container tests and a TCG spare-disk boot prove the wheel policy, the PAM service mapping, the sudoers drop-in, and wrong-password rejection. A human graphical login is not separately tested.
- `oo7-daemon`, `oo7-portal`, `oo7-cli`, and `pam_oo7` are P1. This is a Secret Service redesign, not a package add. It needs PAM and portal configuration. The image has them present and wired. The spare-disk boot test proved the login, the Secret Service, and migration, and found the helper ordering defect.
- Meja bundles Podman and containerd, like Utah and Dakota. The matrix does not list `containerd` because it is not a Utah contract package; it is part of Meja's runtime bundle. The P1 container set is the container toolchain, not containerd.
- VMM from Flatpak is a pilot. The minimum VM host stack is P2: QEMU/KVM, libvirt, the default network, Virtiofsd, and the guest agent. The full VM and guest-agent stack is P3. The VMM Flatpak app and its permission set are still open.
- Implementation status: batches 1, 2a, the 15-package U5a security wave (130 plus 6 plus 15), and the 16-package U7 IBus and input wave are implemented and verified. The image manifest includes them, and this matrix reflects the built image. U10 adds the `sudo-rs` package beside GNU `sudo`. The next implementation pull requests are the greetd login stack and the VMM Flatpak pilot. The Flatpak app set, remote, and runtime policy are still a separate workstream.

## 2. How the numbers were measured

The measurements are snapshots, not a live query. They are reproducible with the commands in this section.

| Item | Source | Count |
| --- | --- | ---: |
| Meja runtime image | `localhost/meja-gnome:test`, image ID `21ade72b6093` | 1128 packages |
| Utah runtime image | `ghcr.io/projectbluefin/utah:testing@sha256:dca043cffd1fd97646cc609916369539cad0ea39309e4c9de7ca937fb621ba02` | 1,544 packages |
| Shared package names | set intersection | 1147 |
| Utah-only package names | set difference | 397 |
| Meja-only package names | set difference | 44 |
| Utah contract rows | manifests, including 5 unavailable | 444 |
| Utah installable contract rows | manifests, excluding 5 unavailable | 439 |
| Meja image contract rows | packages present in the Meja image | 255 |
| Utah contract gaps | absent from the Meja image | 184 |
| Non-GNOME runtime rows | not GNOME, not build-time, not unavailable | 382 |
| Non-GNOME runtime present | in the Meja image | 241 |
| Non-GNOME runtime gaps | absent from the Meja image | 141 |
| Non-GNOME runtime P1 gaps | first wave after the scope decisions | 1 |
| Non-GNOME runtime P2 gaps | second wave | 122 |
| Non-GNOME runtime P3 gaps | deferred or decision-gated | 18 |

The package availability check uses the real repodata, not the manifests:

- Hummingbird `public-hummingbird-x86_64-rpms`: 38,940 package names.
- Pinned `utah-packages` factory: 2,943 package names.
- Of the 439 installable Utah contract packages, 103 are in Hummingbird, 342 are in the factory, and 6 are in both. That is 97 Hummingbird-only, 336 factory-only, and 6 shared. None is missing from both repositories.
- The five unavailable names are `anaconda-live`, `firefox`, `grub2-efi-x64-cdboot`, `ibus-rime`, and `slitherer`.

The important result is that every non-GNOME gap is available from a repository Meja already enables. The first pass is a manifest and conflict problem, not a source-build problem. The packages Meja builds itself (`libseat`, `wlroots0.18`, `desk`, `libdisplay-info03`, the portal backend, `grim`, `slurp`, and the fonts) stay on the Meja build path.

## 3. Component matrix

The table covers the 382-package non-GNOME runtime surface. P1 is the remaining first wave after the scope decisions. P2 is a feature area that may need a scope decision. P3 is deferred or optional. The package-level detail is in [`utah-parity.tsv`](utah-parity.tsv).

| Component | Runtime | Present | Gap | P1 gap | P2 gap | P3 gap |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Firmware and microcode | 11 | 11 | 0 | 0 | 0 | 0 |
| Networking | 54 | 32 | 22 | 0 | 22 | 0 |
| Audio and Bluetooth | 33 | 27 | 6 | 0 | 6 | 0 |
| Printing and scanning | 32 | 27 | 5 | 0 | 5 | 0 |
| Input, remap, and accessibility | 18 | 16 | 2 | 0 | 1 | 1 |
| Security and smartcard | 25 | 23 | 2 | 0 | 2 | 0 |
| Media, codecs, and GPU | 10 | 9 | 1 | 0 | 0 | 1 |
| Containers | 4 | 4 | 0 | 0 | 0 | 0 |
| Virtual machines and guest agents | 10 | 0 | 10 | 0 | 6 | 4 |
| File systems and storage | 17 | 5 | 12 | 0 | 10 | 2 |
| Power, sensors, and monitoring | 29 | 6 | 23 | 1 | 22 | 0 |
| Base, boot, and system | 30 | 22 | 8 | 0 | 6 | 2 |
| Command-line tools | 48 | 35 | 13 | 0 | 13 | 0 |
| Fonts and languages | 16 | 16 | 0 | 0 | 0 | 0 |
| Configuration and service files | 23 | 0 | 23 | 0 | 22 | 1 |
| Desktop integration and applications | 15 | 5 | 10 | 0 | 5 | 5 |
| Device and peripheral support | 7 | 3 | 4 | 0 | 2 | 2 |
| **Total** | **382** | **241** | **141** | **1** | **122** | **18** |

The largest gaps are power and monitoring (23), configuration and service files (23), networking (22), input, remap, and accessibility (2), and command-line tools (13). The smallest are media and GPU (1), firmware and microcode (0), and fonts and languages (0).

## 4. First wave

The first wave is now 5 packages. Batch 1 closed 132 of the original 174 P1 gaps: 130 manifest additions and two dependency contracts, `pkcs11-helper` and `xmlsec1`. Batch 2a closed six Flatpak and container packages. The U5a security wave closed 15 P1 packages: the fingerprint, TPM, smartcard and CCID, FIDO2 and U2F, GnuPG and crypto, and PAM askpass tools. Buildah also pulled capstone as a dependency, closing one P2 gap. The U7 IBus and input wave added 16 packages and closed 15 P1 gaps: the IBus framework and GTK module, the Korean, Chinese, and Japanese engines, the remappers, the accessibility tool, and the m17n data. The sixteenth package, the `ibus-mozc` engine bridge, was an unprioritized row that the matrix had classified as GNOME. It is now an Input package and is present. U10 added `sudo-rs` beside GNU `sudo` and closed the last `sudo` P1 gap. The remaining 1 is `power-profiles-daemon`. The four `oo7` packages are present and wired to PAM and the portal on main at `a6bc989`, and the image passes the headless suite. A spare-disk boot test proved the console login, wrong-password rejection, the Secret Service, the portal name, and migration. It also found that the PAM helper and the daemon start in the wrong order, so automatic unlock fails in the plain login sequence. A graphical login, a portal app-id secret read, and a rollback test are still owed. Flatpak and containers are closed for package adds. Flatpak still needs an app policy. `sudo-rs` ships beside GNU `sudo`; it is a coexistence package, not a swap. `oo7` is a Secret Service redesign. IBus needs configuration and testing. Those items are P1 because the scope is approved, not because they are simple package adds.

The P1 lists are grouped by component. Package names are the exact RPM names. The action map is in the TSV. The Base row includes `flatpak`, `flatpak-spawn`, and `sudo-rs`. The Flatpak subsection is a subset of that row. The totals use the component table, not a sum of the subsection headings. A subsection that says "closed by batch 1" has no remaining P1 gaps; its list is the historical P1 set, not a work list.

### Firmware and microcode

All 11 packages are P1 and are closed by batch 1. Batch 1 added them to `[hardware]`.

`alsa-firmware`, `alsa-sof-firmware`, `alsa-tools-firmware`, `intel-vsc-firmware`, `iwlegacy-firmware`, `iwlwifi-dvm-firmware`, `iwlwifi-mld-firmware`, `iwlwifi-mvm-firmware`, `libertas-firmware`, `linux-firmware`, `microcode_ctl`.

### Networking

All 23 packages are P1 and are closed by batch 1. Batch 1 added the NetworkManager plugins and the VPN clients, including `tailscale`, to `[desk]`.

`ModemManager`, `NetworkManager-bluetooth`, `NetworkManager-config-connectivity-fedora`, `NetworkManager-openconnect`, `NetworkManager-openconnect-gnome`, `NetworkManager-openvpn`, `NetworkManager-openvpn-gnome`, `NetworkManager-tui`, `NetworkManager-wwan`, `avahi-tools`, `bind-utils`, `firewall-config`, `iptables-nft`, `libnma`, `libpcap`, `openconnect`, `openvpn`, `ppp`, `stoken-libs`, `tailscale`, `vpnc`, `vpnc-script`, `wireguard-tools`.

### Fonts and languages

All 15 packages are P1 and are closed by batch 1. Batch 1 added them to `[desk]` or a new `[fonts]` section. The CJK variable fonts, Arabic faces, math fonts, symbol fonts, and language packs fix missing-glyph boxes in chats, web content, and system labels.

`abattis-cantarell-fonts`, `default-fonts-core-emoji`, `default-fonts-core-mono`, `default-fonts-core-serif`, `google-noto-naskh-arabic-vf-fonts`, `google-noto-sans-arabic-vf-fonts`, `google-noto-sans-math-fonts`, `google-noto-sans-mono-vf-fonts`, `google-noto-sans-symbols-2-fonts`, `google-noto-serif-cjk-vf-fonts`, `google-noto-serif-vf-fonts`, `langpacks-en`, `langpacks-fonts-en`, `nerd-fonts-symbols`, `stix-fonts`.

### Command-line tools

All 31 packages are P1 and are closed by batch 1. Batch 1 added them to `[desk]`. This is the broadest perceived-parity win for the least runtime risk.

`attr`, `bash-completion`, `bc`, `bzip2`, `git-credential-libsecret`, `git-lfs`, `hostname`, `htop`, `lz4`, `lzip`, `man-db`, `man-pages`, `nano`, `nano-default-editor`, `pinfo`, `pv`, `python-unversioned-command`, `python3-charset-normalizer`, `python3-idna`, `python3-pip`, `rsync`, `sqlite`, `tmux`, `tree`, `vim-enhanced`, `wget2`, `wget2-wget`, `xxd`, `xxhash`, `xz-lzma-compat`, `zip`.

### Audio and Bluetooth

All 17 packages are P1 and are closed by batch 1. Batch 1 added the ALSA tools, PipeWire diagnostics, the BlueZ printer backend, the media thumbnailers, and the VA-API and camera utilities to `[desk]`. These are diagnostics and codec support. They do not switch Meja from PulseAudio to PipeWire. That migration is P3.

`alsa-ucm`, `alsa-ucm-utils`, `alsa-utils`, `bluez-cups`, `gst-thumbnailers`, `gstreamer1-plugin-openh264`, `intel-gmmlib`, `libcamera-tools`, `libcamera-v4l2`, `libva-intel-media-driver`, `libva-utils`, `pipewire-config-raop`, `pipewire-libs-extra`, `pipewire-utils`, `pulseaudio-utils`, `totem-pl-parser`, `v4l-utils`.

### Base, boot, and system

The Base row has 11 P1 packages. Eight are core base packages and are closed by batch 1. Batch 1 added `dbus-daemon`, `dbus-tools`, `dnf5daemon-server`, `plymouth`, `systemd-boot-unsigned`, `systemd-resolved`, `util-linux-script`, and `xdg-terminal-exec` to `[desk]` or `[services]`.

`dbus-daemon`, `dbus-tools`, `dnf5daemon-server`, `plymouth`, `systemd-boot-unsigned`, `systemd-resolved`, `util-linux-script`, `xdg-terminal-exec`.

The Base row also counts `flatpak`, `flatpak-spawn`, and `sudo-rs` as P1. Flatpak is covered below. `sudo-rs` is present since U10 as a package beside GNU `sudo`, not as a replacement.

### Flatpak

`flatpak` and `flatpak-spawn` are present since batch 2a. Batch 2a added them to `[services]`. Meja has the Flatpak CLI, session helper, SELinux support, and `flatpak-spawn`. The app set, remote, runtime versions, and preinstall hooks are not chosen yet. The remaining work is the Flatpak app set, remote, and runtime policy.

`flatpak`, `flatpak-spawn`.

### IBus and input

Sixteen packages are P1. This is the IBus first wave. It covers the IBus stack, the GTK4 module, the typing booster, the emoji picker, the Korean, Japanese, and Chinese engines, and the `ibus-mozc` engine bridge. The exact language list is still open. Confirm it before the implementation PR. Fcitx is P3.

`anthy-unicode`, `brltty`, `emoji-picker`, `ibus-anthy`, `ibus-gtk4`, `ibus-hangul`, `ibus-libpinyin`, `ibus-mozc`, `ibus-typing-booster`, `kanata`, `libhangul`, `libpinyin`, `m17n-db`, `m17n-lib`, `mozc`, `ydotool`.

`ibus-mozc` is the bridge that registers mozc as an IBus engine. `mozc` alone ships `/usr/libexec/mozc/mozc_server` and `mozc_tool`, but no IBus engine. Without `ibus-mozc`, the Japanese IBus engine does not register.

`kanata` and `ydotool` are keyboard remapping. `brltty` is braille. They are in this component because they share the input and device surface.

### File systems and storage

Three packages are P1 and are closed by batch 1. Batch 1 added `cryptsetup`, `veritysetup`, and `integritysetup` to `[desk]` or `[services]`. These are the encryption and verified-boot tools. Meja already has `exfatprogs` and `f2fs-tools`; the rest of the file system surface is P2.

`cryptsetup`, `integritysetup`, `veritysetup`.

### Power, sensors, and monitoring

Six names are P1. Five are present from batch 1: `thermald`, `lm_sensors`, `pciutils`, `sysstat`, and `powertop`. `power-profiles-daemon` remains a gap because the image ships `tuned-ppd`, which provides `ppd-service`, and the two packages conflict.

Decision: keep `tuned-ppd`. It provides `ppd-service`, so the image already has a working power-profiles interface. `power-profiles-daemon` stays out because the two packages conflict. This gap is a deliberate trade-off, not a missing interface. The TSV row stays a gap, so the parity count remains honest at 1 P1. Do not add `power-profiles-daemon` to close it without first removing `tuned-ppd`.

`lm_sensors`, `pciutils`, `power-profiles-daemon`, `powertop`, `sysstat`, `thermald`.

### Containers

Four packages are present since batch 2a. Batch 2a added `buildah`, `distrobox`, `toolbox`, and `systemd-container` to `[desk]`. Meja already has Podman and Podman Sequoia. These packages add rootless image building and desktop container workflows. They do not add a VM stack. The minimum VM host stack for a VMM Flatpak pilot is P2. The full VM and guest-agent stack is P3.

`buildah`, `distrobox`, `systemd-container`, `toolbox`.

### Printing and scanning

Sixteen packages are P1 and are closed by batch 1. Batch 1 added the CUPS filter stack, the HPLIP and GutenPrint driver packages, the SANE backends, and the foomatic and Foo2ZJS engines to `[desk]`. Meja already has CUPS, CUPS filters, Ghostscript, IPP USB, and Poppler. This closes the driver gap without changing the printing architecture.

`c2esp`, `foo2zjs`, `foomatic-db-filesystem`, `gutenprint`, `gutenprint-cups`, `gutenprint-libs`, `hplip`, `hplip-common`, `hplip-libs`, `libieee1284`, `sane-backends`, `sane-backends-drivers-cameras`, `sane-backends-drivers-scanners`, `sane-backends-libs`, `system-config-printer-libs`, `system-config-printer-udev`.

### Security and smartcard

Twenty-five packages are in this component. Twenty-three are present and two are gaps. The U5a security wave added the 15 non-oo7 tools: `cracklib-dicts`, `crypto-policies-scripts`, `fido2-tools`, `fprintd`, `fprintd-pam`, `gnupg2-utils`, `gnutls-utils`, `keyutils`, `opensc`, `openssh-askpass`, `pam-u2f`, `pamu2fcfg`, `pcsc-lite`, `pcsc-lite-ccid`, and `tpm2-tools`. `pkcs11-helper` and `xmlsec1` were already present as dependencies. The four `oo7` packages are present in the trial image and are wired to PAM and the portal; the real boot and login test is still owed. The two P2 gaps are `gnupg2-scdaemon` and `gnupg2-smime`.

Present: `cracklib-dicts`, `crypto-policies-scripts`, `fido2-tools`, `fprintd`, `fprintd-pam`, `gnupg2-utils`, `gnutls-utils`, `keyutils`, `opensc`, `openssh-askpass`, `pam-u2f`, `pamu2fcfg`, `pcsc-lite`, `pcsc-lite-ccid`, `pkcs11-helper`, `tpm2-tools`, `xmlsec1`, `pinentry`, and `pinentry-gnome3`.

Gaps: `gnupg2-scdaemon` and `gnupg2-smime` (P2). The four `oo7` packages are present in the trial image and are wired to PAM and the portal.

`sudo-rs` ships the Rust sudo beside GNU `sudo`. It is in the Base row, not this list. It is present since U10. The wheel policy, PAM mapping, sudoers drop-in, and wrong-password handling pass in the image and on a TCG boot. See `docs/buildlog.md` section 36.

### Media, codecs, and GPU

One package is P1: `mesa-libGLU`. It is present after batch 1. The rest of the media and GPU surface is already present. The only gap is `dvb-tools` (P3).

## 5. Second wave and deferred

The second wave is 122 P2 gaps. The deferred wave is 18 P3 gaps. These are real gaps, but they need a product decision or a larger integration. The table summarizes the area; the full package list is in the TSV.

| Area | P2 gap | P3 gap | Scope question |
| --- | ---: | ---: | --- |
| Networking | 22 | 0 | NFS, CIFS, Samba, iSCSI, and directory tools. Are they in Meja storage story? |
| Command-line tools | 13 | 0 | BSD tar and cpio aliases, fzf, just, mtr, syncthing, and the remaining CLI tools. |
| Audio and Bluetooth | 6 | 0 | GStreamer codecs, LCMS, Argyll, and the remaining camera plugins. |
| Input, remap, and accessibility | 1 | 1 | The remaining input and accessibility tools. Fcitx is the P3 item. |
| Security and smartcard | 2 | 0 | GnuPG SmIME and smartcard support. The P1 core is already listed. |
| File systems and storage | 10 | 2 | FUSE, EROFS, quota, blockdev layers, and kmscon. cryptsetup, veritysetup, and integritysetup are P1. |
| Base, boot, and system | 6 | 2 | Flatpak policy, FWUPD, DracUT live, ISO tools, and Plymouth themes. |
| Power, sensors, and monitoring | 22 | 0 | Observability, NVMe, SMBIOS, tracing, and the remaining profiling tools. |
| Printing and scanning | 5 | 0 | Vendor scanner and printer drivers. Add only the drivers your users need. |
| Configuration and service files | 22 | 1 | The non-GNOME dakota-config and gnome-os-config files. They ship files, not daemons. |
| Desktop integration and applications | 5 | 5 | App indicators, Qt6, Zenity, Malcontent, and the Utah/Bluefin identity tools. |
| Device and peripheral support | 2 | 2 | libratbag and OpenRGB. Device-specific, not core desktop. |
| Media, codecs, and GPU | 0 | 1 | DVB is the P3 item. The rest are codec and media plugins. |
| Virtual machines and guest agents | 6 | 4 | The minimum host stack is P2 for the VMM Flatpak pilot. Waypipe, SPICE, VMware, and Hyper-V guest agents are P3. |

The deferred or decision-gated items include `dvb-tools`, `kmscon`, `kmscon-pango`, `plymouth-system-theme`, `plymouth-theme-spinner`, `bluefin-cli`, `fastfetch`, `fish`, `gum`, `ptyxis`, `openrgb-udev-rules`, `libratbag-ratbagd`, `dakota-config-custom-command-menu-dconf`, `fcitx5-gtk`, and the four deferred VM packages: `waypipe`, `spice-vdagent`, `open-vm-tools`, and `hyperv-daemons`. The minimum VM host stack (`qemu-kvm`, `qemu-guest-agent`, `libvirt-client`, `libvirt-daemon-kvm`, `libvirt-daemon-config-network`, and `virtiofsd`) is P2 for the VMM Flatpak pilot.

The `oo7` packages are present in the trial image. They still need the boot, login, PAM unlock, migration, and rollback test on a real image before the replace is signed off. `sudo-rs` is present beside GNU `sudo` since U10. Its wheel policy, PAM mapping, sudoers drop-in, and wrong-password handling are tested in `docs/buildlog.md` section 36.

## 6. What Meja already has

The Meja image has 241 of the 382 non-GNOME runtime packages. 187 are explicit in Meja's manifest: the six long-standing entries, the 130 batch 1 additions, the six Flatpak and container tools, the 15 U5a security tools, the 16 U7 IBus and input tools, the four oo7 packages, and `sudo-rs`. The other 54 arrived as dependencies of the desktop, the portal, or the base image. That is good for parity, but it means the manifest does not describe the full runtime surface. The matrix treats "present in the image" as the real test. In the table, bold names are explicit in the manifest and plain names are dependencies.

| Component | Present packages |
| --- | --- |
| Firmware and microcode | **alsa-firmware**, **alsa-sof-firmware**, **alsa-tools-firmware**, **intel-vsc-firmware**, **iwlegacy-firmware**, **iwlwifi-dvm-firmware**, **iwlwifi-mld-firmware**, **iwlwifi-mvm-firmware**, **libertas-firmware**, **linux-firmware**, **microcode_ctl** |
| Networking | **ModemManager**, **NetworkManager-bluetooth**, **NetworkManager-config-connectivity-fedora**, **NetworkManager-openconnect**, **NetworkManager-openconnect-gnome**, **NetworkManager-openvpn**, **NetworkManager-openvpn-gnome**, **NetworkManager-tui**, **NetworkManager-wifi**, **NetworkManager-wwan**, avahi, **avahi-tools**, **bind-utils**, **firewall-config**, **iptables-nft**, iw, **libnma**, **libpcap**, libuser, nss-mdns, **openconnect**, **openvpn**, **ppp**, **stoken-libs**, **tailscale**, unbound-anchor, usermode, **vpnc**, **vpnc-script**, **wireguard-tools**, wireless-regdb, wpa_supplicant |
| Audio and Bluetooth | **alsa-ucm**, **alsa-ucm-utils**, **alsa-utils**, argyllcms, **bluez-cups**, **gst-thumbnailers**, **gstreamer1-plugin-openh264**, gstreamer1-plugins-bad-free, gstreamer1-plugins-bad-free-libs, **intel-gmmlib**, intel-mediasdk, intel-vpl-gpu-rt, lcms, **libcamera-tools**, **libcamera-v4l2**, **libva-intel-media-driver**, **libva-utils**, libvpl, openal-soft, openh264, **pipewire-config-raop**, **pipewire-libs-extra**, **pipewire-utils**, **pulseaudio-utils**, soundtouch, **totem-pl-parser**, **v4l-utils** |
| Printing and scanning | **c2esp**, **cups**, cups-browsed, cups-client, cups-filters, cups-ipptool, **foo2zjs**, **foomatic-db-filesystem**, ghostscript, **gutenprint**, **gutenprint-cups**, **gutenprint-libs**, **hplip**, **hplip-common**, **hplip-libs**, ipp-usb, **libieee1284**, libsane-airscan, libsane-hpaio, poppler-utils, sane-airscan, **sane-backends**, **sane-backends-drivers-cameras**, **sane-backends-drivers-scanners**, **sane-backends-libs**, **system-config-printer-libs**, **system-config-printer-udev** |
| Input, remap, and accessibility | **anthy-unicode**, **brltty**, **emoji-picker**, **ibus-anthy**, **ibus-gtk4**, **ibus-hangul**, **ibus-libpinyin**, **ibus-mozc**, **ibus-typing-booster**, **kanata**, **libhangul**, **libpinyin**, **m17n-db**, **m17n-lib**, **mozc**, **ydotool** |
| Security and smartcard | **cracklib-dicts**, **crypto-policies-scripts**, **fido2-tools**, **fprintd**, **fprintd-pam**, **gnupg2-utils**, **gnutls-utils**, **keyutils**, **opensc**, **openssh-askpass**, **pam-u2f**, **pamu2fcfg**, **pcsc-lite**, **pcsc-lite-ccid**, pinentry, **pinentry-gnome3**, pkcs11-helper, **tpm2-tools**, xmlsec1 |
| Media, codecs, and GPU | **ffmpeg-free**, libavcodec-free, libavdevice-free, libavfilter-free, libavformat-free, libavutil-free, libswresample-free, libswscale-free, **mesa-libGLU** |
| Containers | **buildah**, **distrobox**, **systemd-container**, **toolbox** |
| Virtual machines and guest agents | none |
| File systems and storage | **cryptsetup**, exfatprogs, f2fs-tools, **integritysetup**, **veritysetup** |
| Power, sensors, and monitoring | capstone, **lm_sensors**, **pciutils**, **powertop**, **sysstat**, **thermald** |
| Base, boot, and system | **bootc**, **bootupd**, **dbus-daemon**, **dbus-tools**, desktop-file-utils, **dnf5daemon-server**, **flatpak**, **flatpak-spawn**, linux-atm-libs, newt, ostree, ostree-libs, **plymouth**, **sudo-rs**, **systemd-boot-unsigned**, **systemd-resolved**, **uriparser**, **util-linux-script**, **wl-clipboard**, **xdg-desktop-portal**, **xdg-terminal-exec**, xdg-utils |
| Command-line tools | acl, **attr**, **bash-completion**, **bc**, **bzip2**, file, **git-credential-libsecret**, **git-lfs**, **hostname**, **htop**, less, **lz4**, **lzip**, **man-db**, **man-pages**, **nano**, **nano-default-editor**, **pinfo**, **pv**, **python-unversioned-command**, **python3-charset-normalizer**, **python3-idna**, **python3-pip**, **rsync**, **sqlite**, **tmux**, **tree**, **vim-enhanced**, **wget2**, **wget2-wget**, which, **xxd**, **xxhash**, **xz-lzma-compat**, **zip** |
| Fonts and languages | **abattis-cantarell-fonts**, **default-fonts-core-emoji**, **default-fonts-core-mono**, default-fonts-core-sans, **default-fonts-core-serif**, **google-noto-naskh-arabic-vf-fonts**, **google-noto-sans-arabic-vf-fonts**, **google-noto-sans-math-fonts**, **google-noto-sans-mono-vf-fonts**, **google-noto-sans-symbols-2-fonts**, **google-noto-serif-cjk-vf-fonts**, **google-noto-serif-vf-fonts**, **langpacks-en**, **langpacks-fonts-en**, **nerd-fonts-symbols**, **stix-fonts** |
| Configuration and service files | none |
| Desktop integration and applications | **gst-editing-services**, **gupnp-av**, **gupnp-dlna**, **rygel**, **switcheroo-control** |
| Device and peripheral support | **bolt**, ethtool, hdparm |

The Meja manifest explicitly lists 187 runtime packages: `bootc`, `bootupd`, `cups`, `ffmpeg-free`, `wl-clipboard`, `xdg-desktop-portal`, the 130 batch 1 additions, the six Flatpak and container tools, the 15 U5a security tools, the 16 U7 IBus and input tools, the four `oo7` packages, `sudo-rs`, and the nine gdm-transitive packages the GNOME removal made explicit. The rest of the 241 are dependencies.

## 7. Out of scope

These rows are in the 444-row TSV but are not part of the 382-package runtime surface. They are recorded so the matrix is complete and so nobody mistakes them for gaps.

### GNOME stack (46 rows, 3 present, 43 gaps)

Meja no longer carries the GNOME desktop. gdm is not installed, so the GNOME stack it used to pull in the same transaction is gone: no `gnome-shell`, `mutter`, `gnome-session`, `gnome-settings-daemon`, `gnome-control-center`, `gnome-color-manager`, `gnome-remote-desktop`, `gnome-tour`, `libadwaita`, or `xdg-desktop-portal-gnome`. That was 10 of the 13 GNOME rows Meja used to have.

Three GNOME rows remain, and all three are library dependencies of packages Meja keeps for non-GNOME reasons. `gtk4` is a dependency of `ibus-gtk4`, `libnma-gtk4`, and the `NetworkManager-*-gnome` plugins. `gsettings-desktop-schemas` is a dependency of `xdg-desktop-portal-gtk` and `glib-networking`. `localsearch` and its `tinysparql` stack are a hard dependency of `gtk3` and `gtk4`. They are libraries, not a desktop. Do not add GNOME packages to close non-GNOME gaps.

The removal is recorded in `docs/decisions.md` D30 and `docs/buildlog.md` section 33. The gdm package pulled 139 packages out of the image when it went. Meja now names the 20 non-GNOME packages it wants from that set in `packages/meja.toml`, so the non-GNOME runtime count did not move: 241 present and 141 gaps before and after.

### Build-time packages (10 rows, 1 present, 9 gaps)

`dbus-devel`, `glib2-devel`, `meson`, `sassc`, `unzip`, `gcc`, `gcc-c++`, `make`, `m4`, and `tcl`. These are in Utah's `[build]` section or are build dependencies of GNOME extension builds. Meja builds its own packages in the `meja-build` container. It does not need them in the runtime image. `unzip` is present as a dependency; the other nine are gaps.

### Unavailable (5 rows)

`anaconda-live`, `firefox`, `grub2-efi-x64-cdboot`, `ibus-rime`, and `slitherer`. Utah documents these as unavailable from its enabled repositories. Meja inherits the same repositories, so the same applies. Each has a tracking issue in Utah. They are not first-wave work.

### Build-time row in Security (1 row)

`setools-console` is a build-time SELinux policy tool. It is not part of the 382-package runtime surface. The `oo7` packages moved into the runtime surface by decision, so they are no longer in this list.

## 8. Cross-cutting blockers and decisions

### libdisplay-info sonames

Meja builds `libdisplay-info03` 0.3.0 for `libdisplay-info.so.3`. The factory provides `libdisplay-info` 0.4.0 for `.so.4`. The two can coexist when the sonames differ. The risk is a package that links `.so.3` but gets loaded against the 0.4 ABI, or a package that requires `.so.4` while Meja only has `.so.3`. Check the `Requires` of any new package that mentions `libdisplay-info`. DEsk's wlroots 0.18 path needs the 0.3 soname. Keep both packages until the 0.20 move.

### wlroots 0.18

Meja builds wlroots 0.18.3. Utah's GNOME stack uses a newer wlroots. The non-GNOME packages that link wlroots are already built for 0.18: `desk`, `grim`, `slurp`, and `xdg-desktop-portal-wlr`. Do not add a package that requires wlroots 0.20 symbols. Check versioned `Requires` on `libwlr-*.so.0` and the `wlr/…` headers.

### GDM and the GNOME stack

This is done. `gdm` is not installed and the GNOME desktop it pulled is gone. The display manager is greetd and the greeter is gtkgreet on cage; the login chain and oo7 are unchanged. Three GNOME rows remain as library dependencies of non-GNOME packages: `gtk4`, `gsettings-desktop-schemas`, and `localsearch`. The non-GNOME runtime counts did not change (241 present, 141 gaps). The removal is recorded in `docs/decisions.md` D30 and `docs/buildlog.md` section 33.

### sudo and the Secret Service

The decision is to ship the Rust `sudo-rs` beside GNU `sudo` and to use `oo7` for secrets. Meja uses GNU `sudo` as the default and does not use the GNOME keyring stack. The image on main implements the oo7 replace. A spare-disk boot test proved the login, the Secret Service, and migration, and found the PAM helper ordering defect. This is a P1 package and configuration project.

`sudo-rs` is a coexistence package. Utah ships both `sudo` and `sudo-rs`, and the utah-packages build is 0.2.15, `Requires: sudo`, and ships only `/usr/bin/sudo-rs`, `/usr/bin/visudo-rs`, and `/usr/bin/su-rs`. It ships no `/usr/bin/sudo`, so it cannot replace GNU `sudo`. Meja adds it alongside, as Utah does, and `/usr/bin/sudo` stays GNU sudo. The wheel group, the PAM service mapping, the sudoers drop-in, and wrong-password handling pass in the container and on a TCG spare-disk boot. The defaults stay GNU `sudo`.

`oo7-daemon`, `oo7-portal`, `oo7-cli`, and `pam_oo7` replace the GNOME Secret Service and keyring path. They need the PAM module in the passwd and greetd/login stacks, the portal preference in `desk-portals.conf`, and a session startup path. The trial image implements the PAM and portal wiring and the activation seam. It still needs a migration or rekey story for existing secrets and the real boot and login test. This is more than a package add.

### Audio stack

Meja starts with PulseAudio. The P1 audio packages include PipeWire diagnostics (`pipewire-utils`, `pipewire-libs-extra`, `pipewire-config-raop`) and ALSA tools. They do not switch the default sound server. The PipeWire migration is P3. Decide whether Meja stays on PulseAudio or moves later. If it moves, the migration is a project, not a package list.

### Flatpak

Flatpak is in scope. Meja has the Flatpak CLI, session helper, SELinux support, and `flatpak-spawn` since batch 2a. The app set, remote, runtime versions, and preinstall hooks are a separate workstream. This is a large operational item: app installation, runtimes, permissions, and the portal. The packages are in place; plan the app policy and the remote next.

### Firmware and microcode

The 11 firmware packages are high value and low effort. Add them to `[hardware]`. Firmware lets a driver load its device blob; it does not prove that the device works. Validate association and audio on target hardware after the install.

### NetworkManager plugins

Meja has NetworkManager and `NetworkManager-wifi`. The gap is the Bluetooth, WWAN, OpenVPN, OpenConnect, TUI, and connectivity-config packages. These are low effort and high value. Add them to `[desk]`. `ModemManager` is the mobile broadband daemon and is a separate decision.

### Input methods

Multilingual input is in scope, starting with IBus. The P1 stack is the IBus framework integration, `ibus-gtk4`, `ibus-typing-booster`, `emoji-picker`, and the Korean, Japanese, and Chinese engines. Fcitx is P3. The exact language list is still open.

The hard part is DEsk, not the RPM list. DEsk must forward the Wayland text-input and virtual-keyboard protocols to clients. The IBus and Fcitx packages need that path. Test one language and one framework on a GL/DRM host with a real keyboard. Check the candidate window, commit, and GTK, Qt, and terminal apps. If DEsk does not implement the protocols, that is a DEsk feature task, not a package task.

### Containers and virtual machines

Containers are first-class. Meja already has Podman and Podman Sequoia. The P1 container packages are `buildah`, `distrobox`, `toolbox`, and `systemd-container`. They add rootless image building and desktop container workflows. They do not add a VM stack.

The minimum VM host stack for a Flatpak VMM pilot is P2: `qemu-kvm`, `libvirt-daemon-kvm`, `libvirt-client`, `libvirt-daemon-config-network`, `virtiofsd`, and `qemu-guest-agent`. It needs `/dev/kvm`, a host that supports virtualization, and a network and SELinux policy. Keep the libvirt daemon off by default. The full VM and guest-agent stack is P3: `waypipe`, `spice-vdagent`, `open-vm-tools`, and `hyperv-daemons`.

Meja bundles Podman and containerd, like Utah and Dakota. The matrix does not list `containerd` because it is not a Utah contract package; it is part of Meja's runtime bundle.

### VMM from Flatpak

A Flatpak VMM app needs more than the host packages. The exact minimum depends on the app. The pilot should use one VMM Flatpak, one VM image, and a host stack with KVM acceleration. Check the Flatpak manifest for the permissions it needs: `/dev/kvm`, the libvirt socket or D-Bus name, the disk image paths, and the host command access it expects. `flatpak` and `flatpak-spawn` are present since batch 2a. If the app runs QEMU inside the sandbox, the Flatpak must bundle or expose the QEMU runtime. If it uses host QEMU and libvirt, the host needs the P2 VM stack and the Flatpak permission to reach the libvirt socket. Test a tiny VM, a shared directory, and clipboard or file transfer. Do not assume the app works from the host RPM package list alone.

## 9. Recommended sequence

### Tier 0: lock the matrix

- Add `scripts/utah-parity.py` and the TSV and snapshot files.
- Run `./scripts/test-utah-parity.sh` and `python3 scripts/utah-parity.py --check` in CI or before each manifest change.
- Record the current counts in this document. Update the counts when the Meja image or the Utah baseline changes.
- Make the script fail when a package is unassigned, when a runtime row appears without a priority, or when the TSV drifts.

### Tier 1A: firmware, base system, and sudo-rs beside sudo

Add the 11 firmware packages, the 8 core base packages, and `sudo-rs` beside GNU `sudo`. Verify the transaction, boot, `sudo`, `sudo-rs`, PAM, and the wheel group. GNU `sudo` and `/usr/bin/sudo` stay in place.

### Tier 1B: command-line tools and fonts

Add the 31 CLI packages and the 15 font and language packages. These are broad wins. Run the headless suite and a font-coverage check for Arabic, CJK, math, symbol, and emoji. Do not add every font at once if the image size matters; group them by script.

### Tier 1C: security, printing, and secrets

Add the 21 security packages and the 16 printing packages. This includes the `oo7` Secret Service packages and the auth stack. Test fingerprint enrollment, TPM enrollment, smartcard login, FIDO2 and U2F, printing a test page, and scanning a test page. Some of these need hardware. The matrix can prove package presence; it cannot prove the device works. The trial build has the oo7 packages present and the PAM and portal wiring; test the oo7 PAM and portal path on a fresh user and a real boot.

### Tier 1D: networking, audio, file systems, power, and Mesa GLU

Add the 23 Networking packages, the 17 Audio packages, the 3 file system packages, the 6 power packages, and `mesa-libGLU`. Test Wi-Fi, Bluetooth, VPN, and audio output. Test encrypted volumes and verified-boot tooling on a spare disk. The NetworkManager plugins are low risk. The VPN clients need a server to test. The audio packages are diagnostics; the PipeWire migration is P3.

### Tier 1E: Flatpak and containers

The Flatpak and container packages are present since batch 2a. Test a Flatpak app with a file picker and a screenshot. Test a rootless container with a mounted directory. Keep VMs out of this tier. The remaining Flatpak work is the app set, remote, and runtime policy. The remaining VMM work is the P2 host stack and the pilot.

### Tier 1F: IBus and input

Add the 16 IBus and input packages. Confirm the first language list before the implementation PR. Test one language and one framework on a GL/DRM host with a real keyboard. Check the candidate window, commit, and GTK, Qt, and terminal apps. If DEsk lacks the Wayland text-input path, make that a separate feature task.

### Tier 2A: VMM from Flatpak pilot

Use the P2 VM host stack and one Flatpak VMM app. Test a tiny VM, a shared directory, and file or clipboard integration. Record the Flatpak permissions and the host commands the app needs. If the app needs a different host stack, adjust the P2 and P3 split. Keep the full VM stack out of this pilot.

### Tier 2: feature areas

After Tier 1, choose the remaining P2 areas by user need: storage and file sharing, power and monitoring, desktop integration, configuration packages, and the remaining networking and printing drivers. The configuration packages are cheap but they ship files. Test each one on a fresh install.

### Tier 3: deferred and decision work

The minimum VM host stack is P2 for the VMM Flatpak pilot. The full VM and guest-agent stack is P3. PipeWire is P3. Fcitx is P3. The GNOME and GDM stack is removed. The containerd question is resolved: Meja bundles Podman and containerd. The VMM Flatpak app and permission set are the remaining VM question. The IBus language list is the remaining input question. These should not be buried in a package manifest.

## 10. Conflicts and resolution checks

The matrix proves package availability. It does not prove that a Meja transaction resolves. Before adding a batch, run a resolution check against the Meja repos. The Meja script is:

```sh
python3 scripts/install-packages.py --resolve packages/base.toml packages/meja.toml
```

Or use DNF directly in the build container. Check these specific risks:

- `libdisplay-info`: both `.so.3` and `.so.4` may be present. Verify that no new package requires the wrong soname.
- `wlroots`: keep 0.18.3. Verify that no new package requires 0.20 symbols.
- `sudo`: `sudo-rs` is a coexistence package. The current image keeps GNU `sudo` and `/usr/bin/sudo`, adds only the three `*-rs` binaries, and keeps the PAM stacks. The container and TCG boot tests pass. The image has no first-user onboarding flow; the usable flow is `useradd -G wheel`, and the TCG boot tested it.
- `oo7`: the trial image has the PAM module, the portal preference, the session startup, and the activation seam in place. Check the real boot, PAM unlock, secrets migration, and rollback. Do not treat it as a plain package add.
- `flatpak`: adding the daemon is safe, but the first app install needs a remote, runtimes, and a policy. Check SELinux and `/var/lib/flatpak` permissions.
- `containers`: check rootless Podman, Buildah, and Distrobox together. Meja bundles Podman and containerd. Do not add a third runtime without a reason.
- `vmm-flatpak`: check the VMM Flatpak manifest for `/dev/kvm`, the libvirt socket, disk image paths, and host command access. Confirm the P2 host stack before the pilot.
- `pipewire`: adding PipeWire libraries does not switch the sound server. Do not add a conflicting sound stack without a migration plan.
- IBus: check the Wayland text-input and virtual-keyboard path in DEsk before adding the engines. The RPM list is not the desktop integration.
- GNOME dependencies: some non-GNOME packages may pull GNOME libraries. That is acceptable if they are already present. Check that no new package pulls `gnome-shell` or `mutter` for a non-GNOME reason.

## 11. Acceptance criteria

- The matrix is generated from the manifests and the two RPM snapshots. `./scripts/test-utah-parity.sh` and `python3 scripts/utah-parity.py --check` pass.
- Every Utah contract row is marked present, gap, out of scope, or unavailable. There are no unassigned packages.
- The first wave resolves in a Meja transaction and passes the headless suite.
- `sudo-rs` coexists with GNU `sudo`; the container and TCG boot tests pass. The oo7 trial image passes the headless suite; the boot, PAM unlock, and fresh-user test on a spare image is still owed before the replace is signed off.
- Flatpak and container workflows pass a small pilot: one Flatpak app, one VMM Flatpak app with a tiny guest, one rootless container, and a mounted directory.
- The IBus pilot passes one language, one framework, and a real keyboard on a GL/DRM host.
- The image still boots and the DEsk session starts.
- The matrix records the snapshot date and the image IDs. It is refreshed when the Meja image or the Utah baseline changes.
- Package presence is not treated as functional parity. Firmware, Bluetooth, printing, scanning, VPN, audio, and input still need device tests.

## 12. Non-goals and open questions

Non-goals:

- Do not make Meja a GNOME image. The GNOME rows are recorded, not targeted.
- Do not add build-time tools to the runtime image. Build in `meja-build`.
- Do not claim that the Utah package list is the Meja package list. The images have different desktops and different identities.
- Do not add a Fedora runtime repository. Utah policy and Meja policy agree.

Open questions for the owner:

1. Which languages and engines are in the first IBus wave? The matrix assumes Korean, Japanese, and Chinese.
2. Which Flatpak VMM app and permission set should the pilot use? The minimum host stack is QEMU/KVM, libvirt, the default network, Virtiofsd, and the guest agent. The app and its Flatpak permissions are not chosen.
3. What is the Flatpak app set and remote policy? Flatpak is in scope, but the apps and runtime versions are not chosen.
4. What triggers the PipeWire migration? Start with PulseAudio. Revisit with a test that shows a real audio, Bluetooth, or latency need.
5. Is the GDM and GNOME dependency stack in scope for removal? Answered: yes, and it is done. See D30.
6. What is the rollout plan for oo7? The image on main implements the replace, passes the headless suite, and passed a spare-disk boot and console login test. The next step is to fix the PAM helper ordering, then run a graphical greetd login, a portal app-id secret read, and a rollback test. If those fail, keep gnome-keyring. `sudo-rs` is present; the open question is which management tasks, if any, should use it instead of GNU `sudo`.

## 13. Regenerating the matrix

The checked-in snapshots are:

- `docs/matrices/utah-rpms.txt`: the Utah image package list, 1,544 names.
- `docs/matrices/meja-rpms.txt`: the Meja image package list, 1128 names.
- `docs/matrices/utah-parity.tsv`: the 444-row contract matrix.

Regenerate the TSV with:

```sh
python3 scripts/utah-parity.py --out docs/matrices/utah-parity.tsv
```

Check it without writing:

```sh
python3 scripts/utah-parity.py --check
```

Run the full matrix test:

```sh
./scripts/test-utah-parity.sh
```

Refresh the Meja snapshot from a built image:

```sh
podman run --rm localhost/meja:test \
  rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/meja-rpms.txt
```

Refresh the Utah snapshot from the Utah baseline:

```sh
podman run --rm \
  ghcr.io/projectbluefin/utah:testing@sha256:dca043cffd1fd97646cc609916369539cad0ea39309e4c9de7ca937fb621ba02 \
  rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/utah-rpms.txt
```

Then copy the new lists into `docs/matrices/` and regenerate the TSV. The script looks for a sibling `utah` checkout by default. Pass `--utah-repo` if the checkout is elsewhere.

The script is a reporting and drift-check tool. It does not install packages. It does not decide the product scope. The component map and the P1/P3 sets are reviewable data. A new package that is not in the map lands in `Unassigned` and the script prints it. That is deliberate.

## 14. Evidence and provenance

- Meja image: `localhost/meja-gnome:test`, image ID `21ade72b6093`, 1128 packages, captured 2026-12-07.
- Utah image: `ghcr.io/projectbluefin/utah:testing@sha256:dca043cffd1fd97646cc609916369539cad0ea39309e4c9de7ca937fb621ba02`, from `baselines/utah/rpms.tsv`.
- Utah manifests: `packages/base.toml` and `packages/utah.toml` at commit `8dc0154ff4d45c0037bc0318cbff7c59188cc6be`.
- Hummingbird repodata: `public-hummingbird-x86_64-rpms`, 38,940 names.
- Utah factory repodata: the pinned `utah-packages` OCI image at `sha256:0bdb5f0fab650cb946b9cc26f5ca2138d27f20b9c23f76f1d775516584f9da1e`, 2,943 names.
- Decisions: `docs/decisions.md` D24 and D25.
- Script: `scripts/utah-parity.py`.
- Test: `scripts/test-utah-parity.sh`.
- Appendix: `docs/matrices/utah-parity.tsv`.

The matrix is a snapshot. The Utah image and the Meja image move. Refresh the snapshots and rerun the check when either changes. The component map is the part a human reviews. The counts are generated.