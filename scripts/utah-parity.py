#!/usr/bin/env python3
"""Compare Meja's installed packages with Utah's non-GNOME parity surface.

This script is the data source for `docs/matrices/UTAH-PARITY.md`. It reads:

  * the Utah manifests in --utah-repo (packages/base.toml, packages/utah.toml)
  * a measured Meja RPM list (--meja-rpms)
  * a measured Utah RPM list (--utah-rpms)

It writes a TSV with one row per Utah contract package. The TSV is the machine
readable appendix. The Markdown document is generated from the same data with
`--markdown`.

The script does not install anything. It is a reporting and drift-check tool.

Usage:
  python3 scripts/utah-parity.py \
    --meja-rpms /tmp/meja-rpms.txt \
    --utah-rpms docs/matrices/utah-rpms.txt \
    --out /tmp/utah-parity.tsv

  python3 scripts/utah-parity.py --check

`--check` compares the computed rows with docs/matrices/utah-parity.tsv and
fails on drift. It does not require podman or network access.
"""

from __future__ import annotations

import argparse
import collections
import datetime
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_TSV = ROOT / "docs/matrices/utah-parity.tsv"

# Packages that are part of the GNOME desktop stack or a GNOME app. They are
# not part of Meja's non-GNOME parity surface. This list is deliberately
# explicit. A new GNOME package must be added here or it will be treated as a
# non-GNOME gap.
GNOME = set("""
gnome-shell mutter gnome-session gnome-settings-daemon gnome-control-center
gnome-menus gnome-backgrounds gnome-user-docs gnome-tour gnome-user-share
gnome-initial-setup gnome-browser-connector gnome-app-list gnome-remote-desktop
gnome-color-manager gnome-tweaks gnome-ponytail-daemon python3-gnome-ponytail-daemon
gnome-rounded-blur gnome-extensions-app gnome-software gnome-terminal-nautilus
gtk4 libadwaita gsettings-desktop-schemas xdg-desktop-portal-gnome
nautilus nautilus-gsconnect localsearch yelp-libs yelp-xsl gvfs-afc gvfs-gphoto2
gvfs-gphoto2 gvfs-mtp gvfs-nfs orca papers-libs papers-nautilus papers-thumbnailer
speech-dispatcher speech-dispatcher-espeak-ng speech-dispatcher-utils
gnome-disk-utility gnome-epub-thumbnailer glycin-thumbnailer adw-gtk3-theme
adwaita-fonts-all google-noto-sans-cjk-vf-fonts ibus-unikey
gnome-keyring gnome-keyring-pam
""".split())

# GNOME-adjacent but not part of the GNOME desktop. These are recorded as
# "optional" or "decision" in the matrix. They are not counted as non-GNOME
# parity gaps.
GNOME_ADJACENT = set("""
speech-dispatcher speech-dispatcher-espeak-ng speech-dispatcher-utils
papers-libs papers-nautilus papers-thumbnailer
""".split())

# Build-time packages. They are in Utah's manifests but not in its runtime
# image. Meja builds its own packages in meja-build, so it does not need them
# in the runtime.
BUILD = set("""
dbus-devel glib2-devel meson sassc unzip gcc gcc-c++ make m4 tcl
kernel-headers libstdc++-devel libxcrypt-devel setools-console
""".split())

# The base manifest's fedora section. These are runtime packages unless the
# name is also in BUILD.
BASE_SECTIONS = ("fedora", "fedora_v43", "fedora_v44")

# Components. The order is the order used in the Markdown matrix.
COMPONENTS = (
    "Firmware and microcode",
    "Networking",
    "Audio and Bluetooth",
    "Printing and scanning",
    "Input, remap, and accessibility",
    "Security and smartcard",
    "Media, codecs, and GPU",
    "Containers",
    "Virtual machines and guest agents",
    "File systems and storage",
    "Power, sensors, and monitoring",
    "Base, boot, and system",
    "Command-line tools",
    "Fonts and languages",
    "Configuration and service files",
    "Desktop integration and applications",
    "Device and peripheral support",
    "GNOME",
    "Build tooling",
    "Unavailable / installer",
    "Unassigned",
)

