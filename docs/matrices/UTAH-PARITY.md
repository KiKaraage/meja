# Utah parity matrix for Meja: non-GNOME components

Status: draft for review. Date: 2026-12-05. Scope: Meja's runtime image and the non-GNOME part of Utah's package contract. This is a package matrix, not a functional test report.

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

## 2. How the numbers were measured

The measurements are snapshots, not a live query. They are reproducible with the commands in this section.

| Item | Source | Count |
| --- | --- | ---: |
| Meja runtime image | `localhost/meja:test`, image ID `7cf3cd38e9f8` | 814 packages |
| Utah runtime image | `ghcr.io/projectbluefin/utah:testing@sha256:dca043cffd1fd97646cc609916369539cad0ea39309e4c9de7ca937fb621ba02` | 1,544 packages |
| Shared package names | set intersection | 776 |
| Utah-only package names | set difference | 768 |
| Utah contract rows | manifests, including 5 unavailable | 444 |
| Utah installable contract rows | manifests, excluding 5 unavailable | 439 |
| Meja image contract rows | packages present in the Meja image | 69 |
| Utah contract gaps | absent from the Meja image | 370 |
| Non-GNOME runtime rows | not GNOME, not build-time, not unavailable | 377 |
| Non-GNOME runtime present | in the Meja image | 56 |
| Non-GNOME runtime gaps | absent from the Meja image | 321 |
| Non-GNOME runtime P1 gaps | first wave | 145 |
| Non-GNOME runtime P2 gaps | second wave | 160 |
| Non-GNOME runtime P3 gaps | deferred or decision-gated | 16 |

The package availability check uses the real repodata, not the manifests:

- Hummingbird `public-hummingbird-x86_64-rpms`: 38,940 package names.
- Pinned `utah-packages` factory: 2,943 package names.
- Of the 439 installable Utah contract packages, 103 are in Hummingbird, 342 are in the factory, and 6 are in both. That is 97 Hummingbird-only, 336 factory-only, and 6 shared. None is missing from both repositories.
- The five unavailable names are `anaconda-live`, `firefox`, `grub2-efi-x64-cdboot`, `ibus-rime`, and `slitherer`.

The important result is that every non-GNOME gap is available from a repository Meja already enables. The first pass is a manifest and conflict problem, not a source-build problem. The packages Meja builds itself (`libseat`, `wlroots0.18`, `desk`, `libdisplay-info03`, the portal backend, `grim`, `slurp`, and the fonts) stay on the Meja build path.

## 3. Component matrix

The table covers the 377-package non-GNOME runtime surface. P1 is the recommended first wave. P2 is a feature area that may need a scope decision. P3 is deferred or optional. The package-level detail is in [`utah-parity.tsv`](utah-parity.tsv).

| Component | Runtime | Present | Gap | P1 gap | P2 gap | P3 gap |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Networking | 54 | 6 | 48 | 23 | 25 | 0 |
| Fonts and languages | 16 | 1 | 15 | 15 | 0 | 0 |
| Command-line tools | 48 | 4 | 44 | 31 | 13 | 0 |
| Firmware and microcode | 11 | 0 | 11 | 11 | 0 | 0 |
| Audio and Bluetooth | 33 | 8 | 25 | 17 | 8 | 0 |
| Input methods and remap | 22 | 0 | 22 | 0 | 20 | 2 |
| File systems and storage | 17 | 2 | 15 | 3 | 10 | 2 |
| Desktop integration and applications | 15 | 5 | 10 | 0 | 5 | 5 |
| Device and peripheral support | 5 | 3 | 2 | 0 | 0 | 2 |
| Base, boot, and system | 30 | 9 | 21 | 8 | 10 | 3 |
| Power, sensors, and monitoring | 29 | 0 | 29 | 6 | 23 | 0 |
| Virtualisation and containers | 14 | 0 | 14 | 0 | 14 | 0 |
| Printing and scanning | 32 | 8 | 24 | 16 | 8 | 0 |
| Security and smartcard | 18 | 2 | 16 | 14 | 2 | 0 |
| Configuration and service files | 23 | 0 | 23 | 0 | 22 | 1 |
| Media, codecs, and GPU | 10 | 8 | 2 | 1 | 0 | 1 |
| **Total** | **377** | **56** | **321** | **145** | **160** | **16** |

