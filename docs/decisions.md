# Decisions

This file records hard-to-reverse choices. It is not a build log. For build history, failures, and fixes, see `docs/buildlog.md`.

Date: 2026-12-05.

## D1. Use DEsk 0.2.2 for the first image

- Decision: Build DEsk 0.2.2 from the upstream v0.2.2 tag.
- Why: It is the tested desktop. It matches the packaging work already done.
- Status: Current.

## D2. Stay on wlroots 0.18.3 for the first image

- Decision: Build wlroots 0.18.3 from the official release and ship DEsk without a patch series.
- Why: DEsk 0.2.2 is tested with 0.18. A move to 0.20 needs a 15-site patch series in `src/wm.c`. It also changes Xwayland and night-light behavior.
- Status: Current. Revisit after the image boots and screen sharing is proven.

## D3. Do not use the published wlroots 0.20.2 RPM for M1

- Decision: Build 0.18.3 ourselves. Do not take the 0.20.2 RPM even though TunaOS publishes it.
- Why: The 0.20.2 RPM would trade one spec for a 15-site fork. It would pull an untested Xwayland path into the first image.
- Status: Superseded by the revisit condition in D2. Use it only for a deliberate 0.20 experiment.

## D4. Build missing desktop packages as Meja RPMs

- Decision: Build libseat, wlroots0.18, desk, libdisplay-info03, webrtc-audio-processing1, grim, slurp, the two CJK fonts, fonts-klee, and fonts-dejavu-core as Meja RPMs.
- Why: Utah and TunaOS do not publish them for Hummingbird. The runtime should use Hummingbird, utah-packages, and Meja-built packages only.
- Status: Current.

## D5. Prefer Utah and TunaOS for desktop-neutral packages

- Decision: Check `projectbluefin/utah-packages` first, then TunaOS, before building or adding a Fedora package.
- Why: Utah is the desktop parity target. Its packages are tuned for Hummingbird. TunaOS fills some gaps.
- Status: Current.

## D6. Keep Fedora out of the runtime

- Decision: Do not enable Fedora repositories in the runtime image. Remove the temporary Fedora 44 supplemental repo after the missing packages are built or sourced.
- Why: Utah policy and reproducibility. A runtime Fedora repo makes the image depend on an external base.
- Status: Current.

## D7. Use binary package names in the manifest

- Decision: List installed binary packages such as `libwayland-client`, `mesa-libEGL`, and `bluez`. Do not list source names such as `wayland` or `mesa`.
- Why: The resolver matches binary packages. Source names can be missing or ambiguous. Fedora calls the Bluetooth package `bluez`.
- Status: Current.

## D8. Keep `libdisplay-info03` as a separate compatibility package

- Decision: Build and install `libdisplay-info03` for `libdisplay-info.so.3` alongside Utah's `libdisplay-info` 0.4.0 for `.so.4`.
- Why: wlroots 0.18 needs `.so.3`. Utah's 0.4.0 only provides `.so.4`. Both sonames are needed.
- Status: Current. Meja builds the runtime and devel packages from the upstream 0.3.0 source. The devel package is what wlroots builds against.

## D9. Build fonts as Meja RPMs

- Decision: Build the two CJK fonts from upstream source zips. Package Klee One and DejaVu core from upstream TTFs with their OFL/LICENSE files.
- Why: DEsk needs these fonts. The runtime repos do not provide them. A full FontForge DejaVu build is not needed for the core fonts.
- Status: Current.

## D10. Build `xdg-desktop-portal-wlr` 0.9.0 from upstream

- Decision: Build the portal backend from upstream v0.9.0. Do not wait for a published Hummingbird package.
- Why: Utah and TunaOS do not publish it for Hummingbird. DEsk needs the wlr portal backend for screen sharing and screenshots. Version 0.9.0 uses `wlr-screencopy`, so it fits the 0.18 API. It does not use `ext-image-copy`.
- Status: Current.

## D11. Use DEsk's own screen chooser

- Decision: Use `desk-screen-chooser` with `chooser_type=dmenu` in the portal config.
- Why: DEsk has no layer-shell. The usual choosers (slurp, wofi, bemenu) need it. DEsk's chooser runs an ordinary window. It auto-selects a single screen.
- Status: Current.

## D12. Use the Meja packages OCI as the local repo

- Decision: Build `meja-packages:latest` from `repo/` and copy it into the image. Disable build-time repositories after the install transaction.
- Why: The image stays reproducible. The runtime uses only Hummingbird, utah-packages, and Meja-built packages. Build repos must not be available at runtime.
- Status: Current.

## D13. Add a declarative manifest and contract checks

- Decision: Use `packages/base.toml`, `packages/meja.toml`, `scripts/install-packages.py`, and `scripts/verify-rpm-contract.py`.
- Why: The image must be repeatable and the package set must be checked. The current manifest has 55 contract packages and 0 unavailable entries.
- Status: Current. Update the counts when the package set changes.

## D14. Keep build and decision records

- Decision: Record builds, failures, fixes, and product choices in `docs/buildlog.md` and `docs/decisions.md`.
- Why: The work has many failed attempts and hard-to-reverse choices. Future sessions need the evidence, not just the result.
- Status: Current.

## D15. Keep commits atomic by scope

- Decision: Make one logical change per commit.
- Why: Review and rollback are easier. The project already uses this convention.
- Status: Current.

## D16. Treat pixman/headless ScreenCast as a known limit

- Decision: Do not claim ScreenCast works on a pixman or headless desk. Test it only on a GL/DRM host.
- Why: xdg-desktop-portal-wlr 0.9.0 needs `linux-dmabuf` for the wlr-screencopy path. A pixman renderer has no DMA-BUF. This is a 0.18 limitation, not a portal build failure.
- Status: Known limit. Per-window capture still needs wlroots 0.20/ext-image-copy.

## D17. Defer wlroots 0.20 until the image boots

- Decision: Keep 0.18 for now. Verify the Xwayland crash workarounds and the night-light pixman path before considering 0.20.
- Why: 0.20 has 15 call sites in `src/wm.c`. Two of them need real code. The payoff is screen sharing and per-window capture, but the risk is too high before a stable boot.
- Status: Deferred. Revisit after the runtime tests pass.

## D18. Sign Meja RPMs and enable gpgcheck in production

- Decision: Keep the local repo unsigned during development. Sign Meja RPMs and set `gpgcheck=1` when the image is ready for daily driving.
- Why: Signing adds key, CI, and verification work. It should not block iteration. An unsigned repo is acceptable for the development scaffold, not for production.
- Status: Deferred until the daily-drive gate. Do not ship an unsigned repo as production. See `docs/rpm-signing.md` for the release procedure.

## D19. Build `libdisplay-info03` from the upstream 0.3.0 source

- Decision: Build `libdisplay-info03` from the upstream 0.3.0 release. Do not repackage the TunaOS-built RPM.
- Why: The package is a compatibility shim for the 0.3.0 soname. A source build gives Meja full build ownership for the runtime and devel packages, removes the TunaOS payload, and makes the build script the single path to the artifact. The devel subpackage keeps the wlroots build on Meja's source. The upstream version fixes the ABI.
- Status: Current.

## D20. Keep TunaOS metadata verification at repo_gpgcheck=0 in the scaffold

- Decision: Use `repo_gpgcheck=0` for the TunaOS repo in the build scaffold. Keep RPM signature checks on.
- Why: libdnf5 rejects the TunaOS subkey for repository metadata. Package signatures are still checked. This is a known risk.
- Status: Open. Fix before production.

## D21. Use Simplified Technical English and no em dashes in project docs

- Decision: Write prose in Simplified Technical English. Do not use em dashes (U+2014).
- Why: The user asked for shared understanding and clean prose. Short sentences and common words reduce confusion.
- Status: Current. See `AGENTS.md`.

## D22. Use tmux for long-running processes

- Decision: Run long builds, image builds, and tests in tmux. Keep logs in `build/logs/`.
- Why: Long runs can outlive a terminal. tmux keeps them alive and makes output recoverable.
- Status: Current.

## D23. Prioritize a seamless Utah-to-Meja migration

- Decision: Treat package compatibility, file ownership, service behavior, fonts, portal config, and migration steps as first-class quality gates during iteration.
- Why: People switching from Utah to Meja expect the same desktop and behavior. Iteration quality and migration matter more than early production signing.
- Status: Current.

## D24. Treat the Utah non-GNOME parity matrix as a first-class artifact

- Decision: Maintain `docs/matrices/UTAH-PARITY.md`, `docs/matrices/utah-parity.tsv`, and `scripts/utah-parity.py`.
- Why: Utah is the desktop parity target. The matrix separates the non-GNOME runtime surface from the GNOME stack, build tooling, and unavailable packages. It makes the gap measurable and reviewable.
- Scope: Package parity only. Functional parity still needs device, audio, printing, network, and VPN tests.
- Status: Current. The first pass records 444 contract rows: 377 non-GNOME runtime rows, 56 present, 321 gaps (145 P1, 160 P2, 16 P3).