# The package maps are intentionally long. They are the reviewable core of the
# matrix. If a package is not listed, it lands in "Unassigned" and the script
# prints it. That is a deliberate failure mode.
COMPONENT_MAP: dict[str, set[str]] = {
    "Firmware and microcode": set("""
        linux-firmware iwlwifi-dvm-firmware iwlwifi-mld-firmware
        iwlwifi-mvm-firmware iwlegacy-firmware libertas-firmware
        alsa-firmware alsa-sof-firmware alsa-tools-firmware
        intel-vsc-firmware microcode_ctl
    """.split()),
    "Networking": set("""
        ModemManager NetworkManager-bluetooth NetworkManager-config-connectivity-fedora
        NetworkManager-openconnect NetworkManager-openconnect-gnome
        NetworkManager-openvpn NetworkManager-openvpn-gnome NetworkManager-tui
        NetworkManager-wwan wpa_supplicant wireless-regdb iw avahi avahi-tools
        tailscale openvpn openconnect vpnc vpnc-script stoken-libs
        firewall-config iptables-nft bind-utils dnsmasq rpcbind autofs
        nfs-utils nfs-common-utils nfs-client-utils nfs-python-utils
        nfsv3-client-utils nfsv4-client-utils cifs-utils cifs-utils-info
        samba samba-client samba-common-tools samba-winbind
        samba-winbind-clients gvfs-smb libnma libpcap unbound-anchor
        gssproxy krb5-workstation openldap-clients libuser usermode
        iscsi-initiator-utils isns-utils ppp wireguard-tools
    """.split()),
    "Audio and Bluetooth": set("""
        alsa-firmware alsa-sof-firmware alsa-tools-firmware alsa-ucm
        alsa-ucm-utils alsa-utils pulseaudio-utils pipewire-utils
        pipewire-libs-extra pipewire-config-raop bluez-cups intel-gmmlib
        libva-intel-media-driver libva-utils intel-mediasdk
        intel-vpl-gpu-rt libvpl openh264 gst-thumbnailers totem-pl-parser
        argyllcms lcms openal-soft soundtouch gstreamer-plugins-rs
        gstreamer1-plugin-dav1d gstreamer1-plugin-libav
        gstreamer1-plugin-openh264 gstreamer1-plugins-base-tools
        gstreamer1-plugins-ugly-free libcamera-gstreamer libcamera-tools
        libcamera-v4l2 v4l-utils
    """.split()),
    "Printing and scanning": set("""
        sane-backends sane-backends-libs sane-backends-drivers-scanners
        sane-backends-drivers-cameras sane-airscan libsane-airscan
        libsane-hpaio hplip hplip-common hplip-libs gutenprint
        gutenprint-cups gutenprint-libs foomatic-db-filesystem foo2zjs
        c2esp dymo-cups-drivers ptouch-driver splix mpage
        printer-driver-brlaser system-config-printer-libs
        system-config-printer-udev libieee1284 ipp-usb poppler-utils
        ghostscript
    """.split()),
    "Input, remap, and accessibility": set("""
        anthy-unicode fcitx5-gtk ibus-anthy ibus-gtk4 ibus-hangul
        ibus-libpinyin ibus-mozc ibus-typing-booster libhangul libpinyin
        m17n-db m17n-lib mozc emoji-picker kanata ydotool brltty evtest
    """.split()),
    "Security and smartcard": set("""
        opensc pcsc-lite pcsc-lite-ccid pkcs11-helper tpm2-tools fprintd
        fprintd-pam pam_oo7 oo7-cli oo7-daemon oo7-portal cracklib-dicts
        crypto-policies-scripts keyutils gnupg2-scdaemon gnupg2-smime
        gnupg2-utils gnutls-utils xmlsec1 openssh-askpass stoken-libs
        setools-console pam-u2f pamu2fcfg fido2-tools
    """.split()),
    "Media, codecs, and GPU": set("""
        mesa-libGLU ffmpeg-free libavcodec-free libavdevice-free
        libavfilter-free libavformat-free libavutil-free libswresample-free
        libswscale-free libva-intel-media-driver intel-gmmlib libva-utils
        intel-mediasdk intel-vpl-gpu-rt libvpl openh264 gst-thumbnailers
        totem-pl-parser argyllcms lcms openal-soft soundtouch
        gstreamer-plugins-rs gstreamer1-plugin-dav1d gstreamer1-plugin-libav
        gstreamer1-plugin-openh264 gstreamer1-plugins-base-tools
        gstreamer1-plugins-ugly-free libcamera-gstreamer libcamera-tools
        libcamera-v4l2 v4l-utils
    """.split()),
    "Containers": set("""
        buildah distrobox toolbox systemd-container
    """.split()),
    "Virtual machines and guest agents": set("""
        qemu-kvm qemu-guest-agent libvirt-client libvirt-daemon-kvm
        libvirt-daemon-config-network virtiofsd waypipe spice-vdagent
        open-vm-tools hyperv-daemons
    """.split()),
    "File systems and storage": set("""
        fuse-libs bindfs exfatprogs f2fs-tools squashfs-tools erofs-utils
        quota libblockdev-btrfs libblockdev-dm libblockdev-lvm
        libblockdev-mpath cryptsetup veritysetup integritysetup xorriso
        kmscon kmscon-pango
    """.split()),
    "Power, sensors, and monitoring": set("""
        power-profiles-daemon thermald powerstat lm_sensors powertop sysstat
        tiptop nvtop nethogs bpftool bpftop trace-cmd numactl pciutils
        igt-gpu-tools ddcutil sysprof-cli uresourced lshw lsof tcpdump
        nicstat nvme-cli smbios-utils-bin smbios-utils-python gamemode rc-tools
        capstone borgbackup
    """.split()),
    "Base, boot, and system": set("""
        bootc bootupd ostree ostree-libs systemd-boot-unsigned dracut-live
        cryptsetup veritysetup integritysetup plymouth plymouth-system-theme
        plymouth-theme-spinner dnf5daemon-server systemd-resolved dbus-daemon
        dbus-tools libblockdev-btrfs libblockdev-dm libblockdev-lvm
        libblockdev-mpath isomd5sum squashfs-tools erofs-utils systemd-container
        quota util-linux-script xdg-terminal-exec xdg-utils desktop-file-utils
        livesys-scripts sudo-rs uresourced flatpak flatpak-spawn fwupd
        libxcrypt-compat linux-atm-libs newt
    """.split()),
    "Command-line tools": set("""
        bash-completion bc bsdcat bsdcpio bsdtar bsdunzip bzip2 fpaste fzf
        git-credential-libsecret git-lfs gdbm htop iproute-tc just lz4 lzip
        man-db man-pages mtr nano nano-default-editor pciutils pinfo pv rsync
        sqlite tealdeer tmux tree util-linux-script vim-enhanced wget2
        wget2-wget which xxd xxhash xz-lzma-compat zip words
        python-unversioned-command python3-charset-normalizer python3-idna
        python3-pip hostname lsof attr
    """.split()),
    "Fonts and languages": set("""
        abattis-cantarell-fonts default-fonts-core-emoji
        default-fonts-core-mono default-fonts-core-serif
        google-noto-naskh-arabic-vf-fonts google-noto-sans-arabic-vf-fonts
        google-noto-sans-math-fonts google-noto-sans-mono-vf-fonts
        google-noto-sans-symbols-2-fonts google-noto-serif-cjk-vf-fonts
        google-noto-serif-vf-fonts nerd-fonts-symbols stix-fonts
        langpacks-en langpacks-fonts-en
    """.split()),
    "Configuration and service files": set("""
        dakota-config-composefs-loop-udisks-ignore
        dakota-config-firstboot-date dakota-config-kexec-disable
        dakota-config-network dakota-config-sudo-linuxbrew-path
        dakota-config-tailscale-preset dakota-config-tailscale-setup
        dakota-config-udev-groups dakota-config-user-avatars
        dakota-config-uupd dakota-config-flatpak-apps
        dakota-config-custom-command-menu-dconf
        dakota-config-wireplumber-pcsp dakota-config-rpcbind-preset
        dakota-config-ntsync-modules-load gnome-os-config-firewalld
        gnome-os-config-hidraw-udev gnome-os-config-journald-config
        gnome-os-config-modprobe-config gnome-os-config-resolved-fallback-dns
        gnome-os-config-systemd-presets gnome-os-config-uinput
        gnome-os-config-wpa-supplicant-config
    """.split()),
    "Desktop integration and applications": set("""
        libappindicator-gtk3 libayatana-appindicator-gtk3 qt6-qtbase
        mesa-libGLU zenity ptyxis fish bluefin-cli gum fastfetch
        malcontent-tools rygel gupnp-av gupnp-dlna gst-editing-services
        sysprof-cli
    """.split()),
    "Device and peripheral support": set("""
        libratbag-ratbagd openrgb-udev-rules libimobiledevice-utils ifuse
        libcamera-gstreamer libcamera-tools libcamera-v4l2 v4l-utils
        hdparm ethtool bolt
    """.split()),
    "GNOME": set("""
        gnome-shell mutter gnome-session gnome-settings-daemon gnome-control-center
        gnome-menus gnome-backgrounds gnome-user-docs gnome-tour gnome-user-share
        gnome-initial-setup gnome-browser-connector gnome-app-list gnome-remote-desktop
        gnome-color-manager gnome-tweaks gnome-ponytail-daemon python3-gnome-ponytail-daemon
        gnome-rounded-blur gnome-extensions-app gnome-software gnome-terminal-nautilus
        gtk4 libadwaita gsettings-desktop-schemas xdg-desktop-portal-gnome
        nautilus nautilus-gsconnect localsearch yelp-libs yelp-xsl gvfs-afc gvfs-gphoto2
        gvfs-mtp gvfs-nfs orca papers-libs papers-nautilus papers-thumbnailer
        speech-dispatcher speech-dispatcher-espeak-ng speech-dispatcher-utils
        gnome-disk-utility gnome-epub-thumbnailer glycin-thumbnailer adw-gtk3-theme
        adwaita-fonts-all google-noto-sans-cjk-vf-fonts ibus-unikey
        gnome-keyring gnome-keyring-pam gnome-shell-extension-background-logo
        gsettings-desktop-schemas
    """.split()),
    "Build tooling": set("""
        dbus-devel glib2-devel meson sassc unzip gcc gcc-c++ make m4 tcl
        kernel-headers libstdc++-devel libxcrypt-devel
    """.split()),
    "Unavailable / installer": set("""
        anaconda-live slitherer firefox grub2-efi-x64-cdboot ibus-rime
    """.split()),
}

