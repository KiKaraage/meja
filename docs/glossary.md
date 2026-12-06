# Glossary

This file defines terms used in the repo and its docs. Read it with `AGENTS.md` and `docs/decisions.md`.

## Desktop and compositor

- **Compositor**: A program that manages windows and draws the screen. DEsk is a Wayland compositor.
- **DEsk**: The skeuomorphic Wayland desktop in this project. Version 0.2.2. It draws the desk, windows, and tools.
- **Wayland**: The modern compositor protocol and windowing system. DEsk is a Wayland compositor.
- **X11**: The older windowing system. Some apps still use it.
- **Xwayland**: A way to run X11 apps inside a Wayland session. DEsk starts it when an X11 app opens.
- **Idle lock**: A screen lock that starts after a period of inactivity. DEsk supports it in the desktop session.

## Compositor and display libraries

- **DMA-BUF**: A Linux mechanism for sharing memory buffers between graphics drivers and applications.
- **GL/DRM host**: A machine with a working graphics processing unit (GPU), a Direct Rendering Manager (DRM) driver, and OpenGL (GL) support. It is needed for the positive ScreenCast test.
- **layer-shell**: A Wayland protocol for panels and overlays. DEsk does not provide it.
- **llvmpipe**: A software OpenGL implementation. It can provide a GL path on a machine without a GPU, but it is not the same as a GL/DRM host.
- **pixman**: A CPU rendering backend. DEsk uses it in headless tests. It has no DMA-BUF path.
- **wlroots**: A modular library for building Wayland compositors. DEsk uses wlroots 0.18.3.

## Session and seat

- **libseat**: A library that starts and manages Wayland sessions. Meja builds 0.9.3.
- **seat**: The session that connects a user to input and output devices. DEsk uses libseat.
- **seatd**: The reference seat daemon. Meja builds it from seatd 0.9.3.

## Project and image

- **Meja**: This project. It builds a Hummingbird-based image with DEsk.
- **Hummingbird**: The base operating system and repository. The image uses `quay.io/hummingbird-community/os-minimal` as its base. It is Fedora-based.
- **Fedora 44**: The upstream Fedora release used as a build source. It is not enabled in the runtime image.
- **Fedora runtime repository**: A Fedora package repository enabled in the runtime image. Meja does not enable one.
- **Meja packages OCI**: A local Open Container Initiative image that holds Meja-built RPMs. The build copies `repo/`. The image name is `meja-packages:latest`.
- **OCI**: Open Container Initiative. It defines container image formats.
- **podman**: A daemonless container engine. Meja uses it to build and run images.
- **scaffold**: The early development image and repository. It is not for daily driving.

## Build

- **RPM**: The package format used by Fedora and Hummingbird.
- **build root**: The container or environment used to build RPMs. The persistent build container is `meja-build`.
- **build script**: `packaging/build.sh`. It builds Meja RPMs and refreshes `repo/`.
- **BuildRequires**: RPM metadata that lists tools and packages needed to build a package.
- **devel package**: A package that provides headers and build files for compiling other software.
- **rpmbuild**: The command that builds RPMs. The build container uses it.
- **spec file**: An RPM build description. It lists sources, build steps, files, and metadata.

## Package metadata and repository

- **manifest**: A declarative package list. The Meja overlay is `packages/meja.toml`.
- **contract**: The checked package and session files. The verifier compares the image with the manifest.
- **NEVRA**: Name, Epoch, Version, Release, and Architecture of an RPM. It identifies a build.
- **repo/**: The local RPM repository. It contains Meja-built RPMs and repodata. Font RPMs and repodata are generated and ignored.

## Package sources and compatibility

- **desktop-neutral**: A package that does not depend on a specific desktop shell. Utah is the first place to look for these.
- **libdisplay-info03**: A Meja-built compatibility package that provides `libdisplay-info.so.3`. It is built from the upstream 0.3.0 source. Utah's `libdisplay-info` 0.4.0 provides `.so.4`.
- **provenance**: Where a package or build came from. Meja-built packages come from the Meja build script. Packages from Utah or TunaOS come from those repositories.
- **Utah or projectbluefin/utah-packages**: The desktop package factory and repository. It is the main source for desktop-neutral packages. Check it first.
- **TunaOS or tunaos-packages**: Another Hummingbird package source. It has some packages that Utah does not.

## Signing and repository metadata

- **createrepo_c**: A tool that creates metadata for an RPM repository.
- **DNF**: Dandified Yum. The Fedora package manager used to install packages.
- **GPG**: GnuPG. A tool for signing and verifying data. A key pair has a private key for signing and a public key for verification. Meja should use a dedicated release key.
- **gpgcheck**: The RPM signature check. The Meja repo is `gpgcheck=0` during development. Production should set it to 1 after signing.
- **libdnf5**: The DNF library that the build root uses to read repositories.
- **repodata**: The metadata files that describe an RPM repository.
- **repo_gpgcheck**: The repository metadata signature check. It verifies `repodata/repomd.xml`. The scaffold uses `repo_gpgcheck=0` for TunaOS because the build root's libdnf5 rejects its subkey. The Meja repo is also `0` during development. Production should set it to 1 after signing. See `docs/rpm-signing.md` for the release procedure.
- **rpmsign**: A command that signs RPMs. It is provided by the `rpm-sign` package.

## Portals and screen sharing

- **D-Bus**: The message bus that desktop services use. The image uses `dbus-broker`.
- **dbus-broker**: The D-Bus implementation in the runtime image. It is the default.
- **dbus-daemon**: The reference D-Bus implementation. The test used it only to start a session bus.
- **desk-screen-chooser**: DEsk's screen picker. It runs an ordinary window because DEsk has no layer-shell.
- **ext-image-copy-capture**: A newer Wayland protocol for per-window capture. It needs wlroots 0.19 or newer.
- **linux-dmabuf**: A protocol for sharing GPU buffers. wlroots 0.18 needs it for screencast. A pixman renderer does not provide it.
- **PipeWire**: The audio and video streaming service. The portal uses it for screencast streams.
- **PulseAudio**: A sound server for mixing audio. The Meja image includes it. PipeWire can provide a compatible API so older audio apps keep working.
- **portal**: A service that lets apps request desktop functions without touching privileged APIs. `xdg-desktop-portal` is the implementation in Meja.
- **ScreenCast**: The portal interface for sharing a screen or window.
- **Screenshot**: The portal interface for taking a screenshot.
- **wlr-screencopy**: The wlroots protocol for screen capture. xdpw 0.9.0 uses it, but it still needs linux-dmabuf for screencast.
- **xdg-desktop-portal**: The portal service that apps use for screen capture, file choices, and other desktop functions.
- **xdg-desktop-portal-wlr or xdpw**: The wlroots backend for xdg-desktop-portal. Meja builds 0.9.0 from upstream.

## Testing and operations

- **daily drive**: The point when the image is stable enough for normal use. Signing and final checks happen before daily drive.
- **DESK_IDLE_TEST_S**: A test hook that sets the idle lock delay in seconds. Use it to test the lock screen quickly.
- **headless**: Running without a physical display. DEsk can use a virtual headless output for tests.
- **meja-build**: The persistent build container. It has the rpmbuild toolchain. It may not have network or every devel package.
- **meja:test**: The local runtime image name. It should verify 227 contract packages and 0 unavailable.
- **tmux**: A terminal multiplexer. Use it for long-running builds and tests.
- **buildlog**: `docs/buildlog.md`. It records builds, failures, fixes, and evidence.
- **decisions**: `docs/decisions.md`. It records hard-to-reverse choices.