The largest gaps are networking (48), command-line tools (44), power and monitoring (29), audio (25), printing (24), input methods (22), fonts (15), and virtualisation (14). The smallest are media and GPU (2) and device and peripheral support (2).

## 4. First wave

The first wave is 145 packages. It is cheap, non-GNOME, and useful without a product-scope decision. The action is mostly `add to desk` or `add to hardware`. Two packages often mistaken for first-wave items are P2: `flatpak` and `flatpak-spawn`, which need an app policy. `sudo-rs` is P3 because it replaces the base `sudo` rather than adding to it.

The P1 lists are grouped by component. Package names are the exact RPM names. The action map is in the TSV.

### Firmware and microcode

All 11 packages are P1. Add them to `[hardware]`.

`alsa-firmware`, `alsa-sof-firmware`, `alsa-tools-firmware`, `intel-vsc-firmware`, `iwlegacy-firmware`, `iwlwifi-dvm-firmware`, `iwlwifi-mld-firmware`, `iwlwifi-mvm-firmware`, `libertas-firmware`, `linux-firmware`, `microcode_ctl`.

### Networking

Twenty-three packages are P1. Add the NetworkManager plugins and the VPN clients to `[desk]`. Add `tailscale` to `[services]` if the tailnet is in scope.

`ModemManager`, `NetworkManager-bluetooth`, `NetworkManager-config-connectivity-fedora`, `NetworkManager-openconnect`, `NetworkManager-openconnect-gnome`, `NetworkManager-openvpn`, `NetworkManager-openvpn-gnome`, `NetworkManager-tui`, `NetworkManager-wwan`, `avahi-tools`, `bind-utils`, `firewall-config`, `iptables-nft`, `libnma`, `libpcap`, `openconnect`, `openvpn`, `ppp`, `stoken-libs`, `tailscale`, `vpnc`, `vpnc-script`, `wireguard-tools`.

### Fonts and languages

All 15 packages are P1. Add them to `[desk]` or a new `[fonts]` section. The CJK variable fonts, Arabic faces, math fonts, symbol fonts, and language packs fix missing-glyph boxes in chats, web content, and system labels.

`abattis-cantarell-fonts`, `default-fonts-core-emoji`, `default-fonts-core-mono`, `default-fonts-core-serif`, `google-noto-naskh-arabic-vf-fonts`, `google-noto-sans-arabic-vf-fonts`, `google-noto-sans-math-fonts`, `google-noto-sans-mono-vf-fonts`, `google-noto-sans-symbols-2-fonts`, `google-noto-serif-cjk-vf-fonts`, `google-noto-serif-vf-fonts`, `langpacks-en`, `langpacks-fonts-en`, `nerd-fonts-symbols`, `stix-fonts`.

### Command-line tools

Thirty-one packages are P1. Add them to `[desk]`. This is the broadest perceived-parity win for the least runtime risk.

`attr`, `bash-completion`, `bc`, `bzip2`, `git-credential-libsecret`, `git-lfs`, `hostname`, `htop`, `lz4`, `lzip`, `man-db`, `man-pages`, `nano`, `nano-default-editor`, `pinfo`, `pv`, `python-unversioned-command`, `python3-charset-normalizer`, `python3-idna`, `python3-pip`, `rsync`, `sqlite`, `tmux`, `tree`, `vim-enhanced`, `wget2`, `wget2-wget`, `xxd`, `xxhash`, `xz-lzma-compat`, `zip`.

### Audio and Bluetooth

Seventeen packages are P1. Add the ALSA tools, PipeWire diagnostics, the BlueZ printer backend, the media thumbnailers, and the VA-API and camera utilities to `[desk]`. These are diagnostics and codec support. They do not switch Meja from PulseAudio to PipeWire. That is a separate stack decision.

