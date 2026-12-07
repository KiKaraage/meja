# Handoff: Utah parity implementation

Status: the image is `21ade72b6093` and has 250 contract packages (sudo and sudo-rs coexist, matching Utah), 241 present, 141 gaps, and 1 P1 gap. gdm and the GNOME desktop are removed (D31): the image has no `gnome-shell`, `mutter`, `gnome-session`, `gnome-settings-daemon`, `gnome-control-center`, `libadwaita`, or `xdg-desktop-portal-gnome`. The GNOME matrix rows went from 13 present to 3 present, and the 3 that remain are library dependencies of non-GNOME packages (`gtk4`, `gsettings-desktop-schemas`, `localsearch`). greetd is the only display manager and gtkgreet on cage is the greeter. The oo7 replace is on `main` and unchanged: 4 oo7 packages, no gnome-keyring, the PAM and portal wiring, and a passing 92-check headless suite (8/8 host, 34/34 image facts, 6/6 scenarios, 1 recorded skip). A spare-disk boot on a real kernel and systemd proves the boot, greetd enabled and active, the greeter render (`build/logs/greeter-gnome-removal-boot2.png`), the console login, wrong-password rejection, the oo7 automatic PAM unlock in the plain login sequence, gnome-keyring migration, and password-change re-encryption across a reboot. A graphical login by a human, first-user setup, a portal app-id read, bootc deployment, and rollback are still owed; the missing piece is a display and keyboard, not a GL device. The DEsk walkthrough was corrected to 16 kept and 4 not-captured as `2e69366`, but its frames are still pinned to `505185388c8a` and are stale against `21ade72b6093`. Regenerating them needs its own pass: `desk-preview` writes no file for the 20480x7200 calendar and the 11520x3200 memo on this 7.7 GiB host. The `sudo-rs` swap is still a separate gate. Date: 2026-12-07. Scope: Meja's non-GNOME Utah parity work, the DEsk walkthrough, and the GNOME removal.


## Walkthrough

Done as `230a9ea`. `docs/walkthrough.tsv` lists 20 DEsk features. Sixteen have frames and four are marked not captured. The capture tool is `scripts/meja-walkthrough`, with the in-container producer in `tests/walkthrough/capture.sh`. All long runs go in tmux sessions with logs under `build/logs/`. The pages, frames, and `docs/walkthrough/manifest.json` are checked by `./scripts/meja-walkthrough check`, which reports 16/16 current. The manifest records the frame hashes, the image ID, and the capture input hash. It is a safe subset of the tuna media receipt: no CI run id, no bundle, no signed receipt. The gap is stated in the page. The workflow is documented in `.agents/skills/desk-walkthrough/SKILL.md`. The oo7 replace workflow is documented in `.agents/skills/meja-oo7-replace/SKILL.md`.

This document is the work queue. Each unit below is one atomic commit and one apply/verify cycle. Work the units in order unless a dependency says otherwise. A unit is done only when its acceptance list passes and the result is committed.

Batch 1 is merged and verified. Commit `f162d17` adds the 130 safe P1 packages. The image builds, the 185 package contract passes, and the headless suite passes. U1 is a documentation spike and is committed as `5e089d5`. U3 is the matrix refresh and is committed as `99042bb`. Both passed review. U2 passed its full verification, including a re-run of the headless suite and a second image build.

U4 is merged and verified. Commit `c9f670e` adds Flatpak and the four container tools, takes the contract to 191, and passes the headless suite. Its first pass left the parity document with a stale section 6 table and several old counts. Commit `6e7bcf1` fixes those and the independent review passed all twelve checks, including a full recompute of every number in the document.

Two lessons apply to the remaining units. A docs-only refresh still needs a review pass that recomputes every number. And a batch that installs a replacement service must not be mixed with the packages of the service it replaces.

### U5: split into two units

Pre-flight on the 191-package image: the 21 P1 security packages reduce to 19 manifest additions, because `pkcs11-helper` and `xmlsec1` are already installed as dependencies. The image also ships `gnome-keyring`, which is a Secret Service implementation. `oo7` is meant to replace it, so the four oo7 packages are not a plain add. Split the batch:

- U5a: the 15 non-oo7 security tools. Plain adds, no PAM change.
- U5b: the four oo7 packages (`oo7-cli`, `oo7-daemon`, `oo7-portal`, `pam_oo7`). High risk. Needs a spare image, a portal smoke test, and a decision on gnome-keyring.

After U3 the matrix refresh runs after every package batch. It stays separate from package changes. The refresh commits touch only `docs/matrices/meja-rpms.txt`, `docs/matrices/utah-parity.tsv`, `docs/matrices/UTAH-PARITY.md`, `scripts/test-utah-parity.sh`, `docs/decisions.md`, and this file.

## Verified facts for this pass

