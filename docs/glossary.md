# Glossary

This file defines terms used in the repo and its docs. Read it with `AGENTS.md` and `docs/decisions.md`.

## Desktop and compositor

- **DEsk**: The skeuomorphic Wayland desktop in this project. Version 0.2.2. It draws the desk, windows, and tools.
- **wlroots**: A modular library for building Wayland compositors. DEsk uses wlroots 0.18.3.
- **Wayland**: The modern compositor protocol and windowing system. DEsk is a Wayland compositor.
- **X11**: The older windowing system. Some apps still use it.
- **Xwayland**: A way to run X11 apps inside a Wayland session. DEsk starts it when an X11 app opens.
- **seat**: The session that connects a user to input and output devices. DEsk uses libseat.
- **libseat**: A library that starts and manages Wayland sessions. Meja builds 0.9.3.
- **seatd**: The reference seat daemon. Meja builds it from seatd 0.9.3.
- **headless**: Running without a physical display. DEsk can use a virtual headless output for tests.
- **pixman**: A CPU rendering backend. DEsk uses it in headless tests. It has no DMA-BUF path.
- **llvmpipe**: A software OpenGL implementation. It can provide a GL path on a machine without a GPU, but it is not the same as a GL/DRM host.
- **GL/DRM host**: A machine with a working GPU and DRM driver. It is needed for the positive ScreenCast test.
- **layer-shell**: A Wayland protocol for panels and overlays. DEsk does not provide it.

## Build and packages

- **Meja**: This project. It builds a Hummingbird-based image with DEsk.
- **Hummingbird**: The base operating system and repository. It is Fedora-based.
- **Fedora 44**: The upstream Fedora release used as a build source. It is not enabled in the runtime image.
- **RPM**: The package format used by Fedora and Hummingbird.
- **NEVRA**: Name, Epoch, Version, Release, and Architecture of an RPM. It identifies a build.
- **build root**: The container or environment used to build RPMs.
- **Meja packages OCI**: A local Open Container Initiative image that holds Meja-built RPMs. The image name is `meja-packages:latest`.
- **OCI**: Open Container Initiative. It defines container image formats.
- **podman**: A daemonless container engine. Meja uses it to build and run images.
- **manifest**: A declarative package list. The Meja overlay is `packages/meja.toml`.
- **contract**: The checked package and session files. The verifier compares the image with the manifest.
- **build script**: `packaging/build.sh`. It builds Meja RPMs and refreshes `repo/`.
- **repo/**: The local RPM repository. It contains Meja-built RPMs and repodata. Font RPMs and repodata are generated and ignored.
- **tmux**: A terminal multiplexer. Use it for long-running builds and tests.
- **BuildRequires**: RPM metadata that lists tools and packages needed to build a package.
- **desktop-neutral**: A package that does not depend on a specific desktop shell. Utah is the first place to look for these.
- **Utah or projectbluefin/utah-packages**: The desktop package factory and repository. It is the main source for desktop-neutral packages. Check it first.
- **TunaOS or tunaos-packages**: Another Hummingbird package source. It has some packages that Utah does not.
- **Fedora runtime repository**: A Fedora package repository enabled in the runtime image. Meja does not enable one.
- **libdisplay-info03**: A Meja compatibility package that provides `libdisplay-info.so.3`. Utah's `libdisplay-info` 0.4.0 provides `.so.4`.
- **gpgcheck**: The RPM signature check. The local Meja repo is still `gpgcheck=0` in the scaffold.
- **repo_gpgcheck**: The repository metadata signature check. The TunaOS repo uses `repo_gpgcheck=0` in the scaffold because libdnf5 rejects its subkey.
- **provenance**: Where a package or build came from. `libdisplay-info03` currently has TunaOS-derived provenance.

## Portals and screen sharing

- **D-Bus**: The message bus that desktop services use. The image uses `dbus-broker`.
- **dbus-broker**: The D-Bus implementation in the runtime image. It is the default.
- **dbus-daemon**: The reference D-Bus implementation. The test used it only to start a session bus.
- **xdg-desktop-portal**: The portal service that apps use for screen capture, file choices, and other desktop functions.
- **xdg-desktop-portal-wlr or xdpw**: The wlroots backend for xdg-desktop-portal. Meja builds 0.9.0 from upstream.
- **ScreenCast**: The portal interface for sharing a screen or window.
- **Screenshot**: The portal interface for taking a screenshot.
- **PipeWire**: The audio and video streaming service. The portal uses it for screencast streams.
- **linux-dmabuf**: A protocol for sharing GPU buffers. wlroots 0.18 needs it for screencast. A pixman renderer does not provide it.
- **wlr-screencopy**: The wlroots protocol for screen capture. xdpw 0.9.0 uses it, but it still needs linux-dmabuf for screencast.
- **ext-image-copy-capture**: A newer Wayland protocol for per-window capture. It needs wlroots 0.19 or newer.
- **desk-screen-chooser**: DEsk's screen picker. It runs an ordinary window because DEsk has no layer-shell.

## Testing and operations

- **meja:test**: The local runtime image name. It should verify 55 contract packages and 0 unavailable.
- **meja-build**: The persistent build container. It has the RPMBUILD toolchain. It may not have network or every devel package.
- **BUILD-LOG**: `docs/BUILD-LOG.md`. It records builds, failures, fixes, and evidence.
- **decisions**: `docs/decisions.md`. It records hard-to-reverse choices.
- **DESK_IDLE_TEST_S**: A test hook that sets the idle lock delay in seconds. Use it to test the lock screen quickly.
- **glossary**: `docs/glossary.md`. It defines project terms.