# Packages that are present in Meja but still need a component for the report.
# Merging keeps the main maps above readable.
for _component, _packages in {
    "Networking": "NetworkManager-wifi nss-mdns",
    "Base, boot, and system": "uriparser wl-clipboard xdg-utils glibc-all-langpacks xdg-desktop-portal",
    "Command-line tools": "file less acl syncthing",
    "Audio and Bluetooth": "gstreamer1-plugins-bad-free gstreamer1-plugins-bad-free-libs",
    "Fonts and languages": "default-fonts-core-sans",
    "Security and smartcard": "pinentry pinentry-gnome3",
    "Desktop integration and applications": "switcheroo-control",
    "Printing and scanning": "cups cups-browsed cups-client cups-filters cups-ipptool",
    "Media, codecs, and GPU": "dvb-tools",
}.items():
    COMPONENT_MAP.setdefault(_component, set()).update(_packages.split())


def section_names(manifest: Path, section: str, sub: str | None = None) -> list[str]:
    data = tomllib.loads(manifest.read_text())
    node = data.get(section, {})
    if sub is not None:
        node = node.get(sub, {})
    value = node.get("packages", []) if isinstance(node, dict) else []
    return list(value)


def load_contract(utah_repo: Path) -> tuple[dict[str, list[str]], set[str]]:
    """Return package -> section names, and the set of unavailable names."""
    base = utah_repo / "packages/base.toml"
    overlay = utah_repo / "packages/utah.toml"
    contract: dict[str, list[str]] = collections.defaultdict(list)

    def add(name: str, section: str) -> None:
        if section not in contract[name]:
            contract[name].append(section)

    for section in BASE_SECTIONS:
        for pkg in section_names(base, section):
            add(pkg, "base")
    for section in ("parity", "hardware", "services", "build", "gnome", "unavailable"):
        for pkg in section_names(overlay, section):
            add(pkg, section)
    for pkg in section_names(overlay, "factory", "packages"):
        add(pkg, "factory")
    for pkg in section_names(overlay, "factory", "parity"):
        add(pkg, "factory_parity")

    unavailable = set(section_names(overlay, "unavailable"))
    return dict(contract), unavailable