- All 130 package names in U2 resolve from the enabled repositories on the current `meja:test` base. `power-profiles-daemon` is the 131st name and it conflicts with the installed `tuned-ppd`; see U2.
- The U2 dry run resolves to 265 installs including dependencies, 6 upgrades, 0 risky swaps, about 600 MiB of downloads, and about 990 MiB of extra disk.
- No package in U2 needs a Fedora runtime repository.
- DEsk 0.2.2 implements the `text_input_v3` server protocol and talks to IBus over the IBus D-Bus API from `src/ime.c`. DEsk is its own IBus client. It does not use `input-method-unstable-v2`.
- The image manifest includes the 130 batch 1 packages and the six U4 packages. The matrix reflects the built image after batch 2a.
- Matrix counts: 444 contract rows, 382 non-GNOME runtime rows, 241 present, 141 gaps, 1 P1, 122 P2, and 18 P3. The snapshot is 1191 names.
- Meja bundles Podman and containerd. The matrix does not list `containerd` because it is not a Utah contract package. It is part of Meja's runtime bundle.

## Work queue

| Unit | Scope | Risk | Depends on |
| --- | --- | --- | --- |
| U1 | DEsk text-input and IBus spike (documentation only) | none | none |
| U2 | Batch 1: safe P1 package surface, 130 packages | medium | U1 for the IBus note only |
| U3 | Matrix refresh after U2 | low | U2 |
| U4 | Batch 2a: Flatpak and container tooling, 6 packages | medium | U2 |
| U5 | Batch 3a: security and smartcard packages, 21 packages | medium | U3 |
| U6 | `sudo-rs` swap pilot | high | U5 |
| U7 | Batch 2b: IBus packages, 15 packages | medium | U1, U4 |
| U8 | Greetd and gtkgreet login stack (D26) | high | U6 |
| U9 | Flatpak VMM pilot | medium | U4 |
| U10 | Deferred: PipeWire, Fcitx, full VM stack, GNOME removal | decision | U9 |

### Recent units after the original queue

- U8c greetd switch: `3a5c1d7`, fixes `f95e1b9`. greetd is the only display manager and cage 0.2.0 runs gtkgreet on the desk session; gdm was removed with the GNOME stack in U12. `docs/buildlog.md` section 32 fixes two later defects: greetd enablement did not survive the first-boot preset pass (D28), and `cage gtkgreet --command desk-session` stopped at getopt because cage 0.2.0 needs `--` first. greetd now starts at boot and gtkgreet renders a real login screen under TCG. A login by a human and first-user setup are still owed. The older U8c notes in this file describe the pre-switch state.
- U10 sudo-rs alongside sudo: `b428b5c`. Adds `sudo-rs` from utah-packages next to GNU sudo to match Utah's package set. `[swap]` stays empty and `/usr/bin/sudo` is unchanged. At the time, contract 227 and matrix 237/145/5. The oo7 trial raised the contract to 231, and the GNOME removal raised it to 250; the matrix stayed at 241/141/1. Functional sudo-rs tests are owed.
- U5b oo7 replace spike (historical): complete (`docs/spikes/oo7-replace-test.md`, also at `build/logs/oo7-replace-report.md`). The install is a clean add. The D-Bus name race is first-owner-wins, PAM delivery and unlock work, and the portal and activation gaps are proven. The later replace merged and is tested on a TCG spare-disk boot; see the oo7 replace bullet below. The earlier Solar Mini result was lost, but this Deepseek run is complete.
- A second Deepseek run re-tested the same questions. Its detailed findings agree, and its summary is wrong on two points the first run's logs settle: the `/etc/xdg/xdg-desktop-portal/desk-portals.conf` drop-in does win, and `auto_start` is supported. Use the first run's evidence for those two.
- U11 Flathub: `2f78f96`, verified. Flathub is the only and default system remote, enabled with GPG verification, and it resolves with network. No app is installed and the manifest is unchanged.
- oo7 replace: merged to `main`, image `21ade72b6093`, 250 contract packages (the U12 GNOME-removal image). The image adds the 4 oo7 packages and drops gnome-keyring/gnome-keyring-pam, wires the activation seam, the `/etc/xdg` portal drop-in, and the login/greetd/passwd PAM lines, and passes the 92-check headless suite (8/8 host, 34/34 image facts, 6/6 scenarios, 1 recorded skip). The matrix closes the 4 oo7 gaps: 241 present, 141 gaps, 1 P1 (`power-profiles-daemon`). `docs/buildlog.md` section 31 proved console login, wrong-password rejection, the Secret Service, the portal name, and gnome-keyring migration, and found that automatic unlock failed in the plain login sequence. Section 32 closes that: the pinned `pam_oo7` started the login helper inside login's session and a SIGHUP killed it, so Meja now rebuilds the module with the upstream `e55a1b1` detach fix (D29), and the `oo7-daemon` user unit starts at session start. The same section fixes the missing `/etc/pam.d/passwd` line, so a password change now re-encrypts the login keyring, and proves it across a reboot. A graphical login by a human, first-user setup, a portal app-id secret read, bootc deployment, and rollback test are still owed.
- U12 GNOME removal: `21ade72b6093`, 250 contract packages. gdm leaves `[services]` and the 20 non-GNOME packages it was pulling enter `[desk]`, so the image is composed without gdm instead of removing it after the fact. The GNOME desktop goes with it: `gnome-shell`, `mutter`, `gnome-session`, `gnome-settings-daemon`, `gnome-control-center`, `gnome-color-manager`, `gnome-remote-desktop`, `gnome-tour`, `libadwaita`, and `xdg-desktop-portal-gnome` are all absent. Three GNOME rows stay as library dependencies of non-GNOME packages: `gtk4`, `gsettings-desktop-schemas`, and `localsearch`. The non-GNOME parity numbers do not move (241 present, 141 gaps, 1 P1). The Containerfile now fails the build if gdm or the six GNOME packages come back, and no longer runs `systemctl disable gdm.service`, which would fail without gdm installed. The 92-check headless suite passes (8/8 host, 34/34 image facts, 6/6 scenarios, 1 recorded skip; `build/logs/headless-suite-run.log`). A two-boot QEMU TCG spare-disk run proves greetd enabled and active, the greeter render, the console login, wrong-password rejection, the oo7 automatic unlock, gnome-keyring migration, and password-change re-encryption across a reboot. Recorded as D31 and `docs/buildlog.md` section 33; the expanded headless suite is section 34.
- Current open items are: a display and keyboard for the graphical login and first-user setup; a portal app-id and Screenshot/ScreenCast test; a bootc-deployed disk, bootloader/bootc update, and live rollback; a walkthrough re-capture and re-pin on a host that can produce the large frames; a Meja-built sudo-rs for a real swap (separate gate); the KVM host for the VMM pilot; an IBus functional test and the first language list; hardware QA; the X11-to-Wayland clipboard bridge; and the `power-profiles-daemon` versus tuned-ppd decision. Password-change re-encryption for a second keyring that holds a different secret is still unproven. None of these is blocked on design.

