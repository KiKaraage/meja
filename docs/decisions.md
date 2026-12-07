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
- Why: The image must be repeatable and the package set must be checked. The current manifest has 231 contract packages and 0 unavailable entries.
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
- Status: Superseded for priority by D25. The matrix now records 444 contract rows: 382 non-GNOME runtime rows, 241 present, 141 gaps (1 P1, 122 P2, 18 P3).

## D25. Utah parity scope decisions

- Decision: Flatpak is in scope. Start with PulseAudio; the PipeWire migration is P3. Containers are first-class. The minimum VM host stack for a Flatpak VMM pilot is P2; the full VM and guest-agent stack is P3. Multilingual input is in scope, starting with IBus. Add `kanata`, `ydotool`, `brltty`, and the auth packages as P1. Ship `sudo-rs` alongside GNU `sudo` and use `oo7` for secrets as P1.
- Why: These are the owner's product-scope choices. They change the matrix priorities from the default package-driven plan.
- Details: Flatpak P1 is `flatpak` and `flatpak-spawn`; the app set and remote/runtime policy are a separate workstream. PipeWire P1 diagnostics stay, but the server migration is P3. Containers P1 are `buildah`, `distrobox`, `toolbox`, and `systemd-container`. Meja bundles Podman and containerd, like Utah and Dakota. The matrix does not list `containerd` because it is not a Utah contract package; it is part of Meja's runtime bundle. VMM from Flatpak is a pilot. The minimum VM host stack is P2: QEMU/KVM, libvirt, the default network, Virtiofsd, and the guest agent. The full VM and guest-agent stack is P3. The VMM Flatpak app and permission set are open. IBus P1 is the IBus stack, GTK4 module, typing booster, emoji picker, and the Korean, Japanese, and Chinese engines. Confirm the first language list. Fcitx is P3. `sudo-rs` is a coexistence package, not a swap: it ships only `sudo-rs`, `visudo-rs`, and `su-rs` and it requires GNU `sudo`, so it is added beside it. `oo7` is a Secret Service redesign; it needs PAM and portal configuration.
- Status: Current. The matrix priorities and this record reflect the decisions. Batch 1 (130 packages), batch 2a (6 Flatpak and container packages), the U5a security wave (15 packages), the U7 IBus and input wave (16 packages), and the U10 `sudo-rs` package are implemented and verified. The Flatpak app set, remote, and runtime policy remain a separate workstream. The oo7 replace is on `main`: the image has the 4 oo7 packages, no gnome-keyring, the PAM and portal wiring, and a passing headless suite. A spare-disk boot test on a real kernel and systemd proved the console login, wrong-password rejection, the Secret Service, the portal name, and gnome-keyring migration. It also found that automatic PAM unlock did not happen in the plain login sequence. Section 32 of `docs/buildlog.md` fixes that: the pinned `pam_oo7` module started the login helper inside login's session, and the terminal hangup killed the helper before `oo7-daemon` collected the secret. Meja now rebuilds only the PAM module with the upstream detach fix (D29), and the `oo7-daemon` user unit starts at session start. The same boot showed that the image enablement did not survive the first-boot preset pass, so image units now use presets (D28). The matrix is 241 present, 141 gaps, 1 P1 (`power-profiles-daemon`). A graphical login, portal app-id secret read, bootc deployment, and rollback test are still owed.

## D26. Use greetd and gtkgreet for login