`alsa-ucm`, `alsa-ucm-utils`, `alsa-utils`, `bluez-cups`, `gst-thumbnailers`, `gstreamer1-plugin-openh264`, `intel-gmmlib`, `libcamera-tools`, `libcamera-v4l2`, `libva-intel-media-driver`, `libva-utils`, `pipewire-config-raop`, `pipewire-libs-extra`, `pipewire-utils`, `pulseaudio-utils`, `totem-pl-parser`, `v4l-utils`.

### Base, boot, and system

Eight packages are P1. Add `dbus-daemon`, `dbus-tools`, `systemd-resolved`, `systemd-boot-unsigned`, and `dnf5daemon-server` to `[services]` or `[desk]`. Add `plymouth`, `util-linux-script`, and `xdg-terminal-exec` to `[desk]`. `plymouth` is the boot splash package; the theme packages are P3.

`dbus-daemon`, `dbus-tools`, `dnf5daemon-server`, `plymouth`, `systemd-boot-unsigned`, `systemd-resolved`, `util-linux-script`, `xdg-terminal-exec`.

### File systems and storage

Three packages are P1. Add `cryptsetup`, `veritysetup`, and `integritysetup` to `[desk]` or `[services]`. These are the encryption and verified-boot tools. Meja already has `exfatprogs` and `f2fs-tools`; the rest of the file system surface is P2.

`cryptsetup`, `integritysetup`, `veritysetup`.

### Power, sensors, and monitoring

Six packages are P1. Add `power-profiles-daemon`, `thermald`, `lm_sensors`, `pciutils`, `sysstat`, and `powertop` to `[desk]`. These are the power and thermal controls that GNOME Settings exposes. DEsk may not have a settings panel for them, but the daemons and tools are still useful.

`lm_sensors`, `pciutils`, `power-profiles-daemon`, `powertop`, `sysstat`, `thermald`.

### Printing and scanning

Sixteen packages are P1. Add the CUPS filter stack, the HPLIP and GutenPrint driver packages, the SANE backends, and the foomatic and Foo2ZJS engines to `[desk]`. Meja already has CUPS, CUPS filters, Ghostscript, IPP USB, and Poppler. This closes the driver gap without changing the printing architecture.

`c2esp`, `foo2zjs`, `foomatic-db-filesystem`, `gutenprint`, `gutenprint-cups`, `gutenprint-libs`, `hplip`, `hplip-common`, `hplip-libs`, `libieee1284`, `sane-backends`, `sane-backends-drivers-cameras`, `sane-backends-drivers-scanners`, `sane-backends-libs`, `system-config-printer-libs`, `system-config-printer-udev`.

### Security and smartcard

Fourteen packages are P1. Add the fingerprint, TPM, smartcard, PAM, and crypto utilities to `[desk]`. This is the security surface that is completely absent today.

`cracklib-dicts`, `crypto-policies-scripts`, `fprintd`, `fprintd-pam`, `gnupg2-utils`, `gnutls-utils`, `keyutils`, `opensc`, `openssh-askpass`, `pcsc-lite`, `pcsc-lite-ccid`, `pkcs11-helper`, `tpm2-tools`, `xmlsec1`.

### Media, codecs, and GPU

One package is P1: `mesa-libGLU`. The rest of the media and GPU surface is already present. The two gaps are `dvb-tools` (P3) and `mesa-libGLU` (P1).

## 5. Second wave and deferred

The second wave is 160 P2 gaps. The deferred wave is 16 P3 gaps. These are real gaps, but they need a product decision or a larger integration. The table summarizes the area; the full package list is in the TSV.