### U1: DEsk text-input and IBus spike

- [x] DONE: committed as `5e089d5`. Verifier verdict: PASS.
- [ ] Write `docs/spikes/desk-text-input.md`. Record the protocols DEsk provides, how DEsk reaches IBus, what a focused GTK, Qt, and terminal app must do, and the limits of the headless test.
- [ ] Record whether IBus needs a compositor protocol that DEsk does not provide. The expected answer is no, because DEsk is its own IBus client, but the document must show the evidence.
- [ ] State the one-language test plan for U7 and the checks that need a real keyboard on a GL/DRM host.
- [ ] Do not change the manifest, the image, or any package.

Acceptance: the spike document exists, cites the files and protocol names, and answers the U7 go/no-go question. Commit message: `docs: record DEsk text-input and IBus spike`.

### U2: Batch 1, safe P1 package surface

- [x] DONE: committed as `f162d17`. Verifier verdict: PASS, including an independent re-run of the headless suite and a second image build.

- [ ] Do not add `power-profiles-daemon`. The image already has `tuned-ppd`, which provides `ppd-service`, and the two conflict. Record that in the manifest comment and in `docs/matrices/UTAH-PARITY.md` under Power, sensors, and monitoring.
- [ ] Do not add `flatpak`, `flatpak-spawn`, the container packages, IBus, the security packages, or `sudo-rs`. They are U4, U5, U6, and U7.
- [x] Build the packages OCI if needed, then build the image: `podman build -t meja:test .` in a tmux session with the log in `build/logs/image-build-batch1.log`.
- [x] Run `./scripts/test-headless.sh` in a tmux session with the log in `build/logs/headless-batch1.log`.
- [x] Update every contract count from 55 to 185: `AGENTS.md`, `docs/glossary.md`, `docs/headless-testing.md`, `docs/decisions.md` D24, and the grep strings in `scripts/test-headless.sh`. Leave historical build log entries as they are.
- [x] Add a `docs/buildlog.md` section for this batch with the build result and the test result.
- [x] Regenerate the TSV in the same commit: `python3 scripts/utah-parity.py --out docs/matrices/utah-parity.tsv`. The TSV records manifest membership, so a manifest change makes `utah-parity.py --check` drift. The only expected TSV diff is `in_meja_manifest` flipping from `no` to `yes` for the added packages.
- [x] Do not refresh `docs/matrices/meja-rpms.txt` and do not change the matrix counts. That is U3.

Acceptance: `podman build -t meja:test .` ends with `verified 185 contract packages`, `python3 scripts/verify-rpm-contract.py --check packages/base.toml packages/meja.toml` and `python3 scripts/install-packages.py --check packages/base.toml packages/meja.toml` both report 185 and 0 unavailable, `./scripts/test-headless.sh` passes every check, and `./scripts/test-utah-parity.sh` passes with the old counts because the image snapshot is unchanged. Commit message: `packages: add the safe P1 parity surface`.