def load_rpms(path: Path) -> set[str]:
    names: set[str] = set()
    for line in path.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        names.add(line.split()[0])
    return names


def load_meja_manifest() -> set[str]:
    """Names Meja explicitly lists in its contract, not dependency closures."""
    manifest = tomllib.loads((ROOT / "packages/meja.toml").read_text())
    base = tomllib.loads((ROOT / "packages/base.toml").read_text())
    names: set[str] = set()

    def add(node: dict) -> None:
        for key in ("base", "desk", "services", "swap"):
            value = node.get(key, {})
            if isinstance(value, dict):
                names.update(value.get("packages", []))

    add(base)
    add(manifest)
    return names


def component_for(pkg: str) -> str:
    for component in COMPONENTS:
        if pkg in COMPONENT_MAP.get(component, set()):
            return component
    return "Unassigned"


def is_gnome(pkg: str) -> bool:
    return pkg in GNOME or pkg in GNOME_ADJACENT


def is_build(pkg: str) -> bool:
    return pkg in BUILD


def parity_surface(pkg: str, sections: list[str]) -> str:
    if pkg in GNOME:
        return "no (GNOME)"
    if pkg in GNOME_ADJACENT:
        return "optional (GNOME-adjacent)"
    if pkg in BUILD:
        return "no (build-time)"
    if "dakota-config-custom-command-menu-dconf" in pkg:
        return "optional (GNOME extension)"
    if "oo7" in pkg or pkg == "pam_oo7":
        return "yes (Secret Service, approved)"
    if pkg == "sudo-rs":
        return "yes (coexist with sudo, approved)"
    if pkg in {"fish", "ptyxis", "bluefin-cli", "gum", "fastfetch"}:
        return "decision (Utah/Bluefin identity)"
    if pkg in {"kmscon", "kmscon-pango", "plymouth-system-theme", "plymouth-theme-spinner"}:
        return "optional (console/splash)"
    if "dvb-tools" in pkg:
        return "optional (DVB)"
    return "yes"