| Area | P2 gap | P3 gap | Scope question |
| --- | ---: | ---: | --- |
| Networking | 25 | 0 | NFS, CIFS, Samba, iSCSI, and directory tools. Are they in Meja storage story? |
| Command-line tools | 13 | 0 | BSD tar and cpio aliases, fzf, just, mtr, syncthing, and the remaining CLI tools. |
| Audio and Bluetooth | 8 | 0 | GStreamer codecs, LCMS, Argyll, and the remaining camera plugins. |
| Input methods and remap | 20 | 2 | IBus and Fcitx engines, M17N, Mozc, Hangul, Pinyin, and emoji picker. Is input localization in scope? |
| File systems and storage | 10 | 2 | FUSE, EROFS, quota, blockdev layers, and kmscon. cryptsetup, veritysetup, and integritysetup are P1. |
| Desktop integration and applications | 5 | 5 | App indicators, Qt6, Zenity, Malcontent, and the Utah/Bluefin identity tools. |
| Device and peripheral support | 0 | 2 | libratbag and OpenRGB. Device-specific, not core desktop. |
| Base, boot, and system | 10 | 3 | Flatpak, FWUPD, DracUT live, ISO tools, sudo-rs, and Plymouth themes. |
| Power, sensors, and monitoring | 23 | 0 | Observability, NVMe, SMBIOS, tracing, and the remaining profiling tools. |
| Virtualisation and containers | 14 | 0 | QEMU, libvirt, Toolbox, Distrobox, Buildah, Waypipe, SPICE, and the VM agents. |
| Printing and scanning | 8 | 0 | Vendor scanner and printer drivers. Add only the drivers your users need. |
| Security and smartcard | 2 | 0 | GnuPG SmIME and smartcard support. The P1 core is already listed. |
| Configuration and service files | 22 | 1 | The non-GNOME dakota-config and gnome-os-config files. They ship files, not daemons. |
| Media, codecs, and GPU | 0 | 1 | DVB is the P3 item. The rest are codec and media plugins. |

The deferred or decision-gated items include `kanata`, `ydotool`, `libratbag-ratbagd`, `openrgb-udev-rules`, `dvb-tools`, `kmscon`, `kmscon-pango`, `plymouth-system-theme`, `plymouth-theme-spinner`, `sudo-rs`, the four `oo7-*` packages, `pam_oo7`, `bluefin-cli`, `fastfetch`, `fish`, `gum`, `ptyxis`, and `dakota-config-custom-command-menu-dconf`.

The `oo7-*` and `pam_oo7` packages are a Secret Service redesign. They replace `gnome-keyring`, which Meja does not use in the same way. They are a decision, not a package add. `sudo-rs` replaces the base `sudo`. It is a swap, not an add. Meja has no `[swap]` section today.

## 6. What Meja already has

The Meja image has 56 of the 377 non-GNOME runtime packages. Only 6 are explicit in Meja's manifest. The other 50 arrived as dependencies of the desktop, the portal, or the base image. That is good for parity, but it means the manifest does not describe the full runtime surface. The matrix treats "present in the image" as the real test.

| Component | Present packages |
| --- | --- |
| Networking | `NetworkManager-wifi`, `avahi`, `iw`, `nss-mdns`, `wireless-regdb`, `wpa_supplicant` |
| Fonts and languages | `default-fonts-core-sans` |
| Command-line tools | `acl`, `file`, `less`, `which` |
| Audio and Bluetooth | `gstreamer1-plugins-bad-free`, `gstreamer1-plugins-bad-free-libs`, `intel-mediasdk`, `intel-vpl-gpu-rt`, `libvpl`, `openal-soft`, `openh264`, `soundtouch` |
| File systems and storage | `exfatprogs`, `f2fs-tools` |
| Desktop integration and applications | `gst-editing-services`, `gupnp-av`, `gupnp-dlna`, `rygel`, `switcheroo-control` |
| Device and peripheral support | `bolt`, `ethtool`, `hdparm` |
| Base, boot, and system | `bootc`, `bootupd`, `desktop-file-utils`, `ostree`, `ostree-libs`, `uriparser`, `wl-clipboard`, `xdg-desktop-portal`, `xdg-utils` |
| Printing and scanning | `cups`, `cups-browsed`, `cups-client`, `cups-filters`, `cups-ipptool`, `ghostscript`, `ipp-usb`, `poppler-utils` |
| Security and smartcard | `pinentry`, `pinentry-gnome3` |
| Media, codecs, and GPU | `ffmpeg-free`, `libavcodec-free`, `libavdevice-free`, `libavfilter-free`, `libavformat-free`, `libavutil-free`, `libswresample-free`, `libswscale-free` |

The Meja manifest explicitly lists 6 runtime packages: `bootc`, `bootupd`, `cups`, `ffmpeg-free`, `wl-clipboard`, and `xdg-desktop-portal`. The rest of the 56 are dependencies. If Meja wants a manifest that describes the image, the next step is to promote the important dependencies to explicit entries.