### U3: Matrix refresh after U2

- [x] Export the new image package list to `docs/matrices/meja-rpms.txt`: `podman run --rm localhost/meja:test rpm -qa --qf '%{NAME}\n' | sort -u`.
- [x] Regenerate the TSV after the snapshot refresh: `python3 scripts/utah-parity.py --out docs/matrices/utah-parity.tsv`.
- [x] Update the counts in `docs/matrices/UTAH-PARITY.md`, the expected counts in `scripts/test-utah-parity.sh`, and the status line in this file. Use the real TSV numbers, not guesses. Keep 444 contract rows and 381 runtime rows unless the snapshot changes the set.
- [x] Update `docs/decisions.md` D25 status: which batch is implemented and which is next.
- [x] Do not change package lists in this unit.

Acceptance: `./scripts/test-utah-parity.sh` passes with the new counts, `python3 scripts/utah-parity.py --check` passes, and the doc counts match the TSV.

DONE: committed as `99042bb`. Verifier verdict: PASS, including a determinism diff and a re-export of the image snapshot. Real counts: 444 contract rows, 381 runtime rows, 198 present, 183 gaps, 42 P1, 123 P2, 18 P3. The image snapshot has 1078 names.

### U4: Batch 2a, Flatpak and containers

All six names are available from the enabled repositories and are installed in the new image: flatpak 1.19.0 and flatpak-spawn 1.0.6 from utah-packages, buildah 1.46.1, toolbox 0.3, and distrobox 1.8.2.6 from utah-packages, and systemd-container 261.2 from Hummingbird.

- [x] Add `flatpak` and `flatpak-spawn` to `[services]`. Add `buildah`, `distrobox`, `toolbox`, and `systemd-container` to `[desk]`.
- [x] Build `meja:test` and run the headless suite.
- [x] Test the container tools in the image: `buildah --version`, `toolbox --version`, `distrobox --version`, `podman info`, and one rootless container with a mounted directory. Rootless nesting is blocked in the test container by its UID/GID mapping; see `docs/buildlog.md` section 19.
- [x] Test Flatpak without changing policy: `flatpak --version` and `flatpak-spawn --help` pass. No app install or remote policy was attempted, per the task boundary.
- [x] Refresh the matrix in the same commit: export the snapshot and run `python3 scripts/utah-parity.py --out docs/matrices/utah-parity.tsv`.
- [x] Update the contract counts, the docs, and `docs/buildlog.md`.
- [x] Do not add the VM host stack.

Acceptance: build and headless suite pass, the container commands run, the Flatpak result is recorded with its limits, the contract count is 191, and the matrix check passes. Commit message: `packages: add Flatpak and container tooling`.

DONE: committed as `c9f670ee12c549af8947759b65823911e96aec77`, doc fix as `6e7bcf1639a4f758aee853007dbb24d57c2d8c9a`. Verifier verdict: PASS on the unit, then PASS on the doc fix after a full recompute. Real counts: 444 contract rows, 381 runtime rows, 205 present, 176 gaps, 36 P1, 122 P2, 18 P3. The image snapshot has 1106 names. The build added six manifest packages and capstone as a buildah dependency. Known limits: toolbox is not runnable in the test container because its ELF interpreter points to `/run/host/usr/lib64/ld-linux-x86-64.so.2`; rootless podman nesting is blocked by the test container's single UID/GID mapping and empty `/etc/subuid` and `/etc/subgid`, which the image inherits from Hummingbird's `setup` package and which `useradd` populates; the rootless mount test is not verified; no Flatpak app or remote was installed.

### U5a: the 15 non-oo7 security tools

All 15 resolve on the current image: cracklib-dicts, crypto-policies-scripts, fido2-tools, fprintd, fprintd-pam, gnupg2-utils, gnutls-utils, keyutils, opensc, openssh-askpass, pam-u2f, pamu2fcfg, pcsc-lite, pcsc-lite-ccid, and tpm2-tools. `pkcs11-helper` and `xmlsec1` stay out because they are already installed.

- [ ] Add the 15 names to `[desk]` with a one-line comment per tool group: fingerprint, TPM, smartcard and CCID, FIDO2 and U2F, GnuPG and crypto, and PAM askpass.
- [ ] Do not add the four oo7 packages. They are U5b.
- [ ] Do not swap `sudo` for `sudo-rs` in this unit.
- [ ] Build `meja:test` and run the headless suite.
- [ ] Check that PAM is unchanged: compare `/etc/pam.d` before and after the build, and confirm no PAM config is written.
- [ ] Check the tools run: `fprintd --version`, `tpm2-tools --version` or the version of `tpm2_getrandom`, `pcsc_scan --version`, `gnutls-cli --version`, `gpg --version`, `pamu2fcfg --help`, `fido2-token --help`.
- [ ] Refresh the matrix in the same commit and update the counts in the doc, the test script, and `docs/buildlog.md`. The contract becomes 206.