- Decision: Replace GDM with greetd and `gtkgreet` for graphical login. Package `greetd`, `agreety`, and `gtkgreet` as Meja RPMs in the Meja packages OCI. Source the packages from TunaOS or build them from upstream. Do not enable the TunaOS repository in the runtime image. Keep `agreety` as the text login fallback. Configure greetd to start `desk-session` after authentication. Add a `desk.desktop` Wayland session entry for parity and discovery by other tools.
- Why: greetd has the smallest dependency set of the display managers reviewed. It starts any PAM-authenticated command, so it fits DEsk without an X session assumption. It also avoids the GNOME stack that GDM pulls in. `gtkgreet` reuses the GTK 3 stack that Meja already carries. LightDM needs an XDMCP build dependency, a greeter build, and a greeter compositor path. sddm adds Qt, KF6, and either Xorg or a separate Wayland greeter compositor. Those costs do not fit the DEsk image.
- Scope: Remove `gdm` from the package manifest and disable `gdm.service`. Enable `greetd.service`. Add `lightdm` and `sddm` to the rejected options in the display manager review. Configure `gtkgreet` in xdg-shell mode first. DEsk has no layer shell, so layer-shell greeters are out of scope. Test the login flow on a GL/DRM host. Treat a pixman or headless greetd test as a configuration check only.
- Status: Implemented on `main`. greetd is enabled through a systemd preset (D28) and starts at boot. Section 32 of `docs/buildlog.md` found one more defect: cage 0.2.0 parses options until `--`, so `cage gtkgreet --command desk-session` stopped with `cage: invalid option -- '-'` and the greeter never ran. The greetd package now writes `cage -- gtkgreet --command desk-session`. The unit starts and the greeter reaches the seat and DRM layer on the TCG spare disk. A graphical render and a real login are still owed on a GL/DRM host.

## D27. Do not commit RPM payloads

- Decision: Do not commit RPM files or `repo/repodata`. Build Meja packages from source in the build container. TTF/OTF fonts are allowed to be committed if the OFL license is included.
- Why: Built RPMs are generated artifacts and can be large. The specs, build scripts, and sources are the source of truth. The desk RPM was 73M and the font RPMs were larger. Removing them keeps the repository reviewable and avoids stale build outputs.
- Status: Current. The working tree no longer tracks RPMs. History was scrubbed of RPM payloads.

## D28. Enable image units with systemd presets, not a bare `systemctl enable`

- Decision: Every unit the image wants enabled at boot must be listed in `packages/meja.preset`, and the Containerfile must enable it with `systemctl preset`. A bare `systemctl enable` is not enough.
- Why: an image is built without a running systemd, so `systemctl enable` only writes symlinks. On the first boot of an image-based system, PID 1 applies the preset policy and replaces those symlinks with the preset decision. `99-default-disable.preset` disables every unit that no earlier preset enables, and the first match wins. greetd has only `Alias=display-manager.service` in its `[Install]` section, so the first-boot pass removed the alias and greetd never started. cups and bluetooth lost their enablement the same way.
- Details: `packages/meja.preset` installs to `/usr/lib/systemd/system-preset/50-meja.preset`. The number must sort before `90-default.preset` and `99-default-disable.preset` because the first matching line wins. The Containerfile asserts that the display-manager alias resolves to greetd and that greetd is enabled.
- Status: Current. greetd, cups, and bluetooth are enabled this way. The boot evidence is in `docs/buildlog.md` section 32.

## D29. Rebuild only the oo7 PAM module, not the whole oo7 stack

- Decision: Build `pam_oo7` from the pinned oo7 commit `e91b98a` with the upstream login-helper detach fix (`e55a1b1`), and leave `oo7-daemon`, `oo7-cli`, and `oo7-portal` at the factory `-1.hum1.bfin` build. Publish the Meja module as release `100` so `meja-local` outranks the factory repository.
- Why: the defect is in the PAM module only. The module starts `oo7-daemon-login` inside login's session, the terminal hangup sends SIGHUP, and the helper dies before the daemon collects the secret. Upstream fixed this after the pinned commit by calling `setsid()` and ignoring SIGHUP in the fork child before `exec`. A full oo7 rebuild would also change the daemon, CLI, and portal, which the boot test already proved. The socket protocol did not change between the two commits, so the rebuilt module talks to the factory daemon.
- Details: `packaging/pam_oo7.spec` and `packaging/pam_oo7-detach-login-helper.patch`. The spec vendors the workspace crates in `%prep` and builds only `-p oo7-pam`. The source SHA-256 is in `packaging/build.sh`. The Containerfile also runs `systemctl --global enable oo7-daemon.service`, because the RPM postinstall cannot enable a user unit without a user manager, so the daemon now starts at session start and collects the PAM secret.
- Status: Current. Revisit when the pinned Utah factory carries an oo7 commit at or after `e55a1b1`; then the Meja module can be dropped and the factory package restored.

## D30. Wire the oo7 password stack through `/etc/pam.d/passwd`

