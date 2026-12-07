# Meja image: Hummingbird bootable base + DEsk desktop.
#
# This follows Utah's composition: a digest-pinned Hummingbird base, the
# digest-pinned utah-packages factory repository, and a Meja packages OCI
# holding the packages Meja builds itself (libseat, wlroots0.18, cage, desk,
# libdisplay-info03, libdisplay-info03-devel, webrtc-audio-processing1,
# xdg-desktop-portal-wlr, grim, slurp, and the two Google CJK font
# packages).
# The Meja packages OCI is copied by digest in production; the local default
# is meja-packages:latest.
# Only Hummingbird, utah-packages, and meja-local are used at runtime.
# The factory and local repos are disabled after the install transaction.

ARG BASE_IMAGE=quay.io/hummingbird-community/os-minimal@sha256:7ab39d8c45f8aa748399bcf8d38826b06f00f8efc1e733f1424276a2142bef60
ARG PACKAGE_IMAGE=ghcr.io/projectbluefin/utah-packages
ARG PACKAGE_IMAGE_SHA=sha256:0bdb5f0fab650cb946b9cc26f5ca2138d27f20b9c23f76f1d775516584f9da1e
ARG PACKAGE_IMAGE_REF=${PACKAGE_IMAGE}@${PACKAGE_IMAGE_SHA}
ARG MEJA_PACKAGES_IMAGE=meja-packages:latest

FROM ${PACKAGE_IMAGE_REF} AS packages

FROM ${BASE_IMAGE}

ARG PACKAGE_IMAGE_SHA
ARG MEJA_PACKAGES_IMAGE
ENV MEJA_PACKAGES_IMAGE_SHA=${PACKAGE_IMAGE_SHA}

COPY --from=packages /repository /etc/utah-packages

COPY packages/hummingbird.repo packages/utah-packages.repo packages/meja.repo \
     /etc/yum.repos.d/
COPY packages/RPM-GPG-KEY-redhat-release-2 /etc/pki/rpm-gpg/
COPY --from=${MEJA_PACKAGES_IMAGE} /repository /etc/pki/meja/repo/
COPY scripts/install-packages.py /usr/local/libexec/meja-install-packages
COPY scripts/verify-rpm-contract.py /usr/local/libexec/meja-verify-rpm-contract
COPY packages/base.toml packages/meja.toml /usr/share/meja/
COPY contracts/meja-desktop.toml /usr/share/meja/
COPY packages/oo7-secrets.service packages/oo7-portal.service packages/desk-portals.conf /usr/share/meja/oo7/
COPY scripts/oo7-configure /usr/local/libexec/meja-oo7-configure

RUN rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-redhat-release-2

RUN chmod +x /usr/local/libexec/meja-install-packages \
             /usr/local/libexec/meja-verify-rpm-contract

# Install the contract and verify it before anything else is configured.
RUN /usr/local/libexec/meja-install-packages \
        /usr/share/meja/base.toml /usr/share/meja/meja.toml && \
    /usr/local/libexec/meja-verify-rpm-contract \
        /usr/share/meja/base.toml /usr/share/meja/meja.toml

# oo7 replaces gnome-keyring. The install step removes gnome-keyring and
# gnome-keyring-pam only after pam_oo7 is present, so the removal is two
# packages. This step wires the activation seam, the portal preference, and
# the PAM login path. It fails if gnome-keyring is still installed, if an
# oo7 package is missing, or if the wiring is incomplete.
RUN chmod +x /usr/local/libexec/meja-oo7-configure && \
    /usr/local/libexec/meja-oo7-configure

# The package repositories are build inputs. Disable the factory and local
# repos after the transaction so the image cannot resolve a package from a
# build-only repository at runtime; Hummingbird remains the rolling base.
RUN sed -i 's/^enabled=1$/enabled=0/' /etc/yum.repos.d/utah-packages.repo /etc/yum.repos.d/meja.repo && \
    for f in utah-packages.repo meja.repo; do \
      grep -q '^enabled=0$' "/etc/yum.repos.d/$f" || exit 1; \
    done

# Flathub is the default system Flatpak remote. The build must not depend on
# an HTTPS fetch at image time, so the canonical flathub.flatpakrepo file is
# shipped (packages/flathub.flatpakrepo, sha256
# 3371dd250e61d9e1633630073fefda153cd4426f72f4afa0c3373ae2e8fea03a) and
# imported with --from. The step writes the remote config and the trusted key
# and drops the summary cache that remote-add may fetch. The build fails if
# flathub is not the only system remote or if the GPG check is off.
COPY packages/flathub.flatpakrepo /usr/share/meja/flathub.flatpakrepo
RUN flatpak remote-add --if-not-exists --from --system flathub /usr/share/meja/flathub.flatpakrepo && \
    rm -rf /var/lib/flatpak/repo/tmp/cache && \
    test "$(flatpak remotes --columns=name --system)" = "flathub" && \
    grep -q '^gpg-verify=true$' /var/lib/flatpak/repo/config && \
    test -s /var/lib/flatpak/repo/flathub.trustedkeys.gpg

# greetd is the login manager; DEsk is the session it starts. The image does
# not install gdm, so greetd owns the display-manager alias outright. Apply the
# preset policy so the alias points at the greetd unit.
#
# Use `systemctl preset`, not `systemctl enable`: the first boot of an
# image-based system re-applies the preset policy (99-default-disable.preset
# disables every unit that no preset lists) and drops every enablement the
# presets do not agree with. A plain `enable` therefore did not survive the
# first boot. packages/meja.preset lists the units this image wants on.
# The build fails if the display-manager alias does not resolve to greetd, if
# gdm or gnome-shell came back into the image, or if the greeter command drifts.
COPY packages/meja.preset /usr/lib/systemd/system-preset/50-meja.preset
RUN ! rpm -q gdm gnome-shell gnome-session gnome-settings-daemon gnome-control-center mutter xdg-desktop-portal-gnome && \
    systemctl preset greetd.service NetworkManager.service cups.service bluetooth.service && \
    test "$(readlink -f /etc/systemd/system/display-manager.service)" = "/usr/lib/systemd/system/greetd.service" && \
    test "$(systemctl is-enabled greetd.service)" = "enabled" && \
    grep -qxF 'command = "cage -- gtkgreet --command desk-session"' /etc/greetd/config.toml

# The oo7-daemon user unit has [Install] WantedBy=default.target, but the RPM
# postinstall cannot enable a user unit without a user manager, so an image
# build leaves it disabled and the daemon starts only on the first D-Bus
# client request. Enable it globally for every user, so it starts at session
# start and collects the PAM login secret from the helper inside the helper's
# 120 s window. A late first client would otherwise find the keyring locked.
RUN systemctl --global enable oo7-daemon.service && \
    test -L /etc/systemd/user/default.target.wants/oo7-daemon.service

# Remove build-time residue and leave a clean machine-id.
RUN dnf clean all && rm -rf /var/cache/libdnf5 /var/cache/dnf /var/log/dnf* && \
    rm -f /etc/machine-id /var/lib/systemd/random-seed && \
    : > /etc/machine-id

LABEL org.meja.base="${BASE_IMAGE}" \
      org.meja.factory="${PACKAGE_IMAGE_REF}" \
      org.meja.meja-packages="${MEJA_PACKAGES_IMAGE}" \
      org.meja.desktop="DEsk"