Acceptance: build and headless suite pass, PAM files are byte-identical before and after, the tool commands run, and the matrix check passes. Commit message: `packages: add the security tools`.

DONE: committed as `ae304057747dad696892ac04cf9b38fd9d0387f3`, with the follow-up fixes as `34ac067`. Verifier verdict: PASS. The contract is 206 packages. The image snapshot has 1125 names. The matrix shows 234 present contract rows, 205 gaps, 21 P1, 122 P2, and 18 P3. The PAM proof is a byte-identical `/etc/pam.d` set of 12 files owned by 11 packages plus one unowned file. The dry run installed 19 packages: the 15 plus `libfprint`, `openpace`, `opensc-libs`, and `tpm2-tss-fapi`, and it upgraded `tpm2-tss` 4.2.2 to 4.2.3. It removed nothing. Known limits: `fprintd` runs as `/usr/libexec/fprintd`, not on `PATH`; `pcsc_scan` is in the separate `pcsc-tools` package and was not added; no fingerprint reader, smartcard, or FIDO device exists in the container, so no hardware test was possible. `fido2-token` rejects the long `--help` form.

### U5b: oo7 Secret Service redesign (high risk)

This is a redesign, not a package batch. `gnome-keyring` is already installed and provides the Secret Service. `oo7` is a replacement. Do not install the four oo7 packages on the main image without a plan for which provider owns the interface.

- [ ] Write a short design note in `docs/spikes/oo7-secret-service.md`. State who owns the Secret Service interface, how `pam_oo7` is wired into PAM, how the portal preference changes, and how to roll back.
- [ ] Build a spare image, not `meja:test`. Keep console access and a rollback plan.
- [ ] Test boot, first-user setup, `sudo -i`, secret storage, the portal, and one Flatpak or GTK app that reads a secret.
- [ ] Record the result and the rollback command in `docs/decisions.md` and `docs/buildlog.md`.

Acceptance: a tested rollback path and a written decision on gnome-keyring. Do not merge this into the main image without the design note and the test result.

APPLIED and verified: commit `a17d41be557fad3797365521192de1875d588df1` adds `docs/spikes/oo7-secret-service.md` and a buildlog section, and `4bea955` fixes one buildlog wording error. Verifier verdict: PASS, after that one wording fix. The recommendation is to defer the swap. The only acceptable path is a replace: remove gnome-keyring and its autostart and units, install oo7-daemon and pam_oo7, rebuild or reconfigure oo7-portal for a non-GNOME session, add a real authselect feature or package-maintained PAM drop-in, run the VM test matrix, and prove the rollback. There is no RPM file conflict. The conflict is the D-Bus name: gnome-keyring owns the classic `org.freedesktop.secrets.service` file and oo7-daemon registers the same bus name from a systemd user unit, so the first owner wins and the other daemon exits. `pam_oo7` ships no PAM configuration, and its README example would also run for `sudo` because it has no service guard. The real PAM socket is `/run/user/$UID/oo7-pam.sock`. The design note is honest that it did not test boot, first-user login, sudo, the portal selection, a real keyring unlock, or rollback, because the container has no systemd user manager and no display. The later container test (`docs/spikes/oo7-replace-test.md`) proved the clean two-package transaction order (`pam_oo7` first, then remove gnome-keyring removes 2 packages and 4 MiB), the D-Bus winner per order, the portal split brain with the desk config's `Secret=gnome-keyring;kwallet`, the `/bin/false` portal trampoline needing a systemd user manager, and PAM delivery plus a successful daemon unlock. It still cannot prove a real login, wrong-password rejection, migration, or the activation path, so the swap stays deferred. A second Deepseek run re-tested the same questions; its detailed findings agree, and its summary is wrong on two points the first run's logs settle: the `/etc/xdg/xdg-desktop-portal/desk-portals.conf` drop-in wins over the `/usr/share` file, and `auto_start` is supported because the module spawns `oo7-daemon-login`. Wire PAM into `login` and `greetd` after the system-auth substack, and into `postlogin`, not into `system-auth`, because sudo includes it.

### U6: `sudo-rs` swap pilot

Done as a spike, not a swap. The stock utah `sudo-rs-0.2.15-1` provides only `/usr/bin/sudo-rs`, `/usr/bin/visudo-rs`, and `/usr/bin/su-rs`. It `Requires: sudo` and ships no `/usr/bin/sudo`, so a transaction that removes GNU sudo cannot install it. The base also protects `sudo` in `/etc/dnf/protected.d/sudo.conf`. The installer's `[swap]` removes the old name but never adds the replacement, and `--check` rejects a swap whose replacement is not also listed. A real swap needs a Meja-built sudo-rs package that provides `/usr/bin/sudo` without requiring sudo, plus a build-time override of the protection.