## 7. Out of scope

These rows are in the 444-row TSV but are not part of the 377-package runtime surface. They are recorded so the matrix is complete and so nobody mistakes them for gaps.

### GNOME stack (47 rows, 13 present, 34 gaps)

Meja already carries 13 GNOME packages because GDM pulls them: `gnome-shell`, `mutter`, `gnome-session`, `gnome-settings-daemon`, `gnome-control-center`, `gnome-color-manager`, `gnome-remote-desktop`, `gnome-tour`, `gsettings-desktop-schemas`, `libadwaita`, `gtk4`, `localsearch`, and `xdg-desktop-portal-gnome`. The 34 missing GNOME rows are apps and menus that a DEsk image does not need.

This is the most important identity decision in the matrix. Meja currently has a GNOME stack as a side effect of GDM. If the goal is a true DEsk image, the next step is to replace GDM with a direct session launcher. That is a larger change than adding non-GNOME packages. Do not add GNOME packages to close non-GNOME gaps.

### Build-time packages (10 rows, all gaps)

`dbus-devel`, `glib2-devel`, `meson`, `sassc`, `unzip`, `gcc`, `gcc-c++`, `make`, `m4`, and `tcl`. These are in Utah's `[build]` section or are build dependencies of GNOME extension builds. Meja builds its own packages in the `meja-build` container. It does not need them in the runtime image.

### Unavailable (5 rows)

`anaconda-live`, `firefox`, `grub2-efi-x64-cdboot`, `ibus-rime`, and `slitherer`. Utah documents these as unavailable from its enabled repositories. Meja inherits the same repositories, so the same applies. Each has a tracking issue in Utah. They are not first-wave work.

### GNOME-adjacent and build-time rows in Security (5 rows)

`oo7-cli`, `oo7-daemon`, `oo7-portal`, `pam_oo7`, and `setools-console`. The four `oo7` packages are a Secret Service redesign. `setools-console` is a build-time SELinux policy tool. They are not part of the 377-package runtime surface.

## 8. Cross-cutting blockers and decisions

### libdisplay-info sonames

Meja builds `libdisplay-info03` 0.3.0 for `libdisplay-info.so.3`. The factory provides `libdisplay-info` 0.4.0 for `.so.4`. The two can coexist when the sonames differ. The risk is a package that links `.so.3` but gets loaded against the 0.4 ABI, or a package that requires `.so.4` while Meja only has `.so.3`. Check the `Requires` of any new package that mentions `libdisplay-info`. DEsk's wlroots 0.18 path needs the 0.3 soname. Keep both packages until the 0.20 move.

### wlroots 0.18

Meja builds wlroots 0.18.3. Utah's GNOME stack uses a newer wlroots. The non-GNOME packages that link wlroots are already built for 0.18: `desk`, `grim`, `slurp`, and `xdg-desktop-portal-wlr`. Do not add a package that requires wlroots 0.20 symbols. Check versioned `Requires` on `libwlr-*.so.0` and the `wlr/…` headers.

### GDM and the GNOME stack

Meja's image has `gnome-shell`, `mutter`, `gnome-control-center`, `gtk4`, and `libadwaita` because GDM pulls them. That is 13 GNOME contract rows. The DEsk session itself is DEsk, but the image is not GNOME-free. Replacing GDM with a direct session launcher is a separate, larger decision. It may simplify the image and remove a lot of GNOME weight, but it changes login, greetd, and session setup. Treat it as its own project.

### sudo and the Secret Service

Utah uses `sudo-rs` and `oo7-daemon` plus `pam_oo7` in place of GNU `sudo` and `gnome-keyring`. Meja uses GNU `sudo` and does not use the GNOME keyring stack. Adding `sudo-rs` would conflict with the base `sudo`; it needs a `[swap]` entry. Adding `oo7` is a session and Secret Service redesign. Both are Utah identity decisions. They are not first-wave non-GNOME gaps.

### Audio stack