- Decision: Add `password optional pam_oo7.so` to `/etc/pam.d/passwd`, and keep the module out of `/etc/pam.d/system-auth`.
- Why: `passwd(1)` reads only `/etc/pam.d/passwd`, and that file does not include the login or greetd stacks. Adding the password line to `/etc/pam.d/login` and `/etc/pam.d/greetd` alone never reaches the module when the user changes the login password, so the keyring stays encrypted with the old password and the next login cannot unlock it. `system-auth` stays untouched because sudo includes it and the module has no service guard.
- Details: `scripts/oo7-configure` adds and checks the line. The boot test changed the login password, saw the daemon re-encrypt the login keyring, rebooted, and unlocked with the new password (section 32 of `docs/buildlog.md`). A second keyring that holds a different secret is still skipped by the daemon, because the pinned build only re-encrypts a locked keyring when the old secret matches it.
- Status: Current. The password line is in `/etc/pam.d/passwd` on every build. Full multi-keyring re-encryption is an upstream daemon limit, not a wiring gap.

## D31. Remove gdm and the GNOME stack, and name the non-GNOME packages gdm pulled

- Decision: Do not install `gdm`. greetd is the only display manager and gtkgreet on cage is the greeter. The non-GNOME packages that arrived only as gdm's transitive dependencies are named explicitly in `packages/meja.toml` `[desk]`. The Containerfile asserts that `gdm`, `gnome-shell`, `gnome-session`, `gnome-settings-daemon`, `gnome-control-center`, `mutter`, and `xdg-desktop-portal-gnome` are absent.
- Why: gdm is a GNOME display manager. It requires `gnome-shell`, `gnome-session`, and `gnome-settings-daemon`, and gnome-shell requires `mutter`, `gnome-control-center`, `gnome-tour`, `tecla`, and `xdg-desktop-portal-gnome`. Installing it made Meja a GNOME image by accident. greetd, gtkgreet, cage, DEsk, oo7, and PAM already do the login job, and D26 chose them for that reason. Removing gdm removes 139 packages: the GNOME desktop, and also 20 non-GNOME packages that Meja wants. Without the explicit list the same transaction would have dropped wifi (`NetworkManager-wifi`, `wpa_supplicant`, `wireless-regdb`), disk management (`udisks2`, `libblockdev*`, `mdadm`, `xfsprogs`, `btrfs-progs`, `ntfs-3g`, `exfatprogs`, `f2fs-tools`, `udftools`, `nilfs-utils`), the X11 client tools (`xorg-x11-xinit` and its helpers), the GPG pinentry, `gvfs`, and `flatpak-libs`.
- Details: The removal is a manifest change, not a package-file edit. `gdm` leaves the install set and the 20 keepers enter it, so the install transaction never has to remove anything. `dnf5 remove --assumeno gdm` on the previous image shows the 139-package cascade in `build/logs/gnome-remove-dryrun.log`. Three GNOME rows stay because they are library dependencies of packages Meja keeps: `gtk4` (for `ibus-gtk4`, `libnma-gtk4`, and the `NetworkManager-*-gnome` plugins), `gsettings-desktop-schemas` (for `xdg-desktop-portal-gtk` and `glib-networking`), and `localsearch` with `tinysparql` (a hard dependency of `gtk3` and `gtk4`). The GNOME matrix rows go from 13 present to 3 present. The non-GNOME runtime rows do not move: 241 present and 141 gaps before and after.
- Status: Current. The image is `21ade72b6093`, the contract is 250 packages with 0 unavailable, and the headless suite passes 8 host checks and 6 scenarios (93 checks, 15 stubs, one recorded portal skip). A QEMU TCG spare-disk boot proves the boot, greetd enabled and active, the greeter render (`build/logs/greeter-gnome-removal-boot2.png`), the console login, wrong-password rejection, the oo7 automatic unlock, gnome-keyring migration, and the PAM password change. The GNOME removal does not change the login path, so the oo7 and PAM results from section 32 hold and were re-run. What is still owed is a human login at a real display, a GL/DRM ScreenCast test, a bootc-deployed disk, and a live rollback. The `sudo-rs` coexistence package is verified and the swap is not pursued. See `docs/buildlog.md` section 36.