The functional tests that did run are useful: the wheel gate works, `sudo -u` and `sudo -i` work, `/etc/sudoers.d` drop-ins are honored, PAM maps `-i` to `sudo-i` and the rest to `sudo`, and a broken `/etc/sudoers` fails open for line-level syntax errors in both implementations. That last point means a `visudo -c` check belongs in the build or firstboot whichever way the swap goes.

- [x] Spike the swap on a spare image and record the RPM metadata, the installer behaviour, and the protection.
- [x] Test the parts a container can prove: the wheel gate, `sudo -u`, `sudo -i`, drop-ins, and the PAM service mapping.
- [ ] A real swap is not done and is not recommended yet. It needs a Meja-built sudo-rs package and a GL/DRM host test of boot, first-user setup, and console recovery. Keep this open until U8 sets the login stack.

DONE: committed as `7b39bd78f11e8d105e9b60351558fda04d2f57ed`. Verifier verdict: PASS. The recommendation is to stay on GNU sudo and revisit after U8 and after a replacement package exists. The spike is at `docs/spikes/sudo-rs-swap.md` and the buildlog section records the failed stock swap build, the coexistence test, and the cannot-prove list.

### U7: Batch 2b, IBus packages

Suggested run order: U5a, U5b, U7, U6, U8, U9. U5a, U5b, U6 as a spike, U7, U8a, U8b, and U8c are done. U8c is applied and booted under TCG. U9 is next. The remaining U8c work is a human login and first-user setup at a real display.

### U7: Batch 2b, IBus packages

- [x] Start only if U1 says go. The spike says go.
- [x] Add 16 packages to `[desk]`: the 15 matrix P1 input packages plus `ibus-mozc`. The sixteenth is the IBus engine bridge. `mozc` alone ships only `mozc_server` and `mozc_tool`, so without `ibus-mozc` the Japanese engine never registers.
- [x] Do not install both IBus and Fcitx. Fcitx stays out.
- [x] Correct the matrix classification: `ibus-mozc` was in the script's GNOME set. It is an IBus engine bridge, so it moved to the Input component and stayed in P1. This is the only classification change in the unit.
- [x] Build `meja:test` and run the headless suite.
- [ ] The functional IBus test is still owed: one language, one framework, and a real keyboard on a GL/DRM host, with a candidate window, commit, and one GTK, one Qt, and one terminal app. The container has no `/dev/dri`, no session, no keyboard, and no display, and `/dev/dri` is not passed through. Record this as an owed test, not a pass.

Acceptance for the package work: build and headless suite pass, the contract is 222, the matrix check passes, and the document claims no functional input. The functional acceptance still needs a GL/DRM host. Commit message: `packages: add the IBus and input set`.

DONE: committed as `fa08196cdc03e8edb33929e2e2d484fd970a9ff7`. Verifier verdict: PASS on all checks, with one documentation clarity note that the prose said the U7 wave closed 16 P1 packages. The correct statement is 16 packages added and 15 P1 gaps closed, because `ibus-mozc` was an unprioritized GNOME row and is present, so it closed no P1 gap. The prose now says 16 added and 15 closed. Final counts: 444 contract rows, 382 runtime rows, 236 present, 146 gaps, 6 P1, 122 P2, 18 P3, 46 GNOME rows. The image snapshot has 1184 names. Known limits: no functional IBus test was possible, and `ibus-gtk4` is the beta 1.5.35~beta2.

### U8: Greetd and gtkgreet login stack (D26)

U8a built the three RPMs and proved they install and run. U8b puts them in the image and ships the PAM service the packages do not include. The `desk.desktop` session entry already existed in the image, owned by root, pointing at `desk-session`, so U8b did not need to add it. U8c is applied. greetd starts at boot on the spare-disk test, and gtkgreet renders under TCG. A human login and first-user setup are still owed. See section 32 of `docs/buildlog.md`.

U8a: committed as `b263aa2d0ae7a4f3d46a706df53e3cdd53b8a8d9`. Verifier verdict: PASS. `greetd-0.10.3-100.hum1`, `agreety-0.10.3-100.hum1`, and `gtkgreet-0.8-100.hum1` build from upstream and install cleanly with `--network=none`. `greetd --help` and `agreety --help` and `gtkgreet --help` exit 0; `gtkgreet` with no arguments fails on `Cannot open display`, which is expected without a seat. A greetd config check exits 0 but reports `PAM 'greetd' service missing`, which is the gap U8b fills. The image is unchanged at 222 contract packages, the same image ID, and the headless suite still passes. The Meja packages OCI was not rebuilt and the Containerfile label still lists the old set. The RPMs are ignored build output, not committed.