# A first wave is a recommendation, not a policy. It is the set that is cheap,
# non-GNOME, and useful without a product-scope decision. Everything else in
# the parity surface is second wave unless the parity surface says deferred.
P1 = set("""
linux-firmware iwlwifi-dvm-firmware iwlwifi-mld-firmware iwlwifi-mvm-firmware
iwlegacy-firmware libertas-firmware alsa-firmware alsa-sof-firmware
alsa-tools-firmware intel-vsc-firmware microcode_ctl

ModemManager NetworkManager-bluetooth NetworkManager-wwan
NetworkManager-openvpn NetworkManager-openvpn-gnome
NetworkManager-openconnect NetworkManager-openconnect-gnome
NetworkManager-tui NetworkManager-config-connectivity-fedora
avahi-tools bind-utils firewall-config iptables-nft libnma libpcap ppp
tailscale wireguard-tools openvpn openconnect vpnc vpnc-script stoken-libs

alsa-utils alsa-ucm alsa-ucm-utils pipewire-utils pipewire-libs-extra
pipewire-config-raop pulseaudio-utils bluez-cups gst-thumbnailers
totem-pl-parser gstreamer1-plugin-openh264 libva-utils
libva-intel-media-driver intel-gmmlib libcamera-tools libcamera-v4l2
v4l-utils mesa-libGLU

abattis-cantarell-fonts default-fonts-core-emoji default-fonts-core-mono
default-fonts-core-serif google-noto-naskh-arabic-vf-fonts
google-noto-sans-arabic-vf-fonts google-noto-sans-math-fonts
google-noto-sans-mono-vf-fonts google-noto-sans-symbols-2-fonts
google-noto-serif-cjk-vf-fonts google-noto-serif-vf-fonts
langpacks-en langpacks-fonts-en nerd-fonts-symbols stix-fonts

bash-completion nano nano-default-editor htop tmux tree vim-enhanced rsync
wget2 wget2-wget bc bzip2 lz4 lzip xz-lzma-compat zip man-db man-pages
git-lfs git-credential-libsecret python3-pip python-unversioned-command
python3-idna python3-charset-normalizer sqlite xxd xxhash attr hostname pinfo pv

dbus-daemon dbus-tools systemd-resolved systemd-boot-unsigned dnf5daemon-server
plymouth plymouth-system-theme plymouth-theme-spinner util-linux-script
xdg-terminal-exec

fprintd fprintd-pam tpm2-tools pcsc-lite pcsc-lite-ccid opensc pkcs11-helper
cracklib-dicts crypto-policies-scripts keyutils gnupg2-utils gnutls-utils
xmlsec1 openssh-askpass

power-profiles-daemon thermald lm_sensors pciutils sysstat powertop
cryptsetup veritysetup integritysetup

sane-backends sane-backends-libs sane-backends-drivers-scanners
sane-backends-drivers-cameras hplip hplip-common hplip-libs gutenprint
gutenprint-cups gutenprint-libs foomatic-db-filesystem foo2zjs c2esp
system-config-printer-libs system-config-printer-udev libieee1284

flatpak flatpak-spawn
ibus-gtk4 ibus-anthy ibus-hangul ibus-libpinyin ibus-mozc
ibus-typing-booster anthy-unicode libhangul libpinyin m17n-db m17n-lib
mozc emoji-picker brltty kanata ydotool pam-u2f pamu2fcfg fido2-tools
oo7-cli oo7-daemon oo7-portal pam_oo7 sudo-rs
buildah distrobox toolbox systemd-container
""".split())