Meja uses PulseAudio. Utah uses PipeWire with a PulseAudio compatibility layer. The P1 audio packages include PipeWire diagnostics (`pipewire-utils`, `pipewire-libs-extra`, `pipewire-config-raop`) and ALSA tools. They do not switch the default sound server. Decide whether Meja stays on PulseAudio or moves to PipeWire. If it moves, the migration is a project, not a package list.

### Flatpak

Utah ships `flatpak` and uses Flatpak for apps. Meja does not. This is a large operational parity item: app installation, runtimes, permissions, and the preinstall hooks. `flatpak` and `flatpak-spawn` are P2. Add them only with an app policy and a remote strategy. They are not a drop-in package add.

### Firmware and microcode

The 11 firmware packages are high value and low effort. Add them to `[hardware]`. Firmware lets a driver load its device blob; it does not prove that the device works. Validate association and audio on target hardware after the install.

### NetworkManager plugins

Meja has NetworkManager and `NetworkManager-wifi`. The gap is the Bluetooth, WWAN, OpenVPN, OpenConnect, TUI, and connectivity-config packages. These are low effort and high value. Add them to `[desk]`. `ModemManager` is the mobile broadband daemon and is a separate decision.

## 9. Recommended sequence

### Tier 0: lock the matrix

- Add `scripts/utah-parity.py` and the TSV and snapshot files.
- Run `python3 scripts/utah-parity.py --check` in CI or before each manifest change.
- Record the current counts in this document. Update the counts when the Meja image or the Utah baseline changes.
- Make the script fail when a package is unassigned, when a runtime row appears without a priority, or when the TSV drifts.

### Tier 1A: firmware and base system

Add the 11 firmware packages, `dbus-daemon`, `dbus-tools`, `systemd-resolved`, `systemd-boot-unsigned`, `dnf5daemon-server`, `plymouth`, `util-linux-script`, and `xdg-terminal-exec`. Verify the transaction and the boot. This is small and low risk.

### Tier 1B: command-line tools and fonts

Add the 31 CLI packages and the 15 font and language packages. These are broad wins. Run the headless suite and a font-coverage check for Arabic, CJK, math, symbol, and emoji. Do not add every font at once if the image size matters; group them by script.

### Tier 1C: security and printing

Add the 14 security packages and the 16 printing packages. These are the biggest functional gaps in their areas. Test fingerprint enrollment, TPM enrollment, smartcard login, printing a test page, and scanning a test page. Some of these need hardware. The matrix can prove package presence; it cannot prove the device works.

### Tier 1D: networking, audio, file systems, power, and Mesa GLU

Add the 23 Networking packages, the 17 Audio packages, the 3 file system packages, the 6 power packages, and `mesa-libGLU`. Test Wi-Fi, Bluetooth, VPN, and audio output. Test encrypted volumes and verified-boot tooling on a spare disk. The NetworkManager plugins are low risk. The VPN clients need a server to test. The audio packages are diagnostics; the stack decision comes first.

### Tier 1E: virtualisation, if in scope

If Meja users need containers or VMs, add the 14 virtualisation packages. This includes QEMU, libvirt, Toolbox, Distrobox, Buildah, Virtiofsd, and the guest agents. If not, mark the area out of scope. Do not add a half-virtualisation image.

### Tier 2: feature areas

After Tier 1, choose the remaining P2 areas by user need: input methods, storage and file sharing, power and monitoring, desktop integration, and the configuration packages. The configuration packages are cheap but they ship files. Test each one on a fresh install.

### Tier 3: decisions

Decide on `sudo-rs`, `oo7`, the audio stack, Flatpak, the GNOME/GDM stack, input methods, and the Utah/Bluefin identity packages. These are product decisions. They should not be buried in a package manifest.

## 10. Conflicts and resolution checks

The matrix proves package availability. It does not prove that a Meja transaction resolves. Before adding a batch, run a resolution check against the Meja repos. The Meja script is:

```sh
python3 scripts/install-packages.py --resolve packages/base.toml packages/meja.toml
```

Or use DNF directly in the build container. Check these specific risks:

- `libdisplay-info`: both `.so.3` and `.so.4` may be present. Verify that no new package requires the wrong soname.
- `wlroots`: keep 0.18.3. Verify that no new package requires 0.20 symbols.
- `sudo`: `sudo-rs` is a swap. Do not add it as a normal package.
- `flatpak`: adding the daemon is safe, but the first app install needs a remote and runtimes. Plan the policy separately.
- `pipewire`: adding PipeWire libraries does not switch the sound server. Do not add a conflicting sound stack without a migration plan.
- GNOME dependencies: some non-GNOME packages may pull GNOME libraries. That is acceptable if they are already present. Check that no new package pulls `gnome-shell` or `mutter` for a non-GNOME reason.

## 11. Acceptance criteria

- The matrix is generated from the manifests and the two RPM snapshots. `python3 scripts/utah-parity.py --check` passes.
- Every Utah contract row is marked present, gap, out of scope, or unavailable. There are no unassigned packages.
- The first wave resolves in a Meja transaction and passes the headless suite.
- The image still boots and the DEsk session starts.
- The matrix records the snapshot date and the image IDs. It is refreshed when the Meja image or the Utah baseline changes.
- Package presence is not treated as functional parity. Firmware, Bluetooth, printing, scanning, VPN, and audio still need device tests.

## 12. Non-goals and open questions

Non-goals:

- Do not make Meja a GNOME image. The GNOME rows are recorded, not targeted.
- Do not add build-time tools to the runtime image. Build in `meja-build`.
- Do not claim that the Utah package list is the Meja package list. The images have different desktops and different identities.
- Do not add a Fedora runtime repository. Utah policy and Meja policy agree.

Open questions for the owner:

1. Is Flatpak in scope for Meja? This changes the app story and the image size.
2. Is PipeWire in scope, or does Meja stay on PulseAudio?
3. Are virtualisation and containers in scope for Meja users?
4. Is the GDM and GNOME dependency stack in scope for removal?
5. Are input methods in scope? DEsk can use IBus and Fcitx, but the desktop integration matters.
6. Are `sudo-rs` and `oo7` in scope? They are Utah identity decisions, not non-GNOME package gaps.

## 13. Regenerating the matrix

The checked-in snapshots are:

- `docs/matrices/utah-rpms.txt`: the Utah image package list, 1,544 names.
- `docs/matrices/meja-rpms.txt`: the Meja image package list, 814 names.
- `docs/matrices/utah-parity.tsv`: the 444-row contract matrix.

Regenerate the TSV with:

```sh
python3 scripts/utah-parity.py --out docs/matrices/utah-parity.tsv
```

Check it without writing:

```sh
python3 scripts/utah-parity.py --check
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

Then copy the new lists into `docs/matrices/` and regenerate the TSV. The script reads the manifests from `/home/ubuntu/desk/utah` by default. Pass `--utah-repo` if the checkout is elsewhere.

The script is a reporting and drift-check tool. It does not install packages. It does not decide the product scope. The component map and the P1/P3 sets are reviewable data. A new package that is not in the map lands in `Unassigned` and the script prints it. That is deliberate.

## 14. Evidence and provenance

- Meja image: `localhost/meja:test`, image ID `7cf3cd38e9f8`, captured 2026-12-05.
- Utah image: `ghcr.io/projectbluefin/utah:testing@sha256:dca043cffd1fd97646cc609916369539cad0ea39309e4c9de7ca937fb621ba02`, from `baselines/utah/rpms.tsv`.
- Utah manifests: `packages/base.toml` and `packages/utah.toml` at commit `8dc0154ff4d45c0037bc0318cbff7c59188cc6be`.
- Hummingbird repodata: `public-hummingbird-x86_64-rpms`, 38,940 names.
- Utah factory repodata: the pinned `utah-packages` OCI image at `sha256:0bdb5f0fab650cb946b9cc26f5ca2138d27f20b9c23f76f1d775516584f9da1e`, 2,943 names.
- Script: `scripts/utah-parity.py`.
- Appendix: `docs/matrices/utah-parity.tsv`.

The matrix is a snapshot. The Utah image and the Meja image move. Refresh the snapshots and rerun the check when either changes. The component map is the part a human reviews. The counts are generated.