U8b: committed as `616059d7df8ee35790fe9ee24e3329cbb33881c3`. Verifier verdict: PASS. The contract is 225. The greetd spec now writes `/etc/pam.d/greetd` as `%config(noreplace)` with the standard stack, and the rebuilt RPM ships it. The Meja packages OCI is at ID `88243b55fc931574e8e495a9300c135877bb2ffaa6930a32d3679ca52ab1fc30` with 18 RPMs, byte-identical to `repo/`, including the 15 pre-existing Meja-built packages at the versions the image needs. The image is ID `f84ed7707bbd4ead70ff1b7960c0e98d274ce0992de16dcf569518f8c0db3b97` and reports 225. The headless suite passes with 5 host checks and 4 scenarios. In the image, gdm 51.0 is still installed and enabled, greetd is installed and disabled, and no session was started. The config check no longer reports the missing PAM service; greetd still fails on the missing terminal in a container, which is expected.

Matrix refresh: commit `d64a9a2`. The three greetd packages are not Utah contract rows, so the TSV is unchanged and `utah-parity.py --check` still passes. The image snapshot goes from 1184 to 1187 names and the doc cites image ID `f84ed7707bbd`.

- [x] Build `greetd`, `agreety`, and `gtkgreet` as Meja RPMs and prove they install and run.
- [x] Add the three to the manifest at 225, ship `/etc/pam.d/greetd`, update the OCI and the Containerfile label, and keep GDM enabled.
- [x] U8c greetd switch: applied and booted under TCG. greetd is enabled and active, GDM is disabled but installed, cage 0.2.0 runs `gtkgreet --command desk-session`, and the greeter account exists. The original blockers were the greeter account, the uninstalled sway default command, and the `display-manager.service` alias. Section 32 of `docs/buildlog.md` records the two later defects: the first-boot preset pass removed the alias, and cage needed `--` before the greeter options. Both are fixed. The runbook is `docs/runbooks/greetd-switch.md`. A human login through the greeter and first-user setup are still owed.

### U9: Flatpak VMM pilot

- [ ] Choose one Flatpak VMM app and one tiny guest. Record the host commands the app needs.
- [ ] Add the minimum P2 host stack: QEMU/KVM, libvirt, the default network, Virtiofsd, and the guest agent.
- [ ] Test `/dev/kvm`, the libvirt socket or D-Bus name, disk image paths, a shared directory, and clipboard or file transfer.
- [ ] Do not add the full VM and guest-agent stack.

### U10: Deferred

- [ ] PipeWire migration. Keep PulseAudio. Revisit with a test that shows a real audio, Bluetooth, or latency need.
- [ ] Fcitx. Do not install it beside IBus.
- [ ] Full VM and guest-agent stack: `waypipe`, `spice-vdagent`, `open-vm-tools`, `hyperv-daemons`.
- [ ] GNOME and GDM dependency removal. Needs a scope decision.

## Rules for every unit

- One unit is one commit. Keep matrix refresh separate from package changes.
- Use tmux for builds and tests. Keep logs under `build/logs/`.
- Do not add all P1 packages in one change.
- Do not mix PAM or login changes with a large desktop package batch.
- Do not enable a Fedora runtime repository.
- Do not claim screen sharing works on pixman or headless. wlroots 0.18 needs linux-dmabuf for ScreenCast.
- Do not treat package presence as functional parity.
- Do not commit RPM files or `repo/repodata`.
- Update the contract count everywhere it appears when the manifest changes. Historical build log entries keep their original number.

## Scope decisions

- Flatpak is P1: `flatpak` and `flatpak-spawn`. The app set, remote, runtime policy, and preinstall hooks are a separate workstream.
- PulseAudio stays the default. PipeWire is P3. The P1 PipeWire diagnostics stay P1 because they are diagnostics.
- Containers are P1: `buildah`, `distrobox`, `toolbox`, and `systemd-container`.
- The minimum VM host stack for a Flatpak VMM pilot is P2: `qemu-kvm`, `libvirt-daemon-kvm`, `libvirt-client`, `libvirt-daemon-config-network`, `virtiofsd`, and `qemu-guest-agent`. The full VM and guest-agent stack is P3: `waypipe`, `spice-vdagent`, `open-vm-tools`, and `hyperv-daemons`.
- IBus is P1. The stack includes `ibus-gtk4`, `ibus-typing-booster`, `emoji-picker`, and the Korean, Japanese, and Chinese engines. The first language list is still open. Fcitx is P3.
- `kanata`, `ydotool`, and `brltty` are P1.
- The auth packages are P1: fingerprint, TPM, smartcard, PAM, FIDO2, U2F, and GnuPG utilities.
- `sudo-rs` is P1 as a swap for GNU `sudo`. `oo7` is P1 as a Secret Service redesign. Both need configuration and testing, not just packages.
- `power-profiles-daemon` is not a package add. The image ships `tuned-ppd`, which provides `ppd-service`, and the two conflict. Keep `tuned-ppd`.

## P1 batch sizes

The 174 P1 packages split into batches by risk.