P3 = set("""
dvb-tools kmscon kmscon-pango plymouth-system-theme plymouth-theme-spinner
bluefin-cli fastfetch fish gum ptyxis openrgb-udev-rules
libratbag-ratbagd dakota-config-custom-command-menu-dconf
fcitx5-gtk
waypipe spice-vdagent open-vm-tools hyperv-daemons
""".split())


def priority_for(pkg: str, component: str) -> str:
    if pkg in GNOME or pkg in BUILD:
        return "-"
    if pkg in P3:
        return "P3"
    if pkg in P1:
        return "P1"
    return "P2"

def action_for(pkg: str, status: str, parity: str, meja_present: bool) -> str:
    if meja_present:
        return "already present"
    if status == "unavailable":
        return "unavailable, document"
    if parity.startswith("no (build-time)"):
        return "out of scope (build-time)"
    if parity.startswith("no ("):
        return "out of scope (GNOME)"
    if parity.startswith("optional"):
        return "decision (optional)"
    if parity.startswith("decision"):
        return "decision (not a package add)"
    if pkg == "sudo-rs":
        return "add to desk, keep sudo"
    if pkg in {"oo7-cli", "oo7-daemon", "oo7-portal", "pam_oo7"}:
        return "add to desk/services, configure PAM and portal"
    if pkg in {"buildah", "distrobox", "toolbox", "systemd-container"}:
        return "add to desk"
    if pkg in {"qemu-kvm", "qemu-guest-agent", "libvirt-client",
               "libvirt-daemon-kvm", "libvirt-daemon-config-network",
               "virtiofsd"}:
        return "pilot with VMM Flatpak"
    if pkg in {"waypipe", "spice-vdagent", "open-vm-tools", "hyperv-daemons"}:
        return "defer until VM use case is confirmed"
    if pkg == "fcitx5-gtk":
        return "defer until IBus is proven"
    if pkg in {"flatpak", "flatpak-spawn"}:
        return "add to services, plan app policy"
    if pkg in {"linux-firmware", "microcode_ctl"} or "firmware" in pkg.lower():
        return "add to hardware"
    if pkg in {"fprintd", "fprintd-pam", "tpm2-tools", "pcsc-lite", "pcsc-lite-ccid",
               "opensc", "pkcs11-helper"}:
        return "add to desk"
    if pkg in {"toolbox", "distrobox", "buildah", "qemu-kvm", "libvirt-client",
               "libvirt-daemon-kvm", "libvirt-daemon-config-network", "virtiofsd",
               "systemd-container", "waypipe"}:
        return "add to desk if virtualisation is in scope"
    if pkg in {"NetworkManager-bluetooth", "NetworkManager-wwan",
               "NetworkManager-openvpn", "NetworkManager-openvpn-gnome",
               "NetworkManager-openconnect", "NetworkManager-openconnect-gnome",
               "NetworkManager-tui", "NetworkManager-config-connectivity-fedora"}:
        return "add to desk"
    if pkg in {"alsa-utils", "alsa-ucm", "alsa-ucm-utils", "pipewire-utils",
               "pipewire-libs-extra", "pipewire-config-raop", "pulseaudio-utils"}:
        return "add to desk"
    if pkg in {"flatpak", "flatpak-spawn"}:
        return "add to services, plan app policy"
    if pkg in GNOME_ADJACENT:
        return "decision (GNOME-adjacent)"
    if pkg in BUILD:
        return "build-time, not runtime"
    return "add to desk"


