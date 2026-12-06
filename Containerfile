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

RUN rpm --import /etc/pki/rpm-gpg/RPM-GPG-KEY-redhat-release-2

RUN chmod +x /usr/local/libexec/meja-install-packages \
             /usr/local/libexec/meja-verify-rpm-contract

# Install the contract and verify it before anything else is configured.
RUN /usr/local/libexec/meja-install-packages \
        /usr/share/meja/base.toml /usr/share/meja/meja.toml && \
    /usr/local/libexec/meja-verify-rpm-contract \
        /usr/share/meja/base.toml /usr/share/meja/meja.toml

# The package repositories are build inputs. Disable the factory and local
# repos after the transaction so the image cannot resolve a package from a
# build-only repository at runtime; Hummingbird remains the rolling base.
RUN sed -i 's/^enabled=1$/enabled=0/' /etc/yum.repos.d/utah-packages.repo /etc/yum.repos.d/meja.repo && \
    for f in utah-packages.repo meja.repo; do \
      grep -q '^enabled=0$' "/etc/yum.repos.d/$f" || exit 1; \
    done

# greetd is the login manager; DEsk is the session it starts. Disable GDM
# first so its display-manager alias is removed, then enable greetd so the
# alias points at the greetd unit. GDM stays installed for rollback. The
# image has no running systemd, so this only writes the presets/symlinks.
# The build fails if the display-manager alias does not resolve to greetd.
RUN systemctl disable gdm.service && \
    systemctl enable greetd.service && \
    systemctl enable NetworkManager.service cups.service bluetooth.service && \
    test "$(readlink -f /etc/systemd/system/display-manager.service)" = "/usr/lib/systemd/system/greetd.service"

# Remove build-time residue and leave a clean machine-id.
RUN dnf clean all && rm -rf /var/cache/libdnf5 /var/cache/dnf /var/log/dnf* && \
    rm -f /etc/machine-id /var/lib/systemd/random-seed && \
    : > /etc/machine-id

LABEL org.meja.base="${BASE_IMAGE}" \
      org.meja.factory="${PACKAGE_IMAGE_REF}" \
      org.meja.meja-packages="${MEJA_PACKAGES_IMAGE}" \
      org.meja.desktop="DEsk"