| Batch | Scope | Count | Why it is separate |
| --- | --- | ---: | --- |
| 1: Safe package surface | Firmware, networking, fonts, CLI, audio diagnostics, base core, file systems, power, printing, Mesa GLU | 131 | No login, secrets, Flatpak, container, or input stack changes |
| 2a: Platform and apps | Flatpak, containers | 6 | App policy and rootless containers are their own work |
| 2b: Input | IBus stack | 15 | Depends on DEsk's Wayland text-input path |
| 3: Security, secrets, sudo | Security P1 plus `sudo-rs` | 22 | PAM, login, and secret changes can lock you out |

Batch 1 is 131 names in the matrix. 130 are manifest adds because `power-profiles-daemon` conflicts with `tuned-ppd`. The split is 130 + 1 + 6 + 15 + 22 = 174, where the 1 is `power-profiles-daemon` provided by `tuned-ppd`, and the 22 are the 21 security packages plus `sudo-rs`. After batch 2a, 138 of the 174 P1 packages are present and 36 P1 gaps remain. The table still describes the original split by risk.

## Open questions

- Which languages and engines are in the first IBus wave? The matrix assumes Korean, Japanese, and Chinese.
- Which Flatpak VMM app and permission set should the pilot use?
- What is the Flatpak app set and remote policy?
- What triggers the PipeWire migration?

## Commands

Check the matrix without changing files:

```sh
./scripts/test-utah-parity.sh
python3 scripts/utah-parity.py --check
```

Regenerate the matrix:

```sh
python3 scripts/utah-parity.py --out docs/matrices/utah-parity.tsv
```

Refresh the Meja snapshot from a built image:

```sh
podman run --rm localhost/meja:test \
  rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/meja-rpms.txt
```

Check one package against the real repositories, with the factory and local repos enabled:

```sh
podman run --rm --network=slirp4netns meja:test \
  dnf5 repoquery --available --enablerepo=utah-packages --enablerepo=meja-local PACKAGE
```

## Hardware-blocked work

The package and documentation work is merged and verified. These items need hardware this environment does not have. Each has a runbook or a spike, so the remaining work is execution, not design.

- U8c greetd switch: applied and booted under TCG. The runbook is `docs/runbooks/greetd-switch.md`. What remains is a human login through the greeter and first-user setup at a real display. The preset fix and the cage argument fix are in section 32 of `docs/buildlog.md`.
- oo7 replace: merged and tested. The console TCG spare-disk boots prove the boot, greetd, greeter render, console login, oo7 automatic unlock, migration, and password-change re-encryption. Still owed: a graphical login through the greeter and first-user setup, a portal app-id Secret read, a bootc-deployed disk, and a live rollback. The design and container test are in `docs/spikes/oo7-secret-service.md` and `docs/spikes/oo7-replace-test.md`; the TCG evidence is in `docs/buildlog.md` sections 31-33.
- sudo-rs swap: needs a Meja-built sudo-rs package that provides /usr/bin/sudo without requiring sudo, plus a boot test. The stock RPM cannot do it.
- VMM Flatpak pilot: needs a host with /dev/kvm. The spike is `docs/spikes/vmm-flatpak-pilot.md` and it recommends virt-manager with a narrow permission set.
- IBus functional test: needs a GL/DRM host, a session, and a real keyboard. The packages are in the image; no engine load or key path is proven.
- Hardware QA for fingerprint, TPM, smartcard, printing, scanning, and audio: needs the devices. The packages are installed and the CLIs run.

## Definition of done for the parity push

- U1 to U12 are implemented, verified, and merged, except the current open items listed above.
- The matrix counts are regenerated and the doc matches the image.
- The 92-check headless suite passes (8/8 host, 34/34 image facts, 6/6 scenarios, 1 recorded skip).
- The hardware tests pass for fingerprint, TPM, smartcard, printing, scanning, audio, and the VMM pilot. These are blocked on devices and are not claimed as passed.
- The oo7 replace is merged and tested on a TCG spare-disk boot; the remaining oo7 items are graphical login, portal app-id, bootc deployment, and live rollback. The sudo-rs swap still needs a Meja-built package and a boot test.
- The IBus pilot is blocked on a GL/DRM host and a real keyboard.
- This handoff is refreshed from the current open-items list.

## See also

- `docs/decisions.md` - hard-to-reverse choices and why.
- `docs/matrices/UTAH-PARITY.md` - Utah non-GNOME parity matrix and gap plan.
- `docs/matrices/utah-parity.tsv` - machine-readable matrix rows.
- `docs/rpm-signing.md` - release signing runbook.
- `docs/glossary.md` - project terms.
- `docs/buildlog.md` - build history, failures, and fixes.
- `docs/headless-testing.md` - headless test harness, checks, and limits.
- `docs/matrices/DEsk-WLROOTS-0.20.md` - wlroots 0.20 audit.