def build_rows(
    contract: dict[str, list[str]],
    unavailable: set[str],
    meja_rpms: set[str],
    meja_manifest: set[str],
) -> list[dict[str, str]]:
    rows: list[dict[str, str]] = []
    for pkg in sorted(contract):
        sections = contract[pkg]
        if pkg in unavailable:
            status = "unavailable"
        elif pkg in meja_rpms:
            status = "present"
        else:
            status = "gap"
        component = component_for(pkg)
        if status == "unavailable":
            parity = "unavailable (documented)"
        else:
            parity = parity_surface(pkg, sections)
        rows.append(
            {
                "package": pkg,
                "sections": ",".join(sections),
                "status": status,
                "component": component,
                "parity_surface": parity,
                "priority": "-" if status == "unavailable" else priority_for(pkg, component),
                "action": action_for(pkg, status, parity, pkg in meja_rpms),
                "in_gnome": "yes" if component == "GNOME" or is_gnome(pkg) else "no",
                "in_build": "yes" if component == "Build tooling" or is_build(pkg) else "no",
                "in_meja_manifest": "yes" if pkg in meja_manifest else "no",
            }
        )
    return rows


def write_tsv(rows: list[dict[str, str]], out: Path) -> None:
    fields = [
        "package", "sections", "status", "component", "parity_surface",
        "priority", "action", "in_gnome", "in_build", "in_meja_manifest",
    ]
    lines = ["\t".join(fields)]
    for row in rows:
        lines.append("\t".join(row[f] for f in fields))
    out.write_text("\n".join(lines) + "\n")


def markdown_table(rows: list[dict[str, str]], fields: list[str], headers: list[str]) -> str:
    out = ["| " + " | ".join(headers) + " |", "|" + "|".join("---" for _ in headers) + "|"]
    for row in rows:
        out.append("| " + " | ".join(row[f] for f in fields) + " |")
    return "\n".join(out)


def default_utah_repo() -> Path:
    here = Path(__file__).resolve()
    candidates = [here.parents[2] / "utah", Path.cwd() / "utah"]
    for candidate in candidates:
        if (candidate / "packages" / "base.toml").is_file():
            return candidate
    return here.parents[2] / "utah"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--utah-repo", type=Path, default=None)
    parser.add_argument("--meja-rpms", type=Path,
                        default=ROOT / "docs/matrices/meja-rpms.txt")
    parser.add_argument("--utah-rpms", type=Path,
                        default=ROOT / "docs/matrices/utah-rpms.txt")
    parser.add_argument("--out", type=Path, default=DEFAULT_TSV)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--markdown", action="store_true")
    args = parser.parse_args()

    utah_repo = args.utah_repo or default_utah_repo()
    if not (utah_repo / "packages" / "base.toml").is_file():
        parser.error(f"Utah manifest not found at {utah_repo}. Pass --utah-repo PATH.")
    contract, unavailable = load_contract(utah_repo)
    meja_rpms = load_rpms(args.meja_rpms) if args.meja_rpms else set()
    utah_rpms = load_rpms(args.utah_rpms) if args.utah_rpms else set()

    meja_manifest = load_meja_manifest()
    rows = build_rows(contract, unavailable, meja_rpms, meja_manifest)
    unassigned = [r for r in rows if r["component"] == "Unassigned"]
    if unassigned and not args.check:
        print("Unassigned packages (add them to COMPONENT_MAP):", file=sys.stderr)
        for row in unassigned:
            print(f"  {row['package']}", file=sys.stderr)

    if args.markdown:
        runtime = [r for r in rows if r["in_gnome"] != "yes" and r["in_build"] != "yes" and r["status"] != "unavailable"]
        present = sum(1 for r in runtime if r["status"] == "present")
        gaps = sum(1 for r in runtime if r["status"] == "gap")
        print(f"contract={len(rows)} runtime={len(runtime)} present={present} gaps={gaps}")
        print(f"explicit_meja_manifest={sum(1 for r in runtime if r['in_meja_manifest'] == 'yes')}")
        print()
        print("component\ttotal\tpresent\tgap\texplicit")
        for component in COMPONENTS:
            comp_rows = [r for r in runtime if r["component"] == component]
            if not comp_rows:
                continue
            print(
                f"{component}\t{len(comp_rows)}\t"
                f"{sum(1 for r in comp_rows if r['status'] == 'present')}\t"
                f"{sum(1 for r in comp_rows if r['status'] == 'gap')}\t"
                f"{sum(1 for r in comp_rows if r['in_meja_manifest'] == 'yes')}"
            )
        return 0

    if args.check:
        if not args.out.exists():
            print(f"missing {args.out}", file=sys.stderr)
            return 1
        import tempfile
        with tempfile.NamedTemporaryFile("w", delete=False) as fh:
            write_tsv(rows, Path(fh.name))
            tmp = Path(fh.name)
        try:
            old = args.out.read_text()
            new = tmp.read_text()
        finally:
            tmp.unlink()
        if old != new:
            print("drift: docs/matrices/utah-parity.tsv is out of date", file=sys.stderr)
            return 1
        print(f"OK: {len(rows)} contract rows match {args.out}")
        return 0

    write_tsv(rows, args.out)
    print(f"wrote {args.out} ({len(rows)} rows)")
    return 0


if __name__ == "__main__":
    sys.exit(main())