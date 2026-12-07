# Meja build log

Living record of the package work: what was attempted, what failed, what was changed, and what passed. Raw command output is in `build/logs/`; this file is the curated, human-readable view. Add an entry whenever a build, resolve, or image step starts or changes failure status.

Date: 2026-12-05 (UTC). Host: Ubuntu 24.04 work machine, 2 CPUs, 93 GB free. Build root: `meja-build`, based on the pinned Hummingbird `os-minimal@sha256:7ab39d8c...` with Hummingbird and Fedora 44 repositories for build-time devel packages.

## Status summary

| Step | Result | Note |
|---|---|---|
| Install tmux/podman | success | apt, podman 4.9.3 |
| Pull pinned Hummingbird base | success | `os-minimal@sha256:7ab39d8c...` |
| Pull pinned utah-packages image | success | digest `0bdb5f0f...` |
| Source lookup: utah-packages / tunaos-packages | success | no wlroots/desk/libseat-for-Hummingbird in Utah; TunaOS has a libseat recipe but not for Hummingbird |
| Build libseat 0.9.3 | success after fix | `%setup` directory name was `seatd-0.9.3`, not `libseat-0.9.3` |
| Build wlroots 0.18.3 | success after fix | first tarball had the wrong SHA-256; used the official GitLab release tarball |
| Build desk 0.2.2 | success after fix | `%meson` already passes `--buildtype=plain`; adding `-Dbuildtype=release` conflicted |
| Build local RPM repo | success | 13 RPMs + repodata (9 non-font Meja RPMs + 4 generated font RPMs) + devel/debug artifacts in build/rpmbuild/RPMS |
| Manifest `--check` | success | 54 packages, 1 documented unavailable |
| Full install resolve / image build | success with Meja-only runtime | 54 packages; installed from Hummingbird + utah-packages + meja-local; Fedora 44 supplemental repo removed; libdisplay-info03 and webrtc-audio-processing1 built for the soname gaps; fonts-klee and fonts-dejavu-core built from upstream TTFs; Meja packages OCI consumed by the image; verifier reports 54/1 |

Current state after sections 13-14: 14 RPMs in `repo/`; 55 contract packages and 0 documented unavailable; `meja:test` builds and verifies. The rows above record each step at the time it ran.

## 36. sudo-rs coexistence decision and tests

Date: 2026-12-07 UTC. Scope: verify the `sudo-rs` coexistence package, test it in the current image and on a spare disk, and close the handoff's `sudo-rs` swap item as a coexistence decision. This unit changes no package, no manifest, and no image. It adds no RPM and no `[swap]` entry. The image under test is `localhost/meja:test` (`21ade72b6093`). The rollback tags `localhost/meja:pre-gnome` (`505185388c8a`) and `localhost/meja:pre-oo7` (`3d721ee08215`) are untouched.

### Decision

Meja follows Utah. Utah ships both `sudo` and `sudo-rs`. The utah-packages `sudo-rs-0.2.15-1.hum1.bfin` package is a coexistence package. It requires `sudo`. It ships `/usr/bin/sudo-rs`, `/usr/bin/visudo-rs`, and `/usr/bin/su-rs` only. It ships no `/usr/bin/sudo`, no `/usr/bin/sudoedit`, no `/usr/bin/visudo`, and no PAM file. It provides no command named `sudo`. Meja keeps GNU `sudo` at `/usr/bin/sudo` and keeps the base image sudoers and PAM files. The image adds only the three `*-rs` binaries. The swap is not pursued.

A Meja-built package is not needed. The Utah package already follows Utah's layout, and a local rebuild would add no file and no fix. The only package that could change the result is one that provides `/usr/bin/sudo`. That is a swap, and it would conflict with the protected `sudo` package and with GNU `sudo`. No such package is built. No `[swap]` entry exists, and no protected package is removed or overridden.

Package facts from the current image:

| Fact | Value |
| --- | --- |
| NEVRA | `sudo-rs-0.2.15-1.hum1.bfin.x86_64` |
| RPM size | 2998346 bytes |
| Requires | `sudo`, `libpam`, `glibc`, `libgcc` |
| Provides | `sudo-rs`, `sudo-rs(x86-64)` |
| Payload | `/usr/bin/su-rs`, `/usr/bin/sudo-rs`, `/usr/bin/visudo-rs`, the doc and license files |
| `/usr/bin/sudo` | `sudo-1.9.17-16.p2.3.hum1.x86_64`, mode `---s--x--x` |
| `/usr/bin/sudoedit` | symlink to `sudo` |
| `/usr/bin/sudo-rs` | mode `---s--x--x` |
| `/usr/bin/visudo-rs` | mode `-rwxr-xr-x` |
| `/usr/bin/su-rs` | mode `-rwsr-xr-x` |
| `/usr/bin/su` | `util-linux`, not replaced by `su-rs` |
| `sudo-rs` provides `/usr/bin/sudo` | no |
| `/etc/sudoers`, `/etc/pam.d/sudo`, `/etc/pam.d/sudo-i` | owned by `sudo`, not by `sudo-rs` |

The image `/etc/sudoers` keeps the active `#includedir /etc/sudoers.d` at line 120 and the `%wheel ALL=(ALL) ALL` rule at line 107. The package facts are in `build/logs/coexist-image-facts.log`.

### Container tests

Command: `podman run --rm --network=none -v /tmp/coexist-functional.sh:/coexist-functional.sh:ro,Z localhost/meja:test bash /coexist-functional.sh`. Log: `build/logs/coexist-functional.log`.

Results:

- `rpm -q sudo sudo-rs` returns `sudo-1.9.17-16.p2.3.hum1.x86_64` and `sudo-rs-0.2.15-1.hum1.bfin.x86_64`.
- `sudo --version` returns GNU `Sudo version 1.9.17p2`. `sudo-rs --version` returns `sudo-rs 0.2.15`. `visudo-rs --version` returns `visudo-rs 0.2.15`. `su-rs --version` returns `su-rs 0.2.15`.
- The wheel gate works. Before `usermod -aG wheel testuser`, `sudo-rs -u nobody id` prints `sudo: I'm sorry testuser. I'm afraid I can't do that` and exits 1. After the group add, it returns `uid=65534(nobody)` and exits 0. `sudo-rs -i id` returns `uid=0(root)` and exits 0. `sudo-rs -l` prints `(ALL) ALL` and exits 0. GNU `sudo -u nobody id` still works and exits 0.
- Wrong-password handling works. `sudo-rs` prints two prompts, then `sudo: Authentication failed, try again.` and `sudo: Authentication required but not attempted`, and exits 1. The right password runs the command and exits 0.
- The `#includedir` works. A `/etc/sudoers.d/90-coexist-test` drop-in with `dropinuser ALL=(root) NOPASSWD: /usr/bin/echo MEJA_COEXIST_D_OK` runs the command and exits 0. After the drop-in is removed, the same command is denied and exits 1.
- The PAM service mapping matches GNU `sudo`. A `pam_exec` marker shows `sudo-rs -v` and `sudo-rs -u` use `/etc/pam.d/sudo`, and `sudo-rs -i` uses `/etc/pam.d/sudo-i`. The test restores both PAM files and compares them with the backups.
- The image has no first-user onboarding flow. `systemd-firstboot.service` is a symlink to `/dev/null`, root is locked (`passwd -S root` reports `L`), and no file in `/usr/libexec`, `/usr/local`, `/etc/xdg/autostart`, or `/etc/greetd` invokes `sudo`. The usable flow is `useradd -G wheel`. A `firstuser` created that way ran `sudo-rs -u nobody id` and exited 0.

The container proves the binary behavior, the wheel policy, the sudoers parsing, the PAM service mapping, and wrong-password handling. It does not prove a real login or a real seat.

### TCG spare-disk boot

Method: build a fresh 14 GiB ext4 disk from `podman export` of `21ade72b6093`, add user `meja` to `wheel`, add a serial getty, and boot the image `vmlinuz` with QEMU TCG (`q35`, 2 vCPU, 3 GiB, no network, serial console). Logs: `build/logs/coexist-tcg-disk.log` and `build/logs/coexist-boot-console.log`. The greeter screenshot is `build/logs/coexist-greeter-tcg.png`.

Results:

- The image boots to the console login prompt on kernel `7.3.5-200.fc44.x86_64`. `systemd` reports `degraded`. The only failed unit is `bootloader-update.service`. The spare-disk boot is a rootfs export, not a bootc deployment, so that unit has no deployment to update. The failure is unrelated to `sudo`.
- `systemctl is-enabled greetd` returns `enabled` and `systemctl is-active greetd` returns `active`. Session `c1` is `greeter` on `seat0` and `tty1`. The `cage -- gtkgreet --command desk-session` and `gtkgreet --command desk-session` processes run.
- The greeter renders under TCG. A `grim` capture as the `greeter` user produced a 1280x800 PNG with the `Greeter` title, the `Username:` field, the `desk-session` session, and the `Log in` button. This is a render, not a human login.
- The console login rejects a wrong password with `Login incorrect` and returns the prompt. The right password logs in and starts the shell. The `oo7-daemon-login` helper starts and reports `Secret delivered to daemon`.
- The package facts, the modes, the GNU and `sudo-rs` versions, and the absence of a `sudo-rs` provided `/usr/bin/sudo` match the container results.
- `sudo-rs -u nobody id`, `sudo-rs -i id`, and `sudo-rs -l` all exit 0 with the login password. GNU `sudo -u nobody id` also exits 0. A wrong password exits 1 with the same two `sudo-rs` messages.
- A `firstuser` created with `useradd -G wheel` ran `sudo-rs -u nobody id` and exited 0.
- `/etc/sudoers` is mode 0440, so the booted user cannot read it. The container read it as root and confirmed the wheel rule and the includedir.

The TCG boot proves the boot, greetd enablement and activity, the greeter render, console login, wrong-password rejection, the package facts, the `sudo-rs` commands, and the console-created first user. It does not prove a human graphical login, a real seat, a first-user onboarding flow (the image has none), or a bootc deployment.

### Contract and headless suite

The package set did not change. Both contract checks report 250 packages and 0 unavailable:

```text
python3 scripts/verify-rpm-contract.py --check packages/base.toml packages/meja.toml
validated 250 contract packages
documented as unavailable: 0

python3 scripts/install-packages.py --check packages/base.toml packages/meja.toml
validated 250 contract packages
documented as unavailable: 0
```

`./scripts/test-headless.sh` passes. Log: `build/logs/headless-coexist.log`.

```text
Host checks: 8 passed, 0 failed, 0 skipped
Image facts: 34 passed, 0 failed, 0 skipped
Scenarios:   6 passed, 0 failed, 0 skipped
suite map run: 93 checks matched the map, 1 skipped
SKIP  portal-screencast-interface (recorded)
OVERALL: PASS
```

Because the package set did not change, the 250 and 93-check counts in `AGENTS.md`, `docs/glossary.md`, `docs/headless-testing.md`, `docs/headless-suite-map.md`, and `scripts/test-headless.sh` stay as they are.

### Deviations and notes

- The diff is documentation and handoff only. No package, manifest, image, RPM, or repository metadata changed. No `[swap]` entry was added and the protected `sudo` package was not touched.
- The spare-disk boot reports `bootloader-update.service` failed. This is a known limit of a rootfs export that is not a bootc deployment. It is not a `sudo-rs` result.
- The test passwords are test-only and appear in the logs. The disk, kernel, and logs stay under `build/`, which is ignored, and are not committed.
- A Meja-built coexistence package was considered and rejected. The Utah package already follows Utah's layout. A package that provides `/usr/bin/sudo` would be a swap and would conflict with GNU `sudo` and the protected package.
- The walkthrough and the rollback tags are untouched.

## 35. Walkthrough re-capture on the current image

Date: 2026-12-07 UTC. Scope: re-capture every kept walkthrough frame from `meja:test` (`21ade72b6093`) and the current tree, and split the walkthrough size column into the producer output size and the preview input size. No RPM, repository metadata, or log file is committed. The rollback tags `localhost/meja:pre-gnome` (`505185388c8a`) and `localhost/meja:pre-oo7` (`3d721ee08215`) are untouched.

The checked-in frames were pinned to `505185388c8a`, so they were stale against the current image. The TSV also had one size column. That column held the `-s` value passed to `desk-preview` for a contact sheet, but `check` compared it with the aspect of the checked-in frame. For the calendar, agenda, memo, book, lock, and boot sheets the producer writes a larger sheet than the `-s` input, and the ratio depends on the sheet layout. One column could not describe both.

Fix: `docs/walkthrough.tsv` now has 9 columns: `id`, `section`, `title`, `caption`, `source`, `capture`, `size`, `in_size`, `status`. `size` is the producer output size and sets the aspect that `check` verifies on the 900 px frame. `in_size` is the `-s` argument for `desk-preview` or the live session size, and `capture` passes it to the producer. `scripts/meja-walkthrough` now reads `kept` and `not-captured` from field 9 in `kept_ids`, `page`, `write_capture_manifest`, `write_manifest`, `check`, and `freshness`. `write_capture_manifest` writes `in_size` as the size column of the generated `tests/walkthrough/capture.tsv`. The `build` resize raises PIL's 89 Mpx decompression bomb guard, because the calendar sheet is 110 Mpx and the guard only warns.

New contact-sheet sizes, output and input:

| Frame | `size` (output) | `in_size` (input) | Checked-in size |
|---|---|---|---|
| calendar | 20480x5400 | 5120x1800 | 900x237 |
| agenda | 10240x6400 | 5120x3200 | 900x562 |
| memo | 17280x3200 | 5760x1600 | 900x167 |
| book | 10240x6400 | 5120x3200 | 900x562 |
| lock | 10240x2700 | 5120x1800 | 900x237 |
| boot | 10240x800 | 5120x800 | 900x70 |

Every other kept frame uses `1280x800` for both columns and is 900x562 after the resize. The `not-captured` rows use `not-captured` for both columns, except the clock, which reuses the desk preview size `1280x800` because it is the same preview.

Capture: `./scripts/meja-walkthrough capture` in the tmux session `meja-walkthrough-recapture`, with the log at `build/logs/walkthrough-recapture.log` and the container log at `build/logs/walkthrough-capture.log`. The warm room cache made the run take 71 s. The result is `capture done (fail=0)` and `captured 15 frames`, and the staged frames match the new `size` values exactly. The greeter frame is not captured; `build` copies it from `build/logs/greeter-e2e.png`.

Staging identity from `build/walkthrough/frames/.capture-identity`: image `21ade72b609371a2afead365781e08221f2e61c2f4c4ac444f6b0472a00dc336`, tree (capture input hash) `280af619cd6043c7a34b8062a7b9415c8c8ffabb769ea9042a067f5a8cac87ab`.

Results: `build` resized 15 frames to 900 px, copied the greeter, and wrote 16 frames to `docs/walkthrough/manifest.json`. `check` reports `page, frames, sizes and hashes all match (16 frames)` and `freshness 16/16 current`, exit 0. `file docs/walkthrough/*.png` matches the expected dimensions: desk, agenda, post, shelf, book, console, settings, calculator, notepad, index, greeter, and x11 at 900x562, calendar and lock at 900x237, memo at 900x167, and boot at 900x70. `docs/walkthrough.md` did not change, because the captions and the kept set did not change.

Honest limitation: the full calendar sheet is 81920x21600 and the full memo sheet is 34560x6400. Neither fits the 7.6 GiB host memory. The contact sheets therefore use the workable inputs in the table and record the real outputs. A pixman/headless capture proves the render path and the configuration. It does not prove a graphical login, ScreenCast, an app-id portal read, a bootc deployment, or a live rollback. The greeter frame is a spare-disk QEMU TCG render of gtkgreet, not a login. The drawer, the on-screen keyboard, and ScreenCast remain not captured.

## 1. Environment and tooling

```sh
sudo apt-get update
sudo apt-get install -y tmux podman
```

Result: `tmux 3.4`, `podman 4.9.3`. Started a persistent tmux session `meja-build`. Pulled:

```text
quay.io/hummingbird-community/os-minimal@sha256:7ab39d8c45f8aa748399bcf8d38826b06f00f8efc1e733f1424276a2142bef60
ghcr.io/projectbluefin/utah-packages@sha256:0bdb5f0fab650cb946b9cc26f5ca2138d27f20b9c23f76f1d775516584f9da1e
```

The Hummingbird base is `Hummingbird OS 20251124`, based on Fedora 44-style packages. Its `os-minimal` image does not include wayland, mesa, libdrm, libinput, or the desktop stack; those must come from a factory or be built.

## 2. Package source lookup

Cloned and inspected:

- `projectbluefin/utah-packages` (887 recipe directories, 859 source package names). It builds the GNOME 51/desktop stack. It has `cairo`, `pango`, `gtk3`, `mesa`, `wayland`, `libdrm`, `pixman`, `libinput`, `libdisplay-info`, `hwdata`, `xcb-util-*`, `libglvnd`, `pulseaudio`, and `xorg-x11-server-Xwayland`. It does not have `wlroots`, `desk`, `libseat`, `libxkbcommon`, `libxcb`, `libX11`, `freetype`, `fontconfig`, `systemd`, or `pam`.
- `tuna-os/tunaos-packages` (681 Hummingbird build-order entries). It has a `libseat` recipe, but its Hummingbird build order and factory status do not include it; the recipe targets EL10/other. It has `wayland`, `libdrm`, `pixman`, `libinput`, `libdisplay-info`, `hwdata`, `xcb-util-*`, `libglvnd`, `mesa`, `gtk3`, `pulseaudio`, and `xorg-x11-server-Xwayland`. It does not have `cairo`/`pango` in the Hummingbird build order, and it does not have `wlroots`, `desk`, or `libseat` for Hummingbird.

Conclusion at that time: build `libseat` (if needed), `wlroots0.18`, and `desk` ourselves; source the rest from the factories/Hummingbird.

## 3. Build libseat 0.9.3

Spec: `packaging/libseat.spec`. Source: seatd 0.9.3 tarball.

First attempt failed in `%prep`:

```text
rm -rf libseat-0.9.3
cd libseat-0.9.3
cd: libseat-0.9.3: No such file or directory
```

Cause: the upstream archive extracts to `seatd-0.9.3/`, but `%setup -q` inferred the package name/version. Fix:

```spec
%prep
%setup -q -n seatd-0.9.3
```

Result: `libseat-0.9.3-1.hum1.x86_64.rpm` and `libseat-devel-...rpm` built. The package includes the systemd logind backend and `seatd`, `seatd-launch`, `libseat.so.1`, the devel header/symlink/pkgconfig.

Raw build log: `build/logs/build.log` (the first failed run is followed by the successful run).

## 4. Build wlroots 0.18.3

Spec: `packaging/wlroots0.18.spec`. Source: official `wlroots-0.18.3.tar.gz` from the GitLab release, SHA-256 `164a7c8bf9f8ae2c1fb00e7bddb6f08cad7e81b3eb35577b48483b1ac265a087`.

First attempt failed the source check:

```text
164a7c8b...  wlroots-0.18.3.tar.gz: FAILED
sha256sum: WARNING: 1 computed checksum did NOT match
```

Cause: `/tmp/wlr/wlr-0.18.3.tar.gz` was not the official GitLab release tarball. Fix: downloaded the official release and verified the hash. The spec builds with DEsk's options:

```text
-Dexamples=false -Dwerror=false -Dbackends=drm,libinput,x11
-Drenderers=gles2 -Dallocators=gbm -Dsession=enabled -Dxwayland=enabled
-Dlibliftoff=disabled -Dcolor-management=disabled -Dxcb-errors=disabled
-Dicon_directory=/usr/share/icons
```

Result: `wlroots0.18-0.18.3-1.hum1.x86_64.rpm` and `wlroots0.18-devel-...rpm` built. `pkg-config --modversion wlroots-0.18` returns `0.18.3`; `have_xwayland=true`; `have_libinput_backend=true`. The package does not require libliftoff, lcms2, xcb-errors, or Vulkan.

## 5. Build desk 0.2.2

Spec: `packaging/desk.spec`. Source: `git archive` of the `v0.2.2` tag, SHA-256 `cb13b3e8ea8941666e2c4d0cabd05c9aecdb998b9fef10e56d56f696e3c2e0ee`.

First attempt failed in `%build`:

```text
/usr/bin/meson setup ... --buildtype=plain ... -Dbuildtype=release
Got argument buildtype as both -Dbuildtype and --buildtype. Pick one.
```

Cause: the Fedora `%meson` macro already passes `--buildtype=plain`; adding `-Dbuildtype=release` conflicted. Fix: use `%meson` with no buildtype override. The RPM optflags and hardening flags still apply.

Result: `desk-0.2.2-1.hum1.x86_64.rpm` built. Installed in the build container, `/usr/bin/desk --version` prints `DEsk v0.2.2 (BETA)` and `--help` runs against the local wlroots 0.18. The package includes the compositor, session/helper scripts, Shell Settings, Experience Index, optional GTK3 helpers, themes/icons, portal config, and `/etc/pam.d/desk`.

## 6. Local RPM repository

The build script copies the five main RPMs (not debug/source) to `repo/`, regenerates `repodata/` with `createrepo_c`, and leaves the debug/source RPMs in `build/rpmbuild/RPMS/x86_64/`.

```text
libseat-0.9.3-1.hum1.x86_64.rpm
libseat-devel-0.9.3-1.hum1.x86_64.rpm
wlroots0.18-0.18.3-1.hum1.x86_64.rpm
wlroots0.18-devel-0.18.3-1.hum1.x86_64.rpm
desk-0.2.2-1.hum1.x86_64.rpm
```

The repository is unsigned in this scaffold. Production must sign the RPMs and set `gpgcheck=1`; the current `meja.repo` has `gpgcheck=0` with a warning.

## 7. Manifest, install script, verifier, Containerfile

Created to follow Utah's package-contract shape:

- `packages/base.toml`: desktop-neutral base (`bootc`, `bootupd`, `kernel`, `dracut`, `systemd`, `sudo`, `passwd`, `NetworkManager`).
- `packages/meja.toml`: `[desk]`, `[services]`, `[swap]`, `[unavailable]`.
- `scripts/install-packages.py`: Utah-style `# meja-install: true` repo discovery, `--check`/`--resolve`/`--resolve-one`, contract recording, user marking, excluded removal.
- `scripts/verify-rpm-contract.py`: manifest check and installed-contract check, including the DEsk session/PAM/portal files and `desk --version`.
- `Containerfile`: pinned Hummingbird base, pinned utah-packages image, local Meja repo, install/verify, disable build-only repos, enable GDM.
- `contracts/meja-desktop.toml`: session, PAM, portal, and built-package version pins.

Result: `install-packages.py --check` and `verify-rpm-contract.py --check` both pass with 48 packages and 2 unavailable entries:

```text
validated 48 contract packages
documented as unavailable: 2
install repositories: utah-packages, public-hummingbird-x86_64-rpms, tunaos-hummingbird, meja-local
```

## 8. Full install resolve: failures and current state

The first resolve test used a Fedora 44-only proxy for the Utah factory. It failed to find `wayland`, `wayland-protocols`, and `mesa`; that was a test harness limitation (the proxy was release-only and did not carry the full factory set), not a package-manifest error.

The second test used the real utah-packages repodata extracted from the pinned image, plus Hummingbird, plus a TunaOS supplemental repo. Results:

- Hummingbird supplied `libxcb`, `libX11`, `fontconfig`, `freetype`, `systemd`, `pam`, and `libxkbcommon`.
- utah-packages supplied `libdrm`, `pixman`, `libinput`, `xcb-util-*`, `libglvnd`, `gtk3`, `cairo`, `pango`, `pulseaudio`, `xorg-x11-server-Xwayland`, and `gdm`.
- The manifest no longer lists `libdisplay-info` explicitly. This was a real conflict: wlroots 0.18.3 needs `libdisplay-info.so.3`, while Utah's `libdisplay-info-0.4.0` provides `.so.4`. The explicit entry forced the incompatible 0.4.0. The dependency must resolve to the 0.3.0 provider (TunaOS/Fedora 44).
- TunaOS's published 20251124 x86_64 index still did not resolve `wayland`, `wayland-protocols`, `mesa`, `grim`, `slurp`, `google-noto-sans-cjk-fonts`, `google-noto-serif-cjk-fonts`, or `bluetooth` in the test. Its build order includes wayland/mesa, so the published index may be incomplete for those or they may live in another target/full base. This is the main open source gap.
- TunaOS metadata signature verification failed with the published `public.gpg` key (`Signing key not found`); the test used `gpgcheck=0` to continue. The key/signature path must be fixed before enabling the repo in a production image.

Current manifest entries that need a source decision:

```text
wayland, wayland-protocols, mesa
grim, slurp
google-noto-sans-cjk-fonts, google-noto-serif-cjk-fonts
bluetooth
```

Also still documented unavailable:

```text
xdg-desktop-portal-wlr
fonts-klee
```

## 9. Open issues / next actions

1. Decide whether to keep the Fedora 44 supplemental repo. It resolves the last missing base packages (grim, slurp, the Google CJK fonts, and bluez) but is a deliberate exception to Utah's no-Fedora-runtime policy. Remove it only when the full Hummingbird/TunaOS base or a Meja build provides those packages.
2. Fix the TunaOS repo key/repomd signature, or keep the repo at `repo_gpgcheck=0` with a documented risk and rely on RPM signature verification.
3. Re-run `--resolve` after any manifest change. It currently resolves (52 contract packages, 578-package transaction) with the supplemental repositories.
4. Add RPMs signing and `gpgcheck=1` for the local Meja repo.
5. Build the image with `packaging/build.sh` then `podman build`, and run `meja-verify-rpm-contract` inside the built image.
6. Only then test a headless DEsk session, X11 apps via Xwayland, screen lock, and the 0.18 screen-sharing limits.

## 10. Resolve rerun with TunaOS (`repo_gpgcheck=0`)

After removing the explicit `libdisplay-info` entry and adding the TunaOS repository with `gpgcheck=1`, `repo_gpgcheck=0`, the resolve no longer has the `libdisplay-info` soname conflict. The remaining failures are exact package-name gaps:

```text
No match for argument: wayland
No match for argument: wayland-protocols
No match for argument: mesa
No match for argument: grim
No match for argument: slurp
No match for argument: google-noto-sans-cjk-fonts
No match for argument: google-noto-serif-cjk-fonts
No match for argument: bluetooth
```

The TunaOS key file `RPM-GPG-KEY-tunaos` contains the RPM signing primary `4E5CC9F8B3B521793D95266E629BE6EA45188366` and the metadata signing subkey `D0ED0FEA5E5BFE3324DFCDACF7A5375898C78B31`. The repomd signature is made by the subkey, but libdnf5 in this build root reports `Signing key not found` for `repo_gpgcheck=1`. Using `repo_gpgcheck=0` with `gpgcheck=1` makes the transaction resolve and still verifies downloaded RPM signatures. That is the working scaffold setting; it is not a substitute for a trusted metadata path in production.

The missing packages are the remaining blocker. They are not a manifest typo: the current Hummingbird os-minimal base, the utah-packages repodata, the full Hummingbird bootc-os image, and the TunaOS published 20251124 x86_64 index we queried do not expose `wayland`, `wayland-protocols`, `mesa`, `grim`, `slurp`, the two CJK font packages, or `bluetooth` under those names. TunaOS's build order includes wayland/mesa, so the likely next step is a complete TunaOS base/target index or a local build of those base packages, not another guess at the manifest.

## 11. Final resolve after binary-package-name fixes and the Fedora 44 supplemental base

Sections 8-10 are the historical failure state. This section supersedes the resolve status.

Two manifest mistakes were fixed:

- `wayland` and `mesa` are source package names. utah-packages publishes the binary packages `libwayland-client`, `libwayland-server`, `libwayland-cursor`, `libwayland-egl`, `mesa-libEGL`, `mesa-libgbm`, and `mesa-dri-drivers`. The manifest now names those binaries. The `wayland-protocols` XML package is still not in the runtime repos; it is a build-time dependency supplied by the buildroot, not listed in the runtime contract.
- The manifest listed `bluetooth`; Fedora's package is `bluez`. The service entry now uses `bluez`.

Added `packages/fedora-44-base.repo` (priority 30, below Hummingbird 10, utah-packages 1, and TunaOS 20) for the base packages none of the Hummingbird/utah-packages/TunaOS indexes carry: `grim`, `slurp`, the Google CJK fonts, and `bluez`. This is a documented exception to Utah's no-Fedora- runtime policy. The repo uses `gpgcheck=1`, `repo_gpgcheck=0`, and the Fedora 44 key; the RPMs are signature-checked.

Final resolve with the actual repo files:

```text
Resolved 52 runtime and build packages on the pinned base
Transaction Summary:
 Installing:       578 packages
 Upgrading:         11 packages
 Replacing:         12 packages
 Downgrading:        1 package
Total size of inbound packages is 925 MiB.
```

The `Operation aborted by the user` line is the `--assumeno` result; the success line immediately before it is the contract resolver's verdict. The remaining known gaps are `xdg-desktop-portal-wlr` and `fonts-klee`, both documented in `[unavailable]`. The local Meja repo is still unsigned, and the TunaOS repo metadata still needs `repo_gpgcheck=0` for the reasons in section 10.

## 12. Utah repo check, Meja-only runtime, and the Meja packages OCI

This section supersedes the Fedora 44 supplemental-repo story in sections 10-11. The runtime image no longer enables any Fedora repository.

### Utah check

The pinned `utah-packages` repodata lists the packages that were previously missing:

```text
grim-1.5.0-3.fc44
slurp-1.5.0-6.fc44
google-noto-sans-cjk-fonts-2.004-11.fc44
google-noto-serif-cjk-fonts-2.003-4.fc44
webrtc-audio-processing1-1.3-13.1.bfin1
libdisplay-info-0.3.0-2.1.bfin1
libdisplay-info-0.4.0-1.hum1.bfin
```

However, the pinned image's `/repository` only carries a subset of the RPMs (the `result/` directory has 19 RPMs); the missing RPMs are not in the image. The image build therefore cannot install grim/slurp/fonts/webrtc from the pinned Utah image, even though the metadata lists them. Utah remains the source of `libdisplay-info 0.4.0`, `webrtc-audio-processing1`, and the rest of the desktop stack; Meja builds the small pieces that the pinned image does not carry.

### Soname gaps and the compatibility package

Utah's `mutter` requires both `libdisplay-info.so.3` and `libdisplay-info.so.4`, but the Utah `libdisplay-info` 0.4.0 package provides only `.so.4`, and the 0.3.0 package provides only `.so.3`. The package names collide, so both versions cannot be installed under the same name. Meja builds `libdisplay-info03-0.3.0-100.hum1.x86_64` from the Hummingbird 0.3.0 payload (the same NVR as Utah's `2.1.bfin1`; the source RPM is signed by the TunaOS key `4E5CC9F8B3B521793D95266E629BE6EA45188366`). The new package name keeps the two sonames side by side:

```text
libdisplay-info03  provides libdisplay-info.so.3
libdisplay-info    provides libdisplay-info.so.4
```

The spec is `packaging/libdisplay-info03.spec`. The next cleanup is to build it from the upstream 0.3.0 source instead of the Hummingbird payload, if the goal is zero TunaOS provenance. That cleanup is done in section 16.

Similarly, `pulseaudio` needs `libwebrtc-audio-processing-1.so.3`. Meja built `webrtc-audio-processing1-1.3-100.hum1.x86_64` from the upstream 1.3.1 source using `packaging/webrtc-audio-processing1.spec` (adapted from the Fedora 44 source spec). The build root uses Fedora 44 devel packages, but the package is Meja-built and no Fedora repository is enabled in the image.

### Meja-built desktop packages

`grim`, `slurp`, and the two Google CJK font packages were built from the upstream source tarballs with `packaging/grim.spec`, `slurp.spec`, `google-noto-sans-cjk-fonts.spec`, and `google-noto-serif-cjk-fonts.spec`, all at release 100. The source tarballs were originally carried in the Fedora 44 source SRPM container; the builds themselves are Meja builds and the specs are the Meja build specs. These packages are in the Meja packages OCI, not in a runtime Fedora repo.

### Meja packages OCI

`packaging/meja-packages.Containerfile` builds `meja-packages:latest` from `repo/`:

```text
FROM scratch
COPY repo/ /repository
LABEL org.meja.repository="meja-local" ...
```

The Meja `Containerfile` consumes it:

```dockerfile
ARG MEJA_PACKAGES_IMAGE=meja-packages:latest
COPY --from=${MEJA_PACKAGES_IMAGE} /repository /etc/pki/meja/repo/
```

The Meja packages OCI now contains the 11 main Meja-built RPMs: `libseat`, `wlroots0.18`, `desk`, `libdisplay-info03`, `webrtc-audio-processing1`, `grim`, `slurp`, and the two Google CJK font packages (plus devel/debug artifacts outside the runtime repo). The Meja image uses only `public-hummingbird-x86_64-rpms`, `utah-packages`, and `meja-local`.

### Final image build

`podman build -t meja:test .` succeeds. The transaction installs the Meja-built `libseat-0.9.3-100.hum1`, `wlroots0.18-0.18.3-100.hum1`, `desk-0.2.2-100.hum1`, `libdisplay-info03-0.3.0-100.hum1`, `webrtc-audio-processing1-1.3-100.hum1`, `grim-1.5.0-100.hum1`, `slurp-1.5.0-100.hum1`, and the two CJK font packages from `meja-local`. The verifier reports:

```text
verified 52 contract packages and the DEsk session files
```

A runtime container check confirms:

```text
libseat-0.9.3-100.hum1.x86_64
wlroots0.18-0.18.3-100.hum1.x86_64
desk-0.2.2-100.hum1.x86_64
libdisplay-info03-0.3.0-100.hum1.x86_64
webrtc-audio-processing1-1.3-100.hum1.x86_64
grim-1.5.0-100.hum1.x86_64
slurp-1.5.0-100.hum1.x86_64
google-noto-sans-cjk-fonts-1:2.004-100.hum1.noarch
google-noto-serif-cjk-fonts-1:2.003-100.hum1.noarch
DEsk v0.2.2 (BETA)
```

The `libdisplay-info03` package provides `libdisplay-info.so.3`, while the Utah `libdisplay-info-0.4.0` package provides `libdisplay-info.so.4`; both are present. The build repos are disabled after the transaction, so the runtime image has no Fedora or TunaOS repository enabled.

### Open issues

1. Sign the Meja-built RPMs and set `gpgcheck=1` in production. The local repo is still `gpgcheck=0` in this scaffold. The `libdisplay-info03` package was rebuilt from the upstream 0.3.0 source; see section 16.
2. `xdg-desktop-portal-wlr` remains documented unavailable; `fonts-klee` is now built from the upstream TTFs with the OFL.
3. Test a headless DEsk session, Xwayland apps, screen lock, and the 0.18 screen-sharing limits.


## 13. DEsk fonts: generated and packaged

This supersedes the font and repo details in section 12.

The DEsk Dockerfile needs Noto core/CJK, Noto Color Emoji, URW base 35, Klee One, and the DejaVu core fonts. The Noto core/CJK/emoji/URW families come from Hummingbird/utah-packages; the CJK fonts are rebuilt from source, and Klee One plus the DejaVu core fonts are packaged from the upstream TTF releases with their OFL/LICENSE attached. The full fontforge build for DejaVu was not needed for the core fonts.

- CJK: `packaging/build.sh` fetches the Noto CJK OTF zips and copies the fontconfig helper files from `packaging/fonts/`; the existing specs build `google-noto-sans-cjk-fonts` and `google-noto-serif-cjk-fonts`.
- Klee One: `packaging/fonts-klee.spec` packages the upstream `KleeOne-Regular.ttf` and `KleeOne-SemiBold.ttf` with the OFL. It installs `/usr/share/fonts/google-klee/` and `/usr/share/licenses/fonts-klee/OFL.txt`.
- DejaVu core: `packaging/fonts-dejavu-core.spec` packages the upstream `dejavu-fonts-ttf-2.37.tar.bz2` core Sans/Serif/Mono TTFs, the fontconfig files, and the LICENSE. The package is `fonts-dejavu-core`.

The build script builds the four fonts and refreshes `repo/`. The font RPMs and `repo/repodata` are generated and ignored; the non-font Meja RPMs remain tracked. The manifest now has 54 contract packages and one unavailable (`xdg-desktop-portal-wlr`). The image build succeeds with:

```text
verified 54 contract packages and the DEsk session files
```

A runtime check shows:

```text
fonts-klee-1.0003-100.hum1.noarch
fonts-dejavu-core-2.37-100.hum1.noarch
google-noto-sans-cjk-fonts-1:2.004-100.hum1.noarch
google-noto-serif-cjk-fonts-1:2.003-100.hum1.noarch
Klee One,Klee One SemiBold,クレー One
DejaVu Sans
DejaVu Sans Mono
DEsk v0.2.2 (BETA)
```

Run the build with the logging script:

```sh
podman exec -i meja-build bash -lc 'cd /work/meja && packaging/build.sh'
```

It appends to `build/logs/build.log`. When a step fails, copy the failing command and the last 100 lines into this file under the step heading, state the cause, and record the fix. When a step passes, record the NEVRA and the verification command output. Do not delete failed runs; they are the record of what the scaffold had to learn.

## 14. xdg-desktop-portal-wlr 0.9.0 and runtime checks

### Build

Added `packaging/xdg-desktop-portal-wlr.spec` and a build step in `packaging/build.sh`; added the package to `packages/meja.toml`, the Meja packages OCI label, and the image comments. It builds upstream v0.9.0 (SHA-256 `b1ffd69748e565a2628ac2a6837f9e46697d6e44a0f11d2719b46d99572f1c13`) against wlroots 0.18's `zwlr_screencopy_manager_v1`; it does not use ext-image-copy and does not require wlroots 0.20. The spec's BuildRequires include `pipewire-devel`, `inih-devel`, `systemd-devel`, `wayland-protocols-devel`, `mesa-libgbm-devel`, and the usual meson/ninja toolchain. The build container needed `pipewire-devel` and `inih-devel` installed; those are now recorded as build requirements, not build steps. The buildroot resolved `pipewire-devel 1.6.1-100.fc43`, `inih-devel 63-1.hum1`, `systemd-devel 261.2-1.1.hum1`, `wayland-protocols-devel 1.50-1.fc44`, and `mesa-libgbm-devel 26.2.8-1.fc44`; the runtime image carries `pipewire 1.6.12-3.hum1.bfin`. The binary links `libpipewire-0.3.so.0`, so the gap is not expected to matter, but it is a build/runtime provenance difference worth watching.

Result: `xdg-desktop-portal-wlr-0.9.0-100.hum1.x86_64.rpm`. The repo was refreshed (14 RPMs), the Meja packages OCI rebuilt, and `meja:test` rebuilt. The image verification is:

```text
verified 55 contract packages and the DEsk session files
```

`xdg-desktop-portal-wlr` is no longer in `[unavailable]`; the manifest has 55 contract packages and no unavailable entries.

### Runtime checks (headless, pixman)

All runs used `meja:test`, `desk --headless --size 1280x800`, and the built-in `--screenshot`/`--exit-after-screenshot` path unless noted.

- Desktop: boots and captures. The screenshot contains the DEsk boot letter; OCR reads `DEsk` and `Setting out the desk`.
- Xwayland: a tiny X11 client (`XWAYLAND-OK`) started with `desk -s` appears on the desk. DEsk logs `an X11 window comes onto the desk: XWAYLAND-OK (-) at 320,124, 540x298`, and the screenshot OCR reads `XWAYLAND-OK`. Xwayland and X11 embedding work on 0.18.
- Idle lock: with `DESK_IDLE_TEST_S=35`, DEsk logs `lock: locked` and `screen: nobody has touched anything for 35 s: dark, the door locked first`. The lock transition is confirmed. `grim` cannot copy the locked output (`failed to copy output HEADLESS-1`), which is the expected screencopy denial for a locked screen; the lock screen itself was not visually captured in this headless run.
- Screen sharing: started a session bus, PipeWire, and `xdg-desktop-portal` inside the DEsk session, then called ScreenCast `CreateSession`/`SelectSources`/`Start` with python-dbus. The wlr backend starts and reaches xdpw, but on the pixman/headless compositor it stops at:

  ```text
  Compositor supports neither ext_image_copy_capture or wlr_screencopy!
  xdpw: failed to initialize screencast
  ```

  This is the documented 0.18 CPU limitation: xdpw 0.9.0 accepts wlr-screencopy only with `linux-dmabuf`, and a pixman/2D headless desk exposes no DMA-BUF. It is not a build or package failure. The working screencast path needs a GL/DRM host (the 0.20 matrix notes GPU hosts work); per-window capture still needs wlroots 0.20/ext-image-copy. The package is built and installed, but screen sharing is **not** proven end-to-end in this headless test. The portal test used a throwaway container with `dbus-daemon`/`dbus-tools` installed only for `dbus-run-session`; the runtime image keeps `dbus-broker` and does not include `dbus-daemon`.

## 15. Current open items after 3 and 4

Done by this pass:

- `xdg-desktop-portal-wlr` 0.9.0 built, packaged, and installed; the manifest has no unavailable entries; the image verifies 55 contract packages.
- Headless desktop, an Xwayland application, and idle screen lock were exercised.

Still open:

1. Test ScreenCast on a GL/DRM host (or a nested GL compositor) to prove the positive path; the headless pixman run hits the documented no-linux-dmabuf limit. Test a real browser/video-call client and the `desk-screen-chooser` on that host.
2. Test lock/unlock and the Super+L binding on a real seat; the headless test used idle lock and could not capture the locked screen.
3. Sign the Meja-built RPMs and set `gpgcheck=1` in production.
4. The wlroots 0.20 migration remains optional (15 `src/wm.c` call sites, payoff screen sharing/per-window capture); do not do it before the image boots.

## 16. Build `libdisplay-info03` from upstream source

The package was previously a payload repack of the TunaOS-built `libdisplay-info-0.3.0-2.1.bfin1` RPM. That gave the runtime the right soname but not a Meja build. The package is now built from the upstream source as a runtime and a devel pair.

- Source: `libdisplay-info-0.3.0.tar.xz` from `https://gitlab.freedesktop.org/emersion/libdisplay-info/-/releases/0.3.0/downloads/`. SHA-256 `6ae77cd937f9cf7d1321d35c116062c4911e8447010a6a713ac4286f7a9d5987`.
- Spec: `packaging/libdisplay-info03.spec` now uses `%autosetup`, `%meson`, `%meson_build`, and `%meson_install`. It builds the shared library and splits the output into `libdisplay-info03` (runtime soname and license) and `libdisplay-info03-devel` (headers, unversioned link, and pkg-config file). It removes only the `di-edid-decode` tool from the buildroot.
- Build script: `packaging/build.sh` builds `libdisplay-info03` before `wlroots0.18` when wlroots is requested. It fetches the tarball with the pinned SHA-256 and stops on failure before refreshing `repo/`.
- Build image: `meja-build` and `meja-build-net` now have Meja's `libdisplay-info03` and `libdisplay-info03-devel` installed. Fedora's `libdisplay-info` and `libdisplay-info-devel` are removed. The update removed the Fedora packages, then installed the Meja runtime and devel, and reinstalled `wlroots0.18`, `wlroots0.18-devel`, and `desk` from the repo. The wlroots build log shows `Run-time dependency libdisplay-info found: YES 0.3.0` and links `/usr/lib64/libdisplay-info.so`, so the build uses Meja's devel and runtime.
- Result: `libdisplay-info03-0.3.0-100.hum1.x86_64.rpm` and `libdisplay-info03-devel-0.3.0-100.hum1.x86_64.rpm`. The runtime library is stripped and has the same SONAME and the same exported symbol set as the old TunaOS build. Both RPMs are in `repo/` and `meja-packages:latest`.
- Verification: `podman build -t meja:test .` completes and reports `verified 55 contract packages and the DEsk session files`. The headless DEsk screenshot test exits 0 and writes `/shots/desk.png`. The runtime image has the new packages, no TunaOS repository, and no devel package. `desk` and wlroots resolve `libdisplay-info.so.3` to the new runtime package. The contract checks pass: 55 packages, 0 unavailable.

## 17. Add the headless regression harness

This pass adds `scripts/test-headless.sh` and the in-container scenario runner `tests/headless/scenario.sh`. The harness keeps the existing image build and the 55-package contract unchanged. It does not change package provenance or the runtime image composition.

The host harness checks the manifest contract, the install manifest, the installed image contract, the desk version, and the X11 input probe build. It runs four scenarios in separate `meja:test` containers with `--network=none`:

- `boot`: runs DEsk with the built-in screenshot path. It checks the exit code, the pixman log lines, the `DEsk running` line, and the PNG size and color content.
- `interactive`: starts DEsk with the session autostart path. It runs an X11 probe named `XWAYLAND-OK`, waits for Xwayland, sends an X11 XTest key, checks the window log line, tests the regular and primary clipboard selections with `wl-copy` and `wl-paste`, takes a `grim` screenshot, and waits for the desk to reach the up state.
- `idle`: sets `DESK_IDLE_TEST_S=3`. It checks the `lock: locked` line and the idle dark line that says the door locked first. It checks that DEsk is still running.
- `session`: starts `desk-session` with a temporary autostart config. It checks that DEsk starts, the autostart probe runs, the log contains the autostart entry, and a screenshot is valid.

The harness prints PASS/FAIL per check and a final summary. It runs each scenario in a tmux session named `meja-headless-<pid>-<mode>` and keeps the scenario and DEsk logs under `build/logs/`. The full check list and the known limits are in `docs/headless-testing.md`.

The verification run on 2026-12-05 passed all 5 host checks and all 23 scenario checks. The known limits are recorded in the harness output and in `docs/headless-testing.md`: no ScreenCast positive test on pixman, no locked-screen visual capture, and no real-seat input or Super+L test. The harness does not claim ScreenCast works headless.

The X11 input probe is `tests/headless/xwayland-input.c`. It is a test binary, not a package. The harness builds it with the host gcc and X11/Xtst development files, or falls back to the `meja-build` container.

## 18. Batch 1: safe P1 parity packages

This pass adds 130 packages to `[desk]` in 10 groups: firmware and microcode, networking, fonts, command line tools, audio and Bluetooth, base and boot, file systems, power and monitoring, printing and scanning, and media and GPU. It does not add `power-profiles-daemon`. The image ships `tuned-ppd`, which provides `ppd-service`, and the two packages conflict.

`podman build -t meja:test .` completed and reported `verified 185 contract packages and the DEsk session files`. The contract count moved from 55 to 185. The headless regression suite reported 5 host checks passed, 23 scenario checks passed, and `OVERALL: PASS`.

## 19. Batch 2a: Flatpak and container tooling

This pass adds six manifest packages: `flatpak` and `flatpak-spawn` to `[services]`, and `buildah`, `distrobox`, `toolbox`, and `systemd-container` to `[desk]`. It does not add a Flatpak remote, an app set, or a Flatpak policy. It does not add the VM host stack. `power-profiles-daemon` stays out; `tuned-ppd` provides `ppd-service`. No Flatpak app was installed and no remote was configured.

The contract checks report 191 validated contract packages and 0 unavailable. The manifest entry count went from 179 to 185: the existing 179 plus the six new names. The contract count went from 185 to 191. The install check reports the same 191 names and the same three repositories: `meja-local`, `utah-packages`, and `public-hummingbird-x86_64-rpms`.

### Dry run and image build

The dry run against the enabled repositories resolves to 28 installs: the six requested packages plus 22 dependencies. The transaction summary is 28 installing, 0 removing, 42 MiB to download, and 172 MiB of extra disk. There are no conflicting requests. The command exits 1 because `--assumeno` aborts the transaction, which is the expected result. The log is `build/logs/resolve-u4.log`.

The first `podman build -t meja:test .` run failed at the OCI commit step with `no space left on device`. The image tag was not updated. The fix was to remove stopped test containers and dangling images, which freed about 25 GiB. The rebuild succeeded. The final log is `build/logs/image-build-u4.log`. In that log the build reports the verification line, followed by the OCI commit and tag steps:

```text
verified 191 contract packages and the DEsk session files
...
[2/2] COMMIT meja:test
--> a1917aa36a9b
Successfully tagged localhost/meja:test
```

The new image is `localhost/meja:test` with ID `a1917aa36a9b`. The image has 1106 packages. The six direct packages account for 28 image packages because `buildah` pulls a QEMU and capstone closure. The matrix snapshot exports 1106 names.

### Headless suite

`build/logs/headless-u4.log` reports:

```text
Host checks: 5 passed, 0 failed
Scenarios:   4 passed, 0 failed
OVERALL: PASS
```

The command exited 0. The four scenarios are boot, interactive, idle, and session. The 23 scenario checks pass. The known limits are the documented ones: no ScreenCast positive test on pixman, no locked-screen visual capture, and no real-seat input. The suite did not test ScreenCast and does not claim it works.

### In-image checks

One container from the new image runs these commands:

```text
== flatpak --version ==
Flatpak 1.19.0

== flatpak-spawn --help (head) ==
Usage:
  flatpak-spawn [OPTION…] COMMAND [ARGUMENT…]

Run a command in a sandbox

== buildah --version ==
buildah version 1.46.1 (image-spec 1.1.1, runtime-spec 1.3.0)
== toolbox --version ==
bash: line 5: /usr/sbin/toolbox: cannot execute: required file not found
exit=127
== distrobox --version ==
distrobox: 1.8.2.5
== podman info OCIRuntime ==
time="2026-12-05T21:53:09Z" level=warning msg="Using rootless single mapping into the namespace. This might break some images. Check /etc/subuid and /etc/subgid for adding sub*ids if not using a network user"
crun
== systemd-container / systemctl ==
systemd 261 (261.2-1.1.hum1)
```

The RPM NEVRAs are: `flatpak-1.19.0-2.hum1.bfin.x86_64`, `flatpak-spawn-1.0.6-1.hum1.bfin.x86_64`, `buildah-1.46.1-1.1.hum1.x86_64`, `toolbox-0.3-7.hum1.bfin.x86_64`, `distrobox-1.8.2.6-1.hum1.bfin.noarch`, and `systemd-container-261.2-1.1.hum1.x86_64`. `distrobox --version` prints `1.8.2.5` while the package NEVRA is `1.8.2.6`. The full log is `build/logs/inimage-u4-checks.log`.

`toolbox` is installed but does not run in the test container. Its ELF interpreter is `/run/host/usr/lib64/ld-linux-x86-64.so.2`, which the container does not have. With a temporary symlink to `/lib64/ld-linux-x86-64.so.2`, the same binary prints `toolbox version 0.3`. The stock container result is the `required file not found` failure. This is a container environment limit, not a package build failure.

`systemd-container` installs `systemd-nspawn`, `machinectl`, and related tools, but no `systemd-container` executable. `systemctl --version` reports systemd 261.2, which is the package version. No libvirt stack was started.

### Rootless container limit

The rootless mount test is blocked in the test container. The stock image has empty `/etc/subuid` and `/etc/subgid`. `podman info` reports the OCI runtime `crun` and warns that it uses a rootless single mapping. A throwaway container run as `pipewire` (UID 982) with a temporary subuid range reaches `newuidmap` and fails with:

```text
newuidmap: write to uid_map failed: Operation not permitted
```

A rootful control with the same container also fails to unpack `alpine:latest` because the image contains `/etc/shadow` owned by GID 42 and the container's single mapping has no GID 42:

```text
potentially insufficient UIDs or GIDs available in user namespace (requested 0:42 for /etc/shadow)
```

The bind mount itself was not verified. The test container's user namespace and missing subuid/subgid files are the limits. This is not evidence that podman or the mount is broken on a normal host. Do not claim a rootless container mount works from this run.

### Matrix refresh

The new snapshot is `docs/matrices/meja-rpms.txt` with 1106 names. The regenerated TSV has 444 contract rows and 381 non-GNOME runtime rows. The new counts are 205 present, 176 gaps, 36 P1, 122 P2, and 18 P3. The six new packages account for six P1 closures. `buildah` also pulled `capstone` as a dependency, which closes one P2 gap in power and monitoring. The component table and counts table in `docs/matrices/UTAH-PARITY.md` were updated to the TSV. `python3 scripts/utah-parity.py --check` and `./scripts/test-utah-parity.sh` both pass. The `scripts/test-utah-parity.sh` expected counts were updated to 205, 176, 36, and 122.

The contract count also moved from 185 to 191 in `AGENTS.md`, `docs/glossary.md`, `docs/headless-testing.md`, `docs/decisions.md` D13 and D24, and the `scripts/test-headless.sh` checks. Historical build log entries keep the original 185. The headless script now expects 191.

## 20. U5a: the 15 non-oo7 security tools

The unit adds 15 packages to `[desk]`: `cracklib-dicts`, `crypto-policies-scripts`, `fido2-tools`, `fprintd`, `fprintd-pam`, `gnupg2-utils`, `gnutls-utils`, `keyutils`, `opensc`, `openssh-askpass`, `pam-u2f`, `pamu2fcfg`, `pcsc-lite`, `pcsc-lite-ccid`, and `tpm2-tools`. The manifest groups them by function: fingerprint (`fprintd`, `fprintd-pam`), TPM (`tpm2-tools`), smartcard and CCID (`pcsc-lite`, `pcsc-lite-ccid`, `opensc`), FIDO2 and U2F (`fido2-tools`, `pam-u2f`, `pamu2fcfg`), GnuPG and crypto (`gnupg2-utils`, `gnutls-utils`, `keyutils`, `cracklib-dicts`, `crypto-policies-scripts`), and PAM askpass (`openssh-askpass`). The four `oo7` packages and `sudo-rs` stay out. They are U5b and U6.

### Dry run and image build

The manifest check and the install check both report 206 contract packages and 0 unavailable. The dry run resolves the full 206-package transaction on the enabled Hummingbird, utah-packages, and meja-local repositories. It installs the 15 direct packages plus four dependencies: `libfprint`, `openpace`, `opensc-libs`, and `tpm2-tss-fapi`. It upgrades `tpm2-tss` from 4.2.2 to 4.2.3 for `tpm2-tools`. The transaction summary is 19 installing, 1 upgrading, 0 removing. There are no conflicts and no removals. The log is `build/logs/install-resolve-u5a.log`. The command does not use `--allowerasing`.

The image build in tmux (`build/logs/image-build-u5a.log`) ends with:

```text
verified 206 contract packages and the DEsk session files
```

The new image is `localhost/meja:test` with ID `ce7a69e682ce02d800268836794cf981cb9a5f9f465a161b8353a343edb1aee`. It has 1125 packages: the 1106-package U4 image plus the 15 direct tools and the four dependencies. The build did not need a disk cleanup.

### Headless suite

`build/logs/headless-u5a.log` reports 5 host checks, 4 scenarios, and 23 scenario checks:

```text
Host checks: 5 passed, 0 failed
Scenarios:   4 passed, 0 failed
OVERALL: PASS
```

The command exited 0. The scenarios are boot, interactive, idle, and session. The known limits are unchanged: no ScreenCast positive test on pixman, no locked-screen visual capture, and no real-seat input.

### PAM unchanged proof

The snapshot before the build is `build/logs/pam-before.txt` with 22 files. The snapshot after the build is `/tmp/pam-after.txt` with the same 22 files. The diff is empty:

```text
$ diff build/logs/pam-before.txt /tmp/pam-after.txt
$ echo $?
0
```

The build added no `/etc/pam.d` file and changed no existing one. The before snapshot covers 12 files, owned by 11 packages; `/etc/pam.d/switchable-auth` is not owned by any package. The full before list is `build/logs/pam-owners-before.txt`. The after owner list was not needed because the byte diff is empty.

### In-image tool checks

The container has no fingerprint reader, smartcard, or FIDO device. These are CLI and package checks, not hardware tests. No result below is evidence that a reader, card, or token works.

The real command and result are in `build/logs/tool-checks-u5a.log`. The named commands and their exact results are:

```text
$ fprintd --version
bash: line 1: fprintd: command not found
[exit=127]

$ /usr/libexec/fprintd --version
(fprintd:1): fprintd-WARNING **: couldn't parse command-line options: Unknown option --version
[exit=1]

$ fprintd-list --version
Failed to connect to session bus: Could not connect: No such file or directory
[exit=1]

$ tpm2_getrandom --help
Usage: tpm2_getrandom [<options>] <arguments>
...
[exit=0]

$ pcsc_scan --help
bash: line 1: pcsc_scan: command not found
[exit=127]

$ pcscd --version
pcsc-lite version 2.5.2
...
Enabled features: USB serial filter_names libudev polkit systemd Linux x86_64 ...
[exit=0]

$ gnutls-cli --version
gnutls-cli 3.8.14
...
[exit=0]

$ gpg --version
gpg (GnuPG) 2.4.9
libgcrypt 1.12.4-unknown
...
[exit=0]

$ pamu2fcfg --help
Usage: pamu2fcfg [OPTION]...
...
Report bugs at <https://github.com/Yubico/pam-u2f/issues>.
[exit=0]

$ fido2-token --help
fido2-token: invalid option -- '-'
fido2-token: invalid option -- 'h'
usage: fido2-token -C [-d] device
...
[exit=1]
```

`fprintd` is a daemon binary at `/usr/libexec/fprintd`, not a user command on `PATH`. It does not implement `--version`. `pcsc-lite` ships `pcscd` but not `pcsc_scan`; `pcsc_scan` is in the separate `pcsc-tools` package, which the 15-package scope does not add. The `fido2-token --help` failure is the tool's actual option handling: this build uses short options and exits 1 on the long `--help` form. `pamu2fcfg --help` and `fido2-token` are the useful registration probes, but both need a FIDO device that the container does not have. `tpm2_getrandom --help` prints the option help without opening a TPM. The versions are: `fprintd`/`fprintd-pam` 1.94.5, `tpm2-tools` 5.8, `pcsc-lite` 2.5.2, `opensc` 0.27.1, `gnupg2-utils` 2.4.9, `gnutls-utils` 3.8.14, `keyutils` 1.6.3, `cracklib-dicts` 2.10.3, `crypto-policies-scripts` 20260812-1.git359ab16.1, `fido2-tools` 1.17.0, `pam-u2f`/`pamu2fcfg` 1.4.0, and `openssh-askpass` 10.6p1.

### Matrix refresh

The new snapshot is `docs/matrices/meja-rpms.txt` with 1125 names. The regenerated TSV has 444 contract rows and 381 non-GNOME runtime rows. The new counts are 220 present, 161 gaps, 21 P1, 122 P2, and 18 P3. The 15 new packages close 15 P1 gaps. `libfprint`, `openpace`, `opensc-libs`, and `tpm2-tss-fapi` are dependencies that did not close Utah contract gaps. The manifest now explicitly lists 157 runtime packages. The component table and counts table in `docs/matrices/UTAH-PARITY.md` were updated to the TSV. `python3 scripts/utah-parity.py --check` and `./scripts/test-utah-parity.sh` both pass. The `scripts/test-utah-parity.sh` expected counts were updated to 220, 161, and 21.

The contract count moved from 191 to 206 in `AGENTS.md`, `docs/glossary.md`, `docs/headless-testing.md` current-state lines, and the `scripts/test-headless.sh` header and three grep strings. Historical build log entries keep the original 191. The headless script now expects 206.

## 21. U5b: oo7 Secret Service design spike and throwaway collision test

The unit is a design spike plus a throwaway-container test. It did not modify `packages/meja.toml`, did not change the `meja:test` image, and did not install anything into the main image. The design note is `docs/spikes/oo7-secret-service.md`. The raw commands and outputs are `build/logs/oo7-spike.log`. The spike covers `oo7-cli`, `oo7-daemon`, `oo7-portal`, and `pam_oo7` from the utah-packages repository. The repo has no `oo7` meta package.

### Exact NEVRAs

The repo contains these four packages. The versions use the RPM caret form `0.7.0~beta^1.e91b98a`.

```text
oo7-cli-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64
oo7-daemon-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64
oo7-portal-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64
pam_oo7-0.7.0~beta^1.e91b98a-1.hum1.bfin.x86_64
```

The image has `gnome-keyring-50.0-1.hum1.bfin.x86_64` and `gnome-keyring-pam-50.0-1.hum1.bfin.x86_64`. The image has no oo7 package. The manifest has no oo7 entry. The `oo7-cli` binary reports `oo7-cli 0.7.0-alpha`.

### Test setup

The tests ran in throwaway containers started with `podman run --rm`. The base image is `localhost/meja:test` with ID `ce7a69e682cea02d800268836794cf981cb9a5f9f465a161b8353a343edb1aee`. The image has systemd 261.2. The utah-packages repo is at `file:///etc/utah-packages` and is disabled in the image. The spike enabled it only inside the throwaway container. The container had no systemd user manager, no login seat, no display, and no real login keyring. Those limits are why the systemd unit activation path, the PAM unlock path, and the GTK app path are not claimed as tested.

### What resolved

The command `dnf install --assumeno --enablerepo=utah-packages oo7-daemon oo7-portal pam_oo7` resolved three packages, 4 MiB of inbound payload, 14 MiB of extra installed space, and 0 bytes to remove. The actual `-y` install in an ephemeral container returned 0. The transaction installed three packages, removed none, and replaced none. The image still had gnome-keyring and gnome-keyring-pam. The install did not conflict on any RPM file path. The three-package install does not include `oo7-cli`. The separate `oo7-cli` package was installed for the CLI test in a second container transaction of four packages, also with 0 removals.

The install left the classic D-Bus files owned by gnome-keyring:

```text
/usr/share/dbus-1/services/org.freedesktop.secrets.service
/usr/share/dbus-1/services/org.freedesktop.impl.portal.Secret.service
```

Both point to `/usr/bin/gnome-keyring-daemon --start --foreground --components=secrets`. The oo7 packages added `/usr/libexec/oo7-daemon`, `/usr/libexec/oo7-daemon-login`, `/usr/libexec/oo7-portal`, `/usr/lib64/security/pam_oo7.so`, the systemd user units, the oo7 D-Bus alias, and the oo7 portal files. They did not remove the gnome-keyring files and did not edit the PAM stacks.

### What conflicted

The conflict is name ownership and activation path, not an RPM file conflict.

- `org.freedesktop.secrets` has two activation paths. gnome-keyring owns the classic `/usr/share/dbus-1/services/org.freedesktop.secrets.service`. oo7-daemon owns `/usr/lib/systemd/user/dbus-org.freedesktop.secrets.service`, a symlink to `oo7-daemon.service`, and that unit declares `BusName=org.freedesktop.secrets`. Both daemons can register the name. The first owner wins.
- `org.freedesktop.impl.portal.Secret` is still owned by gnome-keyring's classic service file. oo7-portal owns a different name, `org.freedesktop.impl.portal.desktop.oo7`, and a portal config with `DBusName=org.freedesktop.impl.portal.desktop.oo7`, `Interfaces=org.freedesktop.impl.portal.Secret`, and `UseIn=gnome`. The oo7 portal does not take the portal Secret name.
- The image's `gnome-keyring.portal` is also `UseIn=gnome`. The wlr portal has only Screenshot and ScreenCast. Neither `xdg-desktop-portal-gtk` nor `xdg-desktop-portal-gnome` ships a Secret backend. The portal Secret gap on a non-GNOME session is pre-existing and is not filled by oo7 as packaged.
- gnome-keyring owns `/usr/lib/systemd/user/gnome-keyring-daemon.service`, `/usr/lib/systemd/user/gnome-keyring-daemon.socket`, and `/etc/xdg/autostart/gnome-keyring-secrets.desktop`. The oo7 install does not disable any of them. The gnome-keyring autostart can still start the old daemon at login.
- The PAM modules are different files: `/usr/lib64/security/pam_gnome_keyring.so` and `/usr/lib64/security/pam_oo7.so`. There is no `/etc/pam.d/keyrings` file. The image's `/etc/pam.d/passwd`, `newusers`, and `chpasswd` reference the gnome-keyring module. The authselect `with-pam-gnome-keyring` feature is available but not enabled. If enabled in a throwaway container, it adds `optional pam_gnome_keyring.so only_if=login auto_start` to the auth and session stacks of `system-auth` and `password-auth`. It does not create a keyrings include and does not change `passwd`.
- `pam_oo7` ships no PAM configuration. The upstream README example uses `auth optional pam_oo7.so` without a service guard. If inserted into `system-auth` unchanged, it would also run for `sudo` and other services. The gnome-keyring authselect feature uses `only_if=login`; the oo7 README does not show that guard.

The runtime collision test in a `dbus-run-session` container showed first-owner-wins. Start gnome-keyring first, then oo7-daemon. gnome-keyring keeps `org.freedesktop.secrets`. oo7-daemon exits with `There is an instance already running. Run with --replace to replace it.` and `Zbus error name already taken on the bus`. Start oo7-daemon first, then gnome-keyring. oo7 keeps the name and gnome-keyring does not take it. Start a session bus with no daemon and run `oo7-cli list`. The classic service file activates gnome-keyring-daemon, not oo7-daemon, and the client then fails on a keyring prompt because the container has no display.

### What started

`oo7-daemon` starts and registers `org.freedesktop.secrets`. It creates a default Login collection when none exists. With an empty-password Login keyring, `oo7-cli store -s ""` and `oo7-cli lookup -s "" --secret-only` succeeded. `oo7-cli list -s ""` showed the item. Without `-s ""`, `list` exited 0 with no item. The `change-secret` command prompts for the current password and could not run without a TTY. The CLI is pre-1.0 and reports `0.7.0-alpha`.

`oo7-portal` starts manually and registers `org.freedesktop.impl.portal.desktop.oo7`. The portal Secret name remains `(activatable)` and is backed by the gnome-keyring service file. The oo7 portal config is `UseIn=gnome`, so the portal daemon should not select it on a DEsk session.

The oo7 PAM listener starts on `/run/user/1000/oo7-pam.sock` when `/run/user/1000` exists. The `pam_oo7` README says `$XDG_RUNTIME_DIR/oo7/pam.sock`. The binary uses `/run/user/$UID/oo7-pam.sock`. The README path is inaccurate. The package does not ship a tmpfiles.d entry for the socket; the daemon creates it at runtime.

The valid PAM container test used a synthetic SHA-512 user, a logging PAM module, and these stacks. A fail-open stack with `required pam_unix`, `optional pam_log`, and `optional pam_oo7` and no trailing deny returned success for the correct password and authentication failure for the wrong password. The logging module ran. A stack with `required pam_oo7` and the daemon absent also returned success in this container, so the optional recommendation is still required by the upstream README, but the container did not reproduce a pam_oo7 failure. A stack with `sufficient pam_unix` and optional modules after it succeeded, but the modules after it did not run. That is the ordering risk.

### What could not be tested and why

The container has no systemd user manager, so the oo7 systemd user units, the `PrivateUsers=yes` sandbox, the `ImportCredential` handling, and the systemd D-Bus activation path were not tested. It has no display, so the GTK app test and the real keyring unlock prompt were not tested. It has no real login keyring, so the positive pam_oo7 unlock path with a login password and a matching keyring password was not tested. The portal daemon selection for a non-GNOME Secret request was not tested; only manual startup of oo7-portal was tested. Boot, first-user login, `sudo -i`, `sudo -u`, and a full rollback were not tested. Those require a VM or a real session. The container PAM test also did not reproduce a pam_oo7 failure, so the fail-open property was verified with a logging module and the correct and wrong passwords, not by forcing pam_oo7 to fail.

### Recommendation

Defer the swap. Do not ship oo7 as an add-on beside gnome-keyring. The RPM install is clean, but the runtime is a two-daemon collision and the portal remains on gnome-keyring. The only acceptable path is a replace: remove gnome-keyring and its autostart and units, install oo7-daemon and pam_oo7, rebuild or reconfigure oo7-portal for a non-GNOME session, add a real authselect feature or package-maintained PAM drop-in, run the VM test matrix, and prove the rollback. The risk I would accept is a beta Secret Service regression and a keyring migration failure, but only after the portal and PAM tests pass and the rollback is proven. Without those, I would not accept the risk of a login lockout or two secret stores.

## 22. U7: Batch 2b, IBus and input set

The unit adds 16 packages to `[desk]`: the IBus framework and GTK module (`ibus-gtk4`, `ibus-typing-booster`, `emoji-picker`), the Korean engine (`ibus-hangul`, `libhangul`), the Chinese engine (`ibus-libpinyin`, `libpinyin`), the Japanese engines (`ibus-anthy`, `anthy-unicode`, `mozc`, `ibus-mozc`), the remappers and accessibility tools (`kanata`, `ydotool`, `brltty`), and the m17n data libraries (`m17n-db`, `m17n-lib`). It also fixes the `ibus-mozc` classification in `scripts/utah-parity.py`. The contract moves from 206 to 222 packages. The image build verifies 222 contract packages and the DEsk session files.

### The ibus-mozc finding

`mozc` ships only `/usr/libexec/mozc/mozc_server` and `mozc_tool`. It does not ship an IBus engine. The IBus bridge is a separate package, `ibus-mozc`, which ships `/usr/libexec/ibus-engine-mozc`. Without `ibus-mozc`, the Japanese IBus engine does not register, so the Japanese half of the first language wave is non-functional. `ibus-mozc` is available in utah-packages at `2.29.5111.102-22.hum1.bfin`. The manifest comment records this. The package is the 16th addition.

The classification fix: `scripts/utah-parity.py` listed `ibus-mozc` in the GNOME set, which is wrong because it is an IBus engine bridge, not a GNOME package. The change removes it from the GNOME set and the GNOME component map, adds it to the Input, remap, and accessibility component map, and leaves it in the P1 set because it was already there. No other classification was touched.

### Counts

The pre-build TSV regeneration used the old 1125-name image snapshot, so the 16 manifest packages were still gaps. It showed 382 runtime rows, 220 present, 162 gaps, 22 P1 gaps, 46 GNOME rows, and an 18-row Input component. The final TSV regeneration used the new 1184-name snapshot. The final counts are 444 contract rows, 382 runtime rows, 236 present, 146 gaps, 6 P1 gaps, 122 P2 gaps, 18 P3 gaps, 0 unprioritized, 46 GNOME rows, 10 build rows, 5 unavailable rows, and 0 unassigned. The Input component is 18 rows: 16 present, 2 gaps (`evtest` P2 and `fcitx5-gtk` P3). `ibus-mozc` is an Input row, present, P1.

The 16 new packages close 16 P1 gaps. The pre-build P1 count was 22 because the classification move added `ibus-mozc` as a new runtime P1 gap while the old snapshot still had the 16 manifest packages as gaps. The final P1 count is 6: the four `oo7` packages, `sudo-rs`, and `power-profiles-daemon`.

### Build result

The build ran in tmux session `meja-u7-build` with the log `build/logs/image-build-u7.log`. `podman build -t meja:test .` completed successfully. The image ID is `9bb79e15355c0baa7ee78cf62155578e53a3d13a4d8fabada3845b3abbd050fe`. The build took about 6 minutes. The log contains `verified 222 contract packages and the DEsk session files` and `Successfully tagged localhost/meja:test`. There was no disk error and no cleanup rebuild.

### Headless result

The suite ran in tmux session `meja-u7-headless` with the log `build/logs/headless-u7.log`. The result is `Host checks: 5 passed, 0 failed`, `Scenarios: 4 passed, 0 failed`, `OVERALL: PASS`, and `EXIT=0`. The scenarios are boot (8 checks), interactive (8 checks), idle (3 checks), and session (4 checks). This is a desktop smoke test only. It does not test IBus input. The `scripts/test-headless.sh` header and three grep strings were updated from 206 to 222.

### Package checks

The 16 NEVRAs are:

```text
anthy-unicode-1.0.0.20260213-1.hum1.bfin.x86_64
brltty-6.9.1-9.hum1.bfin.x86_64
emoji-picker-2.31.6-1.hum1.bfin.noarch
ibus-anthy-1.5.18-1.hum1.bfin.x86_64
ibus-gtk4-1.5.35~beta2-2.hum1.bfin.x86_64
ibus-hangul-1.5.5-13.hum1.bfin.x86_64
ibus-libpinyin-1.16.6-1.hum1.bfin.x86_64
ibus-mozc-2.29.5111.102-22.hum1.bfin.x86_64
ibus-typing-booster-2.31.6-1.hum1.bfin.noarch
kanata-1.12.0-1.hum1.bfin.x86_64
libhangul-0.2.0-1.hum1.bfin.x86_64
libpinyin-2.11.92-1.hum1.bfin.x86_64
m17n-db-1.8.17-1.hum1.bfin.noarch
m17n-lib-1.8.7-1.hum1.bfin.x86_64
mozc-2.29.5111.102-22.hum1.bfin.x86_64
ydotool-1.0.4-11.hum1.bfin.x86_64
```

`ibus` is `1.5.35~beta2-2.hum1.bfin`. The `ibus-gtk4` package is the beta `1.5.35~beta2-2`. That beta status is noted here and in the manifest.

The exact checks are in `build/logs/ibus-u7.log`. The key results are:

- `ibus-daemon --version` prints `ibus-daemon - Version 1.5.35-beta2` and exits 0.
- `ibus-gtk4-cli` is not installed; the command reports `ibus-gtk4-cli: not found`.
- `ibus-hangul` is not on `PATH`, but `/usr/libexec/ibus-engine-hangul` exists and is executable.
- `ibus-libpinyin` is not on `PATH`, but `/usr/libexec/ibus-engine-libpinyin` exists and is executable.
- `ibus-anthy` is not on `PATH`, but `/usr/libexec/ibus-engine-anthy` exists and is executable.
- `/usr/libexec/ibus-engine-mozc` exists and is executable.
- `/usr/libexec/mozc/mozc_server` exists and is executable.
- `kanata --version` prints `kanata 1.12.0` and exits 0.
- `ydotool --version` prints `ydotool: Unknown command: --version` and `Run 'ydotool help' if you want a command list`, and exits 1. The package still provides `/usr/bin/ydotool`; the version flag is not supported by this build.
- `brltty --version` prints `BRLTTY 6.9.1 rev BRLTTY-6.9.1 [https://brltty.app/]` and exits 0. It also prints brltty daemon and log lines.

### Dry run

The dry run is in `build/logs/resolve-u7.log`. The command resolved 222 runtime and build packages on the pinned base. The transaction installs 59 packages, downloads 96 MiB, adds 423 MiB, and removes 0 bytes. All 16 packages are in the install list. There is no conflict and no removal. The command did not use `--allowerasing`.

### No IBus functional test

The host has `/dev/dri`. The `meja:test` container does not expose it: `podman run --rm localhost/meja:test ls -d /dev/dri` returns `ls: cannot access '/dev/dri': No such file or directory`. The container has no session, no keyboard, no display, and no Wayland seat. The headless suite uses pixman and an X11 XTest probe through Xwayland. It does not test the compositor seat's keyboard path or IBus input. The real test (candidate window, commit, one GTK app, one Qt app, one terminal app, and a real keyboard) needs a GL/DRM host with a session and a real keyboard. No IBus functional test was possible in this unit. No engine loads and no input works is claimed.

### Matrix and docs refresh

The new snapshot is `docs/matrices/meja-rpms.txt` with 1184 names. The regenerated TSV has 444 contract rows and passes `python3 scripts/utah-parity.py --check` and `./scripts/test-utah-parity.sh`. The counts table, component table, area table, section 6 table and prose, and the regeneration section in `docs/matrices/UTAH-PARITY.md` were updated to the final TSV. The current-state lines in `AGENTS.md`, `docs/glossary.md`, and `docs/headless-testing.md`, the `scripts/test-headless.sh` grep strings, and `docs/decisions.md` D24 and D25 were updated to the 222-package contract and the final matrix counts. Historical entries keep their original counts.

## 23. U6: sudo-rs swap spike and spare-image test

Date: 2026-12-05. Scope: a spike and spare-image test, not a manifest merge. The committed packages/meja.toml is unchanged and the main meja:test image is unchanged. The spike recommendation is to stay on GNU sudo for now.

### Test setup

- The utah-packages sudo-rs RPM is 0.2.15-1.hum1.bfin.x86_64, 689542 bytes. It provides /usr/bin/sudo-rs, /usr/bin/visudo-rs, and /usr/bin/su-rs only. It requires the sudo package. It does not ship /usr/bin/sudo, /usr/bin/sudoedit, /usr/bin/visudo, PAM configs, or /etc/sudoers.d. The full facts are in build/logs/u6-sudors-package-facts.log.
- The base image has sudo-1.9.17-16.p2.3.hum1.x86_64 with /usr/bin/sudo, /usr/bin/sudoedit, /usr/bin/visudo, and the PAM configs /etc/pam.d/sudo and /etc/pam.d/sudo-i. The base marks sudo as a DNF5 protected package in /usr/share/dnf5/libdnf.conf.d/protect-sudo.conf and /etc/dnf/protected.d/sudo.conf.
- The stock [swap] logic in scripts/install-packages.py and scripts/verify-rpm-contract.py removes the old key but never adds the replacement. A resolve with only the swap entry showed Removing: sudo and install 0 B. The log is build/logs/u6-swap-only-resolve.log.
- The swap build used /tmp/sudors with the [swap] entry and a test-only sudo-rs package entry, plus a test Containerfile that removed the two protect-sudo configs. The build failed at the install step with:

```text
Problem: package sudo-rs-0.2.15-1.hum1.bfin.x86_64 from utah-packages requires sudo, but none of the providers can be installed
  - conflicting requests
```

No tagged image was produced by this attempt. The exact log is build/logs/image-build-sudors.log.
- Because the stock package cannot be swapped, a second build used /tmp/sudors-coexist with the original Containerfile and a copy of meja.toml that added sudo-rs to [desk] without the swap entry. It built localhost/meja:sudo-rs-test with ID 5f8958fab9d1a9ec9ed481982d3290aa918c96bebff4c0e76379107dd610679b and verified 223 contract packages. This is a coexistence image, not a swap image.
- The functional tests ran in a throwaway container from that image. The script moved /usr/bin/sudo to /usr/bin/sudo.gnu and created a test-only symlink /usr/bin/sudo -> sudo-rs. The image itself still has GNU sudo at /usr/bin/sudo and no sudo-rs-provided /usr/bin/sudo. The tests measure the sudo-rs binary, not the package transaction.
- Test users: testuser with password U6-Test-Passw0rd-9x, added to wheel; dropinuser with the same password, not in wheel, used for the /etc/sudoers.d test. The password is test-only and appears in the log.
- The exact functional log is build/logs/u6-sudors-functional.log. The PAM service log is build/logs/u6-sudors-pam-services.log. The broken-sudoers logs are build/logs/u6-sudors-broken-sudoers.log and build/logs/u6-sudors-failclosed3.log, with GNU counterparts u6-gnu-broken-sudoers.log and u6-gnu-failclosed3.log.

### Exact commands and results

The swap build command was:

```text
podman build -t meja:sudo-rs-test -f /tmp/sudors/Containerfile /tmp/sudors
```

It failed at the install step with the dependency error above. The stock [swap] resolve command was:

```text
python3 /usr/local/libexec/meja-install-packages --resolve /mnt/packages/base.toml /mnt/packages/meja.toml
```

with a temp manifest containing only the swap entry. It printed:

```text
Removing:
 sudo   x86_64 0:1.9.17-16.p2.3.hum1 public-hummingbird-x86_64-rpms   5.1 MiB

Transaction Summary:
 Removing:           1 package

After this operation, 5 MiB will be freed (install 0 B, remove 5 MiB).
Operation aborted by the user.
Resolved 221 runtime and build packages on the pinned base
```

The coexistence build command was:

```text
podman build -t meja:sudo-rs-test -f /tmp/sudors-coexist/Containerfile /tmp/sudors-coexist
```

It completed with:

```text
verified 223 contract packages and the DEsk session files
```

The functional test command was:

```text
podman run --rm -v /tmp/u6-sudors-functional.sh:/u6-tests.sh:ro,Z meja:sudo-rs-test bash /u6-tests.sh
```

Key results:

- Stock state: rpm -q shows sudo-1.9.17-16.p2.3.hum1.x86_64 and sudo-rs-0.2.15-1.hum1.bfin.x86_64. sudo --version prints Sudo version 1.9.17p2. sudo-rs --version prints sudo-rs 0.2.15. rpm -ql sudo-rs lists only /usr/bin/sudo-rs, /usr/bin/visudo-rs, and /usr/bin/su-rs, plus docs.
- Swap simulation: after mv /usr/bin/sudo /usr/bin/sudo.gnu and ln -s sudo-rs /usr/bin/sudo, sudo --version prints sudo-rs 0.2.15 and /usr/bin/sudo.gnu --version prints Sudo version 1.9.17p2.
- Wheel gate: before usermod -aG wheel testuser, sudo -u nobody id printed "sudo: I'm sorry testuser. I'm afraid I can't do that" and exited 1. After adding testuser to wheel, it printed uid=65534(nobody) and exited 0. sudo -i id printed uid=0(root) and exited 0.
- sudo -l printed the expected rule: "User testuser may run the following commands on <host>:" followed by "(ALL) ALL". It did not list the Defaults lines.
- sudo -k then sudo -v with a wrong password printed two prompts, then "sudo: Authentication failed, try again." and "sudo: Authentication required but not attempted", and exited 1. With the right password it exited 0 with no output.
- The /etc/sudoers.d test added /etc/sudoers.d/90-u6-test with "dropinuser ALL=(root) NOPASSWD: /usr/bin/echo U6_SUDOERS_D_OK". The command printed U6_SUDOERS_D_OK and exited 0. After removing the file, the command printed "sudo: I'm sorry dropinuser. I'm afraid I can't do that" and exited 1.
- The deliberately broken /etc/sudoers test appended or prepended "this is not valid sudoers syntax !!!". Both GNU sudo and sudo-rs printed the parse error and still ran the wheel user's command with rc=0. visudo -c reported rc=1. The broken file did not fail closed. The corrupt wheel rule variant denied the command. A separate drop-in control that commented out the includedir denied the command, confirming the include path was the difference.
- The PAM wrong-password test with sudo -u printed the same two lines and exited 1. The right password ran the command and exited 0.
- The pam_exec marker test showed sudo -i uses /etc/pam.d/sudo-i, while sudo -v and sudo -u use /etc/pam.d/sudo. The marker logs were LOG_sudo=yes, LOG_sudo_i=no for sudo -v; LOG_sudo=no, LOG_sudo_i=yes for sudo -i; and LOG_sudo=yes, LOG_sudo_i=no for sudo -u. This matches GNU sudo and confirms the Hummingbird sudo-rs package enables pam-login.

### What a container cannot prove

The container has no systemd boot, no login seat, no display, no GDM or greetd session, and no real firstboot. It cannot prove that the image boots with the swap, that first-user setup creates a working wheel user, that a real login manager selects the right PAM service, that a real seat or TTY behaves the same, that console root recovery works, or that the package transaction and rollback work. The root account in the image is locked, so the container's root shell is not a proxy for a real console login. The container also cannot prove the stock package's DNF dependency resolution because the coexistence image keeps GNU sudo installed. The swap build failure is the only evidence of that resolution; it is exact but not a full VM boot test.

### Recommendation

Do not add sudo = "sudo-rs" to packages/meja.toml now. Stay on GNU sudo. The stock package is a coexistence package, not a drop-in. The swap should wait for U8 and for a replacement package that removes the Requires: sudo dependency, provides /usr/bin/sudo, and decides on sudoedit and visudo. The [swap] helper must add the replacement, and the build must handle the protected sudo package. Add a visudo -c check to the build or firstboot if sudo is kept or replaced, because both sudo binaries printed a syntax error and still ran a valid command in this test. The risk accepted after those fixes and a real login-stack test is a behavioral regression in unused sudoers features plus a PAM or session edge case. The risk not accepted is shipping the stock coexistence package or a manifest-only swap.

### Rollback

1. If sudo still works, run dnf reinstall sudo, then optionally dnf remove sudo-rs. Verify sudo --version reports GNU sudo.
2. If sudo is missing or broken, use a root console or rescue shell. Restore /etc/sudoers from a backup or run dnf reinstall sudo to restore the package default. Do not use sudo to recover from a sudo failure.
3. If /etc/sudoers is rejected, fix the file or restore the package default. The image's root account is locked, so use the rescue ISO, the boot loader's emergency or debug shell with a root password, or the previous image. The container can restore the file because it runs as root, but that does not prove console authentication.
4. Keep a known-good image tag or deployment and the previous package transaction. The known-good image for this spike is localhost/meja:test with ID 9bb79e15355c.

### Deviations from the plan

The stock swap build did not produce a tagged image because the utah RPM requires sudo. The tagged meja:sudo-rs-test image is a coexistence image built with the stock package and no swap entry, used only to run the sudo-rs binary. The functional tests used a test-only container symlink for /usr/bin/sudo. The stock [swap] resolve confirmed that the manifest-only swap would not install the replacement. The repo manifests, the Containerfile, and the meja:test image were not modified. The build logs are in build/logs/.

## 24. U8a: greetd, agreety, and gtkgreet packages

Date: 2026-12-06 (UTC). Scope: build three Meja RPMs from upstream source and prove they install and run. The unit does not change packages/meja.toml, does not enable greetd, and does not remove GDM. U8b owns the login switch. The manifest check still reports 222 contract packages and 0 unavailable.

### Sources and build environment

- greetd 0.10.3 comes from https://git.sr.ht/~kennylevinsen/greetd/archive/0.10.3.tar.gz. Its SHA-256 is ee5cb70e0add4ca9c9fe57e47581ab0002d44c07743fb5492469f3b570db640b.
- agreety 0.10.3 uses the same greetd source tarball. agreety is a Rust workspace member of the greetd repository, not a separate upstream release. Its source SHA-256 is the greetd tarball SHA-256.
- gtkgreet 0.8 comes from https://git.sr.ht/~kennylevinsen/gtkgreet/archive/0.8.tar.gz. Its SHA-256 is e5c70219da191a60e2e009412603e05c36cee15bbbf7657dbbeaa1d21a692873.
- The build container is meja-build-net, the deps image with network access. The plain meja-build container is the Hummingbird os-minimal image and does not have the build-time devel packages. A harmless fetch from the build container returned HTTP/2 200 for https://github.com.
- The build container lacked rust, cargo, and json-c-devel. They were installed with dnf: rust 1.100.1-1.hum1, cargo 1.100.1-1.hum1, and json-c-devel 0.18-9.1.hum1. gtk3-devel was already installed at 3.24.52-2.fc44. The install log is build/logs/u8a-deps-install.log.
- The unit brief described greetd and agreety as C and GLib programs. Upstream greetd 0.10.3 is a Rust workspace. The specs follow the existing RPM conventions and build the Rust workspace with cargo and a vendored crate tree.

### Build

The build ran under tmux session u8a-build with:

    podman exec meja-build-net bash -lc 'cd /work/meja && packaging/build.sh --only greetd --only agreety --only gtkgreet'

The script log is build/logs/u8a-build.log. The rpmbuild log is build/logs/build.log. The build fetched and verified both tarballs, built the Rust workspace with vendored crates offline, and built gtkgreet with Meson. The specs set %global _build_id_links none so the build-id symlinks are not packaged.

Result: all three RPMs built and the repo was refreshed with createrepo_c. The repo has 7 RPMs: the four font RPMs and the three new ones. The Name-Evolution-Version-Release-Architecture values are:

- greetd-0.10.3-100.hum1.x86_64
- agreety-0.10.3-100.hum1.x86_64
- gtkgreet-0.8-100.hum1.x86_64

The RPM sizes are 362249, 249037, and 33186 bytes respectively. Their SHA-256 values are fd66909b0635cc51417252a65ef106cf16e8818168a766295dbbc6059a069256, 944059796f150583b7ac21383b2cf8e91b758fb572b22ef58a2c78278b25bd69, and 96c767e03b2edbfc9b24a3c471916f7dca75fc6cef5590c8940f1ed8bb669f99.

Two build fixes were needed. The first gtkgreet build failed because the package installed translation files that were not listed in %files. The spec now lists /usr/share/locale/*/LC_MESSAGES/gtkgreet.mo. The first full build also included /usr/lib/.build-id symlinks in all three packages. The specs now set %global _build_id_links none. The final build has no build-id files in any of the three packages. The full command output and the first failure are in build/logs/u8a-build.log and build/logs/build.log.

### Install test

The install test used a throwaway container from meja:test with /repo mounted read-only and --network=none. A temporary meja-local repo file pointed at /repo. The exact install summary was:

    Package   Arch   Version           Repository      Size
    Installing:
     agreety  x86_64 0:0.10.3-100.hum1 meja-local 537.6 KiB
     greetd   x86_64 0:0.10.3-100.hum1 meja-local 813.2 KiB
     gtkgreet x86_64 0:0.8-100.hum1    meja-local  69.0 KiB

    Transaction Summary:
    Installing:         3 packages

    Total size of inbound packages is 629 KiB. Need to download 629 KiB.
    After this operation, 1 MiB extra will be used (install 1 MiB, remove 0 B).
    ...
    Complete!
    INSTALL_RC=0

The after-install NEVRAs are the same three listed above. The full log is build/logs/u8a-install.log. The packages do not require anything outside the Hummingbird base. gtkgreet requires GTK3 and json-c, both present in meja:test.

### Command results

The container outputs were:

    $ greetd --help
    Usage: greetd [options]

    Options:
        -h, --help          print this help menu
        -s, --socket-path SOCKET_PATH
                            socket path to use
        -c, --config CONFIG_FILE
                            config file to use
            --vt VT         use the specified vt
        -w, --session-worker FD
                            start a session worker (internal)

    For more details, see greetd(1).
    GREETD_HELP_RC=0

    $ greetd --version
    could not parse arguments: Unrecognized option: 'version'
    GREETD_VERSION_RC=1

    $ agreety --help
    Usage: agreety [options]

    Options:
        -h, --help          print this help menu
        -c, --cmd COMMAND   command to run
        -f, --max-failures FAILURES
                            maximum number of accepted failures
    AGREETTY_HELP_RC=0

    $ gtkgreet --help
    Usage:
      gtkgreet [OPTION…] - GTK-based greeter for greetd

    Help Options:
      -h, --help               Show help options
      --help-all               Show all help options
      --help-gtk               Show GTK+ Options

    Application Options:
      -c, --command=sway       Command to run
      -b, --background         Background image to use
      -s, --style              CSS style to use
      --display=DISPLAY        X display to use
    GTKGREET_HELP_RC=0

    $ gtkgreet
    option parsing failed: Cannot open display:
    GTKGREET_NORC=1

The greetd config run used this tiny valid config:

    [terminal]
    vt = 99

    [default_session]
    command = "/bin/true"
    user = "root"

The command was `timeout 5 greetd --config /tmp/u8a-greetd.toml --socket-path /tmp/u8a-greetd.sock`. It exited immediately with rc=0 and:

    error: PAM 'greetd' service missing

The config was accepted, but the package does not install a PAM service file. That is a U8b item. No session was started and no process was left running. The timeout was a guard, not the exit path.

gtkgreet needs a display and a seat. The no-argument run failed at the display check with `Cannot open display: ` and exit 1. It did not fail on a missing library. ldd resolves libgtk-3.so.0 and libjson-c.so.5 from the image. The build needed gtk3-devel and json-c-devel. The build disabled layer-shell and man pages because DEsk has no layer shell and the unit does not need man pages. gtkgreet does not need gnutls.

The login manager state in the test container was:

    $ systemctl is-enabled gdm
    enabled
    $ systemctl is-enabled greetd
    disabled

The login switch is NOT done. GDM is still enabled. greetd is not enabled. The manifest is unchanged. gdm is not removed. There is no desk.desktop session entry and no greetd configuration installed beyond the package default. U8b still owns the switch.

### Image and headless results

`podman build -t meja:test .` completed successfully. The image ID is 9bb79e15355c0baa7ee78cf62155578e53a3d13a4d8fabada3845b3abbd050fe, the same as before the unit. The install step printed `verified 222 contract packages and the DEsk session files`. The manifest check printed `validated 222 contract packages` and `documented as unavailable: 0`.

`./scripts/test-headless.sh` passed with 5 host checks and 4 scenarios, 0 failures, and `OVERALL: PASS`. The checks cover the 222-package contract, image verification, boot, Xwayland input, clipboard, idle lock, and session autostart. The pixman limits from docs/headless-testing.md still apply. ScreenCast is not claimed.

The Meja packages OCI was not rebuilt. The three RPMs are in repo/, which is the build output and the source for the OCI. Rebuilding the OCI would change the image input without a manifest or Containerfile update, and the task says not to change the image inputs. The Containerfile label still lists the old package set. U8b should update the manifest and the Containerfile label when it enables greetd.

### Deviations from the plan

The unit brief described greetd as a small C program and agreety as a small GLib/C program. Upstream greetd 0.10.3 is Rust, and agreety is a workspace member of the same repository. The specs build the current upstream source rather than an older C snapshot. The build container is meja-build-net, not the plain meja-build container, because it has the build-time devel packages and network. The packages OCI was not rebuilt. No manifest, matrix, Containerfile, or committed image input was changed. The only changed files are the three specs, packaging/build.sh, and docs/buildlog.md.

## 25. U8b: greetd in the image and the PAM gap

Date: 2026-12-06 (UTC). Scope: put greetd, agreety, and gtkgreet into the Meja image, add the missing `/etc/pam.d/greetd` service, rebuild the Meja packages OCI, and verify the image headless. The unit does not enable greetd and does not remove GDM. The login switch is U8c and still needs a GL/DRM host.

### Manifest change

`packages/meja.toml` now lists the three packages in `[services]`, with one comment each because they are login and session components. The two contract checks both report 225 contract packages and 0 documented unavailable:

    $ python3 scripts/verify-rpm-contract.py --check packages/base.toml packages/meja.toml
    validated 225 contract packages
    documented as unavailable: 0

    $ python3 scripts/install-packages.py --check packages/base.toml packages/meja.toml
    validated 225 contract packages
    documented as unavailable: 0
    install repositories: meja-local, utah-packages, public-hummingbird-x86_64-rpms

The installed NEVRAs are:

- greetd-0.10.3-100.hum1.x86_64
- agreety-0.10.3-100.hum1.x86_64
- gtkgreet-0.8-100.hum1.x86_64

### PAM file and provenance

Upstream greetd 0.10.3 does not ship a PAM service file. Its source tarball has the PAM Rust modules, the systemd unit, and the default config, but no `/etc/pam.d/greetd`. A greetd config check therefore stops with `error: PAM 'greetd' service missing`. The upstream source or release tarball has no PAM file to copy, so the greetd spec now writes the standard Debian greetd PAM stack during `%install` and lists the file as `%config(noreplace)` in `%files`. The exact contents are:

    auth required pam_securetty.so
    auth substack system-auth
    auth include postlogin
    account required pam_nologin.so
    account include system-auth
    password include system-auth
    session optional pam_keyinit.so revoke
    session required pam_limits.so
    session include system-auth

The spec change is in `packaging/greetd.spec`. Rebuilding greetd with `packaging/build.sh --only greetd` produces a new RPM that contains `/etc/pam.d/greetd`. The build log is `build/logs/u8b-greetd-build.log` and the shared rpmbuild log is `build/logs/build.log`.

### Meja packages OCI

The U8a work left `repo/` with 7 RPMs: the four font RPMs and the three new login RPMs. The older Meja-built runtime and devel RPMs were still present in `build/rpmbuild/RPMS/` but not in `repo/`. Rebuilding the OCI from a 7-RPM `repo/` would have dropped desk, libseat, wlroots0.18, and the other Meja-built packages that the image needs. The 11 missing runtime and devel RPMs were restored from `build/rpmbuild/RPMS/` into `repo/`, the repository metadata was refreshed with `createrepo_c`, and `repo/` then contained 18 RPMs. That set matches the 15 packages in the previous OCI plus the three new login packages.

The OCI was rebuilt with:

    podman build -t meja-packages:latest -f packaging/meja-packages.Containerfile .

The new OCI image ID is `88243b55fc931574e8e495a9300c135877bb2ffaa6930a32d3679ca52ab1fc30`. It contains 18 RPMs, including greetd, agreety, and gtkgreet. The `org.meja.packages` label now lists all 18 packages. The build log is `build/logs/u8b-oci-build.log`.

### Image build

    podman build -t meja:test .

The build completed with image ID `f84ed7707bbd4ead70ff1b7960c0e98d274ce0992de16dcf569518f8c0db3b97`. The install step printed:

    verified 225 contract packages and the DEsk session files

The image contains the three new NEVRAs and GDM. `gdm` is still installed and enabled. `greetd` is installed but disabled. The build log is `build/logs/u8b-image-build.log`.

### Headless suite

The suite had a hardcoded 222-package expectation. It was updated to 225 in the header and the three grep patterns in `scripts/test-headless.sh`. The suite was then rerun:

    ./scripts/test-headless.sh

Result: 5 host checks passed, 0 failed; 4 scenarios passed, 0 failed; `OVERALL: PASS`; exit 0. The checks cover the 225-package contract, image verification, boot, Xwayland input, clipboard, idle lock, and session autostart. The pixman limits from `docs/headless-testing.md` still apply. ScreenCast is not claimed.

### Install test

A throwaway container from the new image ran with `--network=none` and `repo/` mounted read-only. The three packages were removed from the throwaway container and reinstalled from the local meja-local repository. The install output was:

    Installing:
     agreety  x86_64 0:0.10.3-100.hum1 meja-local 537.6 KiB
     greetd   x86_64 0:0.10.3-100.hum1 meja-local 813.5 KiB
     gtkgreet x86_64 0:0.8-100.hum1    meja-local  69.0 KiB

The after-install NEVRAs are the same three. The RPM contains `/etc/pam.d/greetd`. A greetd config check with the tiny U8b config (`vt = 99`, default session `/bin/true`, user root) produced:

    error: unable to start greeter: terminal: unable to open: ENOENT: No such file or directoryterminal: unable to open: ENOENT: No such file or directory

    error: unable to reset VT: terminal: unable to open: ENOENT: No such file or directory
    GREETD_CHECK_RC=0
    PAM_ERROR_ABSENT

The `PAM 'greetd' service missing` error is gone. The remaining terminal error is the expected container limitation: the throwaway container has no VT or terminal device, so greetd cannot open a terminal and no session starts. The check ran under `timeout 5` and did not enable greetd, start a display manager, or start a session. The full log is `build/logs/u8b-install-test.log`.

### Login state

The new image state is:

    $ rpm -q greetd agreety gtkgreet gdm
    greetd-0.10.3-100.hum1.x86_64
    agreety-0.10.3-100.hum1.x86_64
    gtkgreet-0.8-100.hum1.x86_64
    gdm-51.0-2.hum1.bfin.x86_64

    $ systemctl is-enabled gdm
    enabled

    $ systemctl is-enabled greetd
    disabled

The login switch is NOT done. GDM is still enabled and installed. greetd is not enabled. The manifest still includes GDM and does not remove it. U8c owns the switch and needs a GL/DRM host.

### Deviations and notes

The headless suite was updated from 222 to 225 because the manifest changed. That is a test-harness update, not a runtime change. The local `repo/` had been trimmed to the U8a RPMs, so the 11 missing Meja-built runtime and devel RPMs were restored from `build/rpmbuild/RPMS/` before the OCI refresh. The rebuilt OCI therefore has the same 15 previous packages plus the three new ones. No upstream PAM file was available, so the spec uses the standard Debian greetd stack, which is the standard stack for this package. The install check ran greetd under `timeout 5` only to exercise its startup PAM validation; it did not start a session and did not enable the service. No GL/DRM host was available, so no login flow or ScreenCast test was run.

## 26. U9: Flatpak VMM pilot spike

Date: 2026-12-06. Scope: a design spike and throwaway-container checks. It did not modify `packages/meja.toml`, did not change the `meja:test` image, and did not install anything into the main image. The design note is `docs/spikes/vmm-flatpak-pilot.md`. The raw commands and outputs are `build/logs/u9-flatpak-vmm-research.log`, `build/logs/u9-flatpak-vmm-base.log`, and `build/logs/u9-flatpak-vmm-availability.log`.

### App research

The Flathub search API and the app manifests were used. No remote was configured and no app was installed. The image has Flatpak 1.19.0 and no remotes or apps. Two candidates were compared.

| Item | virt-manager | GNOME Boxes |
| --- | --- | --- |
| App ID | `org.virt_manager.virt-manager` | `org.gnome.Boxes` |
| Runtime | `org.freedesktop.Platform/x86_64/25.08` | `org.gnome.Platform/x86_64/50` |
| Manifest source | virt-manager 5.1.0, libvirt 12.10.0 | GNOME Boxes 50.0, QEMU 7.2.0, libvirt 11.7.0 |
| Libvirt | Bundles libvirt client libraries and libvirt-glib. Uses the host libvirtd for the system instance. | Bundles libvirt 11.7.0 and libvirt-glib. Uses the host libvirtd for a system-style instance, or its bundled QEMU and libvirt for a session-style setup. |
| QEMU | Does not bundle QEMU. The host libvirtd runs host QEMU for the system instance. | Bundles QEMU 7.2.0 with KVM, SPICE, and USB redirection. Can run QEMU inside the sandbox for a session-style setup. |
| Host commands | Host `libvirtd`, host QEMU, and possibly host `virtiofsd` for shared directories. No host `virsh` or `virt-install` requirement. | Host `libvirtd` for the system-style instance. The bundled QEMU can run inside the sandbox for the session-style path. Needs host `/dev/kvm` and host disk paths. |
| Permission style | Explicit libvirt socket directories, common folders, SSH files, standard display and audio sockets, and a few D-Bus talks. | `--filesystem=host`, `--device=all`, dconf files, GNOME D-Bus talks, a system-timedate talk, and the usual display and audio sockets. |

Recommendation: `org.virt_manager.virt-manager` for the pilot. It is libvirt-native, its README documents the host split for the system and user instances, and its manifest uses explicit socket permissions instead of a whole-host filesystem grant. The runner-up is `org.gnome.Boxes`. It is easier for guided VM creation and bundles QEMU, but its published `--filesystem=host` permission is too broad for a minimal image, and its GNOME-specific integrations are a poorer fit for DEsk. The pilot should use the libvirt system instance, not the unprivileged user session. The system instance uses the host `libvirtd` and host QEMU. The user session requires the separate `org.virt_manager.virt_manager.Extension.Qemu` Flatpak and has a documented virtiofsd limitation.

What would change the recommendation: the virt-manager system instance cannot authenticate or reach `/run/libvirt/libvirt-sock` in the sandbox and the only workaround is an unacceptable broad host bridge; the pilot's primary use case becomes guided ISO installation and virt-manager proves too slow; Boxes is repackaged without `--filesystem=host`; the virt-manager Flathub build is unavailable or broken; or a future app or host helper provides a cleaner integration.

### Permissions and host commands

The virt-manager manifest finish arguments are: `--device=all`; `--filesystem=xdg-documents`, `xdg-download`, `xdg-music`, `xdg-pictures`, `xdg-public-share`, and `xdg-videos`; `--filesystem=/run/libvirt`; `--filesystem=xdg-run/libvirt`; `--filesystem=~/.ssh`; `--socket=ssh-auth`; `--env=PATH=/app/bin:/usr/bin:/app/lib/extensions/bin`; `--own-name=org.virt-manager.virt-manager`; `--share=ipc`; `--share=network`; `--socket=fallback-x11`; `--socket=pulseaudio`; `--socket=wayland`; `--talk-name=org.freedesktop.secrets`; and `--talk-name=org.kde.StatusNotifierWatcher`.

The manifest does not include `--socket=system-bus`, `--talk-name=org.libvirt`, `--filesystem=host`, or a `flatpak-spawn` wrapper. The app is expected to use the local libvirt Unix socket, not a system D-Bus name, and not a host command bridge. The `/run/libvirt` permission is the system libvirtd socket directory. The `xdg-run/libvirt` permission is the session socket directory. The README says a remote libvirt connection needs nothing else, a system instance needs `libvirtd` on the host, and a user instance needs the QEMU extension. It also says virtiofsd directory passthrough is not supported with unprivileged user session connections. The pilot should use the system instance.

The app can connect to the local libvirtd Unix socket, define and start domains, read ISOs and media from the exposed common folders, and use the guest console and audio. It cannot run host `/usr/bin/qemu-system-x86_64`, host `virsh`, or host `virt-install` directly. The host `libvirtd` runs QEMU for the system instance. The sandbox's `--device=all` exposes devices but does not replace the host daemon or host QEMU. The manifest does not expose `/var/lib/libvirt/images` or arbitrary host paths. The default libvirt image pool is managed by libvirtd. A custom pool or an ISO outside the exposed folders needs a narrow `flatpak override`. The app does not require host `virt-install`; the host `libvirt-client` package provides `virsh` for host-side inspection.

The Boxes manifest uses `--device=all`, `--filesystem=host`, `--filesystem=xdg-run/dconf`, `--filesystem=~/.config/dconf:ro`, `--system-talk-name=org.freedesktop.timedate1`, `--talk-name=org.gnome.ControlCenter`, `--talk-name=org.gnome.Settings`, `--talk-name=ca.desrt.dconf`, and the usual display, audio, IPC, and network shares. It bundles QEMU 7.2.0 and libvirt 11.7.0. Its host-command split is less documented. That is a second reason to prefer virt-manager for the pilot.

### Host-package availability check

The base image is `localhost/meja:test` with ID `f84ed7707bbd4ead70ff1b7960c0e98d274ce0992de16dcf569518f8c0db3b97`. The checks ran in a throwaway `podman run --rm` container. The exact Flatpak and package state was:

```text
== flatpak version
Flatpak 1.19.0
== remotes

== apps
== VM packages installed?
package qemu-kvm is not installed
package qemu-guest-agent is not installed
package libvirt-client is not installed
package libvirt-daemon-kvm is not installed
package libvirt-daemon-config-network is not installed
package virtiofsd is not installed
package waypipe is not installed
package spice-vdagent is not installed
package open-vm-tools is not installed
package hyperv-daemons is not installed
== /dev/kvm in container
ls: cannot access '/dev/kvm': No such file or directory
```

The image does have some QEMU core and display device packages as dependencies. A broader check showed `qemu-common`, `qemu-device-display-virtio-gpu`, `qemu-system-x86-core`, `qemu-kvm-core`, and `qemu-device-display-virtio-vga`. It also has `/usr/sbin/qemu-system-x86_64` and a `/usr/sbin/qemu-kvm` symlink provided by `qemu-system-x86-core`. It does not have `qemu-img`, `libvirtd`, `virtqemud`, `virt-install`, `virsh`, or `virtiofsd`. The exact P2 and P3 package names are not installed. The QEMU binaries are not a substitute for the libvirt host daemon, the guest agent, or Virtiofsd.

The utah-packages repository is at `file:///etc/utah-packages` and is disabled in the image. Enabling it only for the read-only query showed all ten P2 and P3 packages available:

```text
hyperv-daemons	7.3.1-1.hum1.bfin	x86_64
libvirt-client	12.9.0-3.hum1.bfin	x86_64
libvirt-daemon-config-network	12.9.0-3.hum1.bfin	x86_64
libvirt-daemon-kvm	12.9.0-3.hum1.bfin	x86_64
open-vm-tools	13.1.0-1.hum1.bfin	x86_64
qemu-guest-agent	11.1.3-3.hum1.bfin	x86_64
qemu-kvm	11.1.3-3.hum1.bfin	x86_64
spice-vdagent	0.23.0-3.hum1.bfin	x86_64
virtiofsd	1.14.0-1.hum1.bfin	x86_64
waypipe	0.11.3-1.hum1.bfin	x86_64
```

Two additional availability facts matter. `qemu-img` is available as `11.1.3-3.hum1.bfin` but is not installed and is not in the P2 list. The pilot should check whether libvirt needs it for image operations and, if so, add it as a pilot-only host helper with a decision. `virt-install` and a host `virt-manager` package are not available in utah-packages. `libvirt-client` provides `virsh` for host-side inspection. The Flatpak app is the intended VMM UI.

No install was performed. The container query did not change the image. No libvirt daemon was enabled and no VM was started. The host build machine also has no `/dev/kvm`, so the pilot needs a separate host with KVM. The pilot is not started.

### Recommendation

Do not add the P2 host stack to the Meja manifest or the `meja:test` image now. The pilot is not started. The app choice and permission set are confirmed enough for a disposable test host. The next step is to add the P2 stack to that test host, not to the image. This follows the rule to add P2 after the app is chosen and the permissions are confirmed. Both conditions are met for virt-manager. If the pilot shows a different app or a different permission need, stop and revise before adding packages.

The P2 stack remains the minimum: `qemu-kvm`, `qemu-guest-agent`, `libvirt-client`, `libvirt-daemon-kvm`, `libvirt-daemon-config-network`, and `virtiofsd`. The P3 stack stays deferred: `waypipe`, `spice-vdagent`, `open-vm-tools`, and `hyperv-daemons`. If the pilot needs P3 for clipboard or file transfer, record the gap and make a separate decision. The pilot can use a guest-side SPICE agent or a shared directory without adding P3. The remote and runtime policy also remain a separate workstream. The image has no Flathub remote and no apps; the pilot needs Flathub on the test host unless the project later decides to preinstall the app.

### Deviations and blockers

The Flathub app detail endpoint returned 404 for both app IDs, so the research used the Flathub search API and the manifests in the Flathub GitHub repositories. The app manifests were read from the `master` branches on 2026-12-06. The Flathub install counts are a snapshot and change over time. The build machine has no `/dev/kvm` and this container does not expose it, so the KVM and VM execution tests are blocked until a KVM host is available. No blocker prevents the app and permission research. The pilot itself is not started and no host stack was added.

## 27. U8c: Greetd login switch

Date: 2026-12-06. Scope: build a minimal Wayland compositor for gtkgreet, change the greetd config and greeter account, rebuild the Meja packages OCI and the image, switch the display-manager alias, and verify everything that is verifiable without a seat. The environment has no seat and no usable DRM. No greeter was rendered and no login was attempted. The real login test is still owed on a GL/DRM host.

### Compositor dependency discovery

gtkgreet is a GTK3 client. Its documentation says it is to be run under cage or a similar Wayland compositor. The image had no cage, sway, or weston. The Meja packages and the Hummingbird repo did not provide one. A greeter that starts a session but has no compositor cannot draw a login screen.

Cage 0.2.0 is the newest release whose Meson build requires wlroots-0.18. Cage 0.2.1 requires wlroots-0.19. The 0.3.x releases require wlroots-0.20. The Meja image builds wlroots 0.18.3 for DEsk. A newer cage would require a different wlroots soname and would conflict with the desktop. The build uses cage 0.2.0. The exact source URL and SHA-256 are recorded in `packaging/build.sh` and `packaging/cage.spec`.

### Cage build

The build uses the existing `meja-build` container and the existing `packaging/build.sh` pattern. The source is the upstream GitHub release tarball:

- URL: `https://github.com/cage-kiosk/cage/releases/download/v0.2.0/cage-0.2.0.tar.gz`
- SHA-256: `557c194d18af7202a9ec2e8be6dd7129f6c16d0f4528f4079ba26ccd57b6ef88`
- RPM: `cage-0.2.0-100.hum1.x86_64.rpm`
- Build log: `build/logs/u8c-cage-build.log`

The RPM builds against `wlroots0.18-devel` and the Meja libseat stack. `rpm -qpR` on the built RPM lists `libwlroots-0.18.so()(64bit)`, and `ldd /usr/bin/cage` in the image resolves `libwlroots-0.18.so` (not a 0.19 or 0.20 soname), plus `libwayland-server.so.0` and `libseat.so.1`. A smoke test in the build container ran `cage -v` and exited 0 with `Cage version 0.2.0`. The `u8c-cage-build.log` tail is only the final steps and does not contain a link line, so the linkage is evidenced by the RPM requirements and the image `ldd`, not by that log. No greeter was run in the build container.

### Greetd config and greeter account

`packaging/greetd.spec` no longer installs the upstream stock config. It writes `/etc/greetd/config.toml` with:

```toml
[terminal]
vt = 1

[default_session]
command = "cage gtkgreet --command desk-session"
user = "greeter"
```

The explicit `--command desk-session` is required because gtkgreet's default session command is `sway`, which is not installed. The PAM service from U8b is unchanged. The `%post` scriptlet creates the account idempotently:

- If `greeter` does not exist, `useradd --system --create-home --home-dir /var/lib/greeter --shell /usr/sbin/nologin greeter`.
- If it exists, the script ensures `/var/lib/greeter` exists and is owned by `greeter`.
- It adds `greeter` to `video` and `render` when those groups exist.

The image build ran this scriptlet. The account state is:

```text
$ getent passwd greeter
greeter:x:973:972::/var/lib/greeter:/usr/sbin/nologin
$ id greeter
uid=973(greeter) gid=972(greeter) groups=972(greeter),39(video),105(render)
$ ls -ld /var/lib/greeter
drwx------ 2 greeter greeter 4096 Dec  6 04:50 /var/lib/greeter
```

A throwaway container also installed the new greetd RPM directly and produced the same account and config, which isolates the RPM scriptlet from the image build.

### Image and OCI

The Meja packages OCI was rebuilt with the new cage RPM and the rebuilt greetd RPM. The OCI label now lists cage. The OCI ID is:

`ac9f1de182b9eedf2b5d2b619aba2b6379dc077ed77a2867a1a23e8c0721e002`

It contains 19 RPMs, including `cage-0.2.0-100.hum1.x86_64.rpm` and `greetd-0.10.3-100.hum1.x86_64.rpm`.

The image was rebuilt from the updated Containerfile and OCI. The image ID is:

`ba5972796c1a179ee77cd3e21eea719bd63a3c0c2ea5d6e61722b4c84d980794`

The image reports 226 contract packages and 0 unavailable. The build log records `verified 226 contract packages and the DEsk session files`.

### Switch

The Containerfile now disables gdm before enabling greetd:

```text
systemctl disable gdm.service
systemctl enable greetd.service
systemctl enable NetworkManager.service cups.service bluetooth.service
test "$(readlink -f /etc/systemd/system/display-manager.service)" = "/usr/lib/systemd/system/greetd.service"
```

The build's step 17 creates `/etc/systemd/system/display-manager.service` as a symlink to the greetd unit and passes the test. GDM stays installed. The switch is a build-time change, not a runtime change in a running desktop.

### Verification

The checks below were run on `meja:test` ID `ba5972796c1a179ee77cd3e21eea719bd63a3c0c2ea5d6e61722b4c84d980794` and on the host manifests. The raw log is `build/logs/u8c-verify-image.log`.

1. Contract count and unavailable packages:

```text
$ python3 scripts/verify-rpm-contract.py --check packages/base.toml packages/meja.toml
validated 226 contract packages
documented as unavailable: 0
$ python3 scripts/install-packages.py --check packages/base.toml packages/meja.toml
validated 226 contract packages
documented as unavailable: 0
```

2. Image verifier:

```text
$ podman run --rm --network=none localhost/meja:test \
    /usr/local/libexec/meja-verify-rpm-contract /usr/share/meja/base.toml /usr/share/meja/meja.toml
verified 226 contract packages and the DEsk session files
```

3. Greeter account and groups: see the account output above. The account is a system account with `/usr/sbin/nologin`, home `/var/lib/greeter`, and the `video` and `render` groups.

4. Packages:

```text
$ rpm -q cage gtkgreet greetd agreety gdm
cage-0.2.0-100.hum1.x86_64
gtkgreet-0.8-100.hum1.x86_64
greetd-0.10.3-100.hum1.x86_64
agreety-0.10.3-100.hum1.x86_64
gdm-51.0-2.hum1.bfin.x86_64
```

5. Login manager state:

```text
$ systemctl is-enabled gdm.service greetd.service display-manager.service
disabled
enabled
alias
$ readlink -f /etc/systemd/system/display-manager.service
/usr/lib/systemd/system/greetd.service
```

`display-manager.service` reports `alias` because it is an alias. The `readlink -f` result is the authoritative check.

6. greetd config check:

```text
$ timeout 5 greetd --config /etc/greetd/config.toml
error: unable to start greeter: terminal: unable to open: ENOENT: No such file or directory
error: unable to reset VT: terminal: unable to open: ENOENT: No such file or directory
terminal: unable to open: ENOENT: No such file or directory
```

The old `configured default session user 'greeter' not found` error is gone. The remaining failure is the expected missing terminal in a container with no VT. No session started and no greeter rendered. The check ran under `timeout 5` and did not enable a service or start a session.

7. Headless suite:

```text
Host checks: 5 passed, 0 failed
Scenarios:   4 passed, 0 failed
OVERALL: PASS
```

The suite covers the 226-package contract, the image verifier, boot, Xwayland input, clipboard, screenshot, idle lock, and session autostart. The boot scenario passed all 8 checks, including the first frame and the 1280x800 screenshot. The raw log is `build/logs/u8c-headless.log`. The pixman limits still apply. ScreenCast is not claimed. A real seat, keyboard, and mouse are not exercised.

### What is not proven

No seat, no DRM, and no GL renderer were available. The greeter did not render and no login was attempted. The headless suite runs DEsk under pixman, not under cage and gtkgreet. The config check proves that greetd parses the new config and finds the greeter account, not that the greeter draws or that a session starts. The login test is still owed on a GL/DRM host. The test should boot the image, confirm the greeter renders, log in, confirm the DEsk session starts, and test windows, clipboard, screenshot, idle lock, and the agreety fallback on a spare VT.

### Rollback

1. Put GDM back as the display manager:

```text
systemctl disable greetd.service
systemctl enable gdm.service
```

2. Restore the greetd configuration if you changed it at runtime. The image build wrote the new config and kept no backup, so do not assume `/etc/greetd/config.toml.bak` exists. To return to the stock upstream config, reinstall the greetd RPM with `dnf reinstall greetd`, which restores the packaged config, or place the stock `config.toml` back by hand.

3. Reboot.

GDM stays installed, so rollback is two systemctl commands, a config restore if you changed the config, and a reboot. If the greeter never appears and there is no working session, switch to a console VT, log in as a sudo-capable user or from a rescue medium, and repeat step 1. The root account is locked, so a rescue medium or a sudo-capable user is required for console recovery.

### Deviations and notes

- The task's file list named `packaging/meja-packages.Containerfile` for the label change and did not name the main `Containerfile`. The main Containerfile had to change to perform the image switch and to fail the build if the alias points at GDM. It is committed with the switch.
- The headless suite had a hardcoded 225-package expectation. It was updated to 226 because the manifest changed. That is a test-harness update, not a runtime change.
- The Meja snapshot refresh adds cage and grows from 1187 to 1188 names. The Utah TSV is unchanged because cage is not a Utah contract row. `python3 scripts/utah-parity.py --check` and `./scripts/test-utah-parity.sh` pass with 444 contract rows, 382 runtime rows, and 146 gaps. The UTAH-PARITY.md table cites the new image ID and 1188 packages.
- Cage 0.2.0 is older than the newest upstream release. It is the newest release that builds against the Meja wlroots 0.18 stack. The later releases would require wlroots 0.19 or 0.20.
- The greetd RPM's `%post` creates the account only when the package is installed or upgraded. A host that already has a `greeter` account with a different home or shell keeps that account. The image build started without the account, so the image has the intended account.
- No RPM, `repo/repodata`, or build log was committed. The RPMs and the OCI are build output.

## 28. U10: sudo-rs alongside sudo

Date: 2026-12-06. Scope: add the Rust sudo to the runtime image beside GNU sudo. This unit adds a package and refreshes the matrix. It does not add a `[swap]` entry, does not remove GNU sudo, and does not change the default sudo command.

### Utah comparison

Utah ships both `sudo` and `sudo-rs`. Utah's package set is the parity target for Meja, so Meja now ships both as well. This is the same composition Utah uses.

### Why this is coexistence and not a replacement

The utah-packages build is `sudo-rs-0.2.15-1.hum1.bfin.x86_64`. It `Requires: sudo`, and the dependency is the plain name `sudo`, without a version. Its binary payload is only `/usr/bin/sudo-rs`, `/usr/bin/visudo-rs`, and `/usr/bin/su-rs`. The package also ships documentation and licenses under `/usr/share/doc/sudo-rs` and `/usr/share/licenses/sudo-rs`. It does not ship `/usr/bin/sudo`.

The package therefore cannot replace GNU sudo. A transaction that removes `sudo` cannot keep `sudo-rs`, because the package requires the very package it would replace. The base image also protects `sudo` in `/etc/dnf/protected.d/sudo.conf`. The U6 spike recorded the same result and its failed stock swap build in section 23 and in `docs/spikes/sudo-rs-swap.md`.

U10 adds `sudo-rs` as a normal coexisting package in the `[desk]` section of `packages/meja.toml`, with a comment that records the coexistence. The `[swap]` section still has no entries. GNU `sudo` stays installed, `/usr/bin/sudo` stays GNU sudo, and the default command stays GNU sudo.

### Package source and install

- Source repository: the pinned `utah-packages` factory.
- NEVRA: `sudo-rs-0.2.15-1.hum1.bfin.x86_64`.
- Download: one package, 2.9 MiB.
- New dependencies: none. `sudo`, `glibc`, `libgcc`, and `libpam` were already in the image.
- No source build was needed and the Meja packages OCI was not rebuilt.

The build log records the resolve and the install:

```text
 sudo-rs      x86_64 0:0.2.15-1.hum1.bfin   utah-packages   2.9 MiB
Installing sudo-rs-0:0.2.15-1.hum1.bfin
```

The raw log is `build/logs/image-build-u10.log`.

### Contract, build, and snapshot

The manifest went from 226 to 227 packages. Both checks report 227 and 0 unavailable:

```text
python3 scripts/verify-rpm-contract.py --check packages/base.toml packages/meja.toml
validated 227 contract packages
documented as unavailable: 0

python3 scripts/install-packages.py --check packages/base.toml packages/meja.toml
validated 227 contract packages
documented as unavailable: 0
```

`podman build -t meja:test .` completed with exit code 0 and image ID `c2378c9821159a9bdf7af213cf0dbc02e28c3fef02db443d934620b760fe7b54`. The install step printed:

```text
verified 227 contract packages and the DEsk session files
```

The image snapshot in `docs/matrices/meja-rpms.txt` grew from 1188 to 1189 names. The only new name is `sudo-rs`. The export also moved `cage` to its sorted position, because the previous snapshot had appended it out of order. The package set did not change for that line.

### Matrix counts

The matrix was recomputed from the TSV, not from the old document text.

| Item | Before | After |
| --- | ---: | ---: |
| Contract rows | 444 | 444 |
| Non-GNOME runtime rows | 382 | 382 |
| Non-GNOME runtime present | 236 | 237 |
| Non-GNOME runtime gaps | 146 | 145 |
| P1 gaps | 6 | 5 |
| P2 gaps | 122 | 122 |
| P3 gaps | 18 | 18 |
| Meja image contract rows | 250 | 251 |
| Utah contract gaps | 189 | 188 |
| Shared package names | 1142 | 1143 |
| Utah-only package names | 402 | 401 |
| Meja-only package names | 46 | 46 |
| Meja snapshot names | 1188 | 1189 |

The `sudo-rs` TSV row changed from `gap` with the action `swap, not add` to `present` with the action `already present`, and `in_meja_manifest` changed from `no` to `yes`. The row is in the Base, boot, and system component, so that component moved from 21 present and 9 gaps to 22 present and 8 gaps, and its P1 gap count went from 1 to 0.

`python3 scripts/utah-parity.py --check` reports `OK: 444 contract rows match`, and `./scripts/test-utah-parity.sh` reports `PASS: Utah parity matrix (444 rows, 382 runtime, 145 gaps)`.

### Runtime checks in the image

The following commands ran in `meja:test` with `--network=none`:

```text
rpm -q sudo sudo-rs
sudo-1.9.17-16.p2.3.hum1.x86_64
sudo-rs-0.2.15-1.hum1.bfin.x86_64

sudo --version | head -1
Sudo version 1.9.17p2

sudo-rs --version
sudo-rs 0.2.15

sudo-rs -u nobody id
uid=65534(nobody) gid=65534(nobody) groups=65534(nobody)
```

- `rpm -qf /usr/bin/sudo` reports `sudo-1.9.17-16.p2.3.hum1.x86_64`. The file is still GNU sudo, with mode `---s--x--x`.
- `rpm -qf /usr/bin/sudo-rs` reports `sudo-rs-0.2.15-1.hum1.bfin.x86_64`. The file has mode `---s--x--x`, the same setuid shape as GNU sudo.
- `rpm -qf /usr/bin/su` reports `util-linux-2.42.4-2.1.hum1.x86_64`. `su-rs` is a separate file and does not replace `su`.
- `rpm -ql sudo-rs` lists the three binaries plus documentation and licenses. Those three binaries are the only new executable paths in the image.
- `/etc/sudoers` is still `root:root` mode `0440`, and `sudo -n -l` still reports the GNU sudo defaults and `(ALL) ALL` for root.
- The `[swap]` section in `packages/meja.toml` still has no entries.

The raw output is in `build/logs/u10-image-facts.log`.

This unit does not change `/usr/bin/sudo`. GNU sudo remains the default command.

### Headless suite

`./scripts/test-headless.sh` passed with log `build/logs/headless-u10.log`:

```text
Host checks: 5 passed, 0 failed
Scenarios:   4 passed, 0 failed
OVERALL: PASS
```

The host checks include the 227-package manifest contract, the 227-package install contract, and the 227-package image verifier.

### Deviations and notes

- `scripts/utah-parity.py` recorded the `sudo-rs` parity surface as `yes (swap, approved)`. It now says `yes (coexist with sudo, approved)`, and the gap action fallback says `add to desk, keep sudo`. The row reports `already present` because the package is in the image.
- The `sudo-rs` prose in `docs/matrices/UTAH-PARITY.md` and the D24 and D25 text in `docs/decisions.md` said the package was a swap. They now say coexistence. The counts in D24 and the matrix document were recomputed.
- Historical build log sections keep their original counts. The current-state count is 227 in `AGENTS.md`, `docs/glossary.md`, `docs/headless-testing.md`, and the grep strings in `scripts/test-headless.sh`.
- The functional `sudo-rs` tests are still owed: the PAM service mapping, the wheel group, the sudoers drop-ins, and one real boot and login on a GL/DRM host. This unit proves that the binary runs, that `sudo-rs -u nobody id` works, and that GNU sudo and `/usr/bin/sudo` are unchanged.
- No `[swap]` entry was added. No RPM, `repo/repodata`, or build log was committed.

## 29. U11: Flathub as the default system remote

Date: 2026-12-06. Scope: make Flathub the only system-wide Flatpak remote in the runtime image. This unit adds no package, does not change `packages/base.toml` or `packages/meja.toml`, and installs no application.

### Mechanism

The image already ships Flatpak 1.19.0 from the contract, so the remote needs only configuration. `flatpak remote-add --from` takes a `.flatpakrepo` descriptor file, not a repository URL. The descriptor carries the repository URL, the title, and the embedded GPG key. Meja commits the canonical descriptor as `packages/flathub.flatpakrepo` and copies it to `/usr/share/meja/flathub.flatpakrepo`. Its SHA-256 is `3371dd250e61d9e1633630073fefda153cd4426f72f4afa0c3373ae2e8fea03a`, and the Containerfile comment records that value.

The exact command is:

```text
flatpak remote-add --if-not-exists --from --system flathub /usr/share/meja/flathub.flatpakrepo
```

The `--system` installation writes the remote to `/var/lib/flatpak/repo/config` and the imported key to `/var/lib/flatpak/repo/flathub.trustedkeys.gpg`. The build needs no HTTPS fetch, because the descriptor is a local file. The step then removes `/var/lib/flatpak/repo/tmp/cache` and fails the build unless three conditions hold: the system remote list is exactly `flathub`, the config has `gpg-verify=true`, and the trusted keys file is not empty.

### Build

`podman build --no-cache -t meja:test .` finished with exit code 0 and image ID `3d721ee08215b00024fb3336b7ce453d283d96a45835202991c6d3d1e6742de1`. The log is `build/logs/image-build-u11.log`. The install step still printed:

```text
verified 227 contract packages and the DEsk session files
```

The first attempt failed with ENOSPC partway through the build. After the repository cache and dangling images were freed, the rebuild ran uncached from the committed sources and passed every step. The source tree did not change between the attempts.

### Remote verification

Verification ran in `meja:test` with `--network=none`, so it proves the configuration and not a download. Raw output is in `build/logs/u11-remote-verify.log`.

```text
flatpak --version
Flatpak 1.19.0

flatpak remotes --system
flathub

flatpak remotes --system --show-disabled
flathub

flatpak remotes
flathub	system

grep -n gpg-verify /var/lib/flatpak/repo/config
9:gpg-verify=true
10:gpg-verify-summary=true
```

- `flathub` is the only system remote. The system remote count is 1, and it is the only remote in the system installation.
- It is enabled and it is the default. A disabled remote needs `--show-disabled` to appear and carries `disabled` in its options. The default listing shows it, `--show-disabled` adds nothing, and `/var/lib/flatpak/repo/config` contains no `disabled` key.
- The details listing shows priority 1. That column is the priority, not an enabled flag.
- The trusted keys file is 2888 bytes and non-empty.
- `/etc/flatpak/remotes.d/` is empty, so nothing else preconfigures a system remote.

### Network resolution

A throwaway container with network access listed the remote. Raw output is in `build/logs/u11-remote-network.log`.

```text
flatpak remote-ls --system flathub --app | head -3
Jan	ai.jan.Jan		stable
lm-studio	ai.lmstudio.lm-studio		stable
Loomfy	ai.loomfy.Loomfy		stable
```

The listing returned 3559 application refs. `flatpak search --system gimp` returned the Flathub matches, including `org.gimp.GIMP 3.2.8`. The URL, the summary, and the key all resolve, so the pinned descriptor still matches the live repository.

No application was installed. The throwaway container was removed after the check, and the image still has an empty application set.

### Contract, parity, and headless results

No package was added, so the counts do not move:

```text
python3 scripts/verify-rpm-contract.py --check packages/base.toml packages/meja.toml
validated 227 contract packages
documented as unavailable: 0
```

`python3 scripts/utah-parity.py --check` reports `OK: 444 contract rows match docs/matrices/utah-parity.tsv`. `./scripts/test-utah-parity.sh` reports the same line and then `PASS: Utah parity matrix (444 rows, 382 runtime, 145 gaps)`. The SHA-256 of `packages/base.toml`, `packages/meja.toml`, `docs/matrices/utah-parity.tsv`, and `docs/matrices/UTAH-PARITY.md` is identical before and after the unit, so the matrix and the TSV did not change.

`./scripts/test-headless.sh` passed with log `build/logs/headless-u11.log`:

```text
Host checks: 5 passed, 0 failed
Scenarios:   4 passed, 0 failed
OVERALL: PASS
```

### Deviations and notes

- The descriptor is committed as a data file. No RPM, `repo/repodata`, or build log is committed.
- The remote is configured at build time, so a login does not need network to see it. A `flatpak install` still needs network for the download.
- No user remote was added. `flatpak remotes` reports one system remote and no user installation, because the image has no user installation.

## 30. oo7 replace trial (branch, not merged)

Status: merged to `main` at `a6bc989`. This section records the build as it was verified; section 31 records the later boot and login test. Image `ef786a212a7150d7aa9f304308f120d6214981d7983a2686eae3f38a44dd6c24`, 231 contract packages. The pre-oo7 image is tagged `meja:pre-oo7` (`3d721ee08215`).

### The change

The trial adds the four oo7 packages to `packages/meja.toml` `[services]` and excludes `gnome-keyring` and `gnome-keyring-pam` in `packages/base.toml` `[excluded]`. The install transaction installs `pam_oo7` with the rest, then the excluded step removes the two gnome-keyring packages. A dry run on the old image confirmed the order: with `pam_oo7` installed first, `dnf remove gnome-keyring gnome-keyring-pam` is exactly 2 packages and 4 MiB. Without it, the same removal cascades to 141 packages and 479 MiB.

The image diff is the source of truth: 4 added, 2 removed.

```text
added:   oo7-cli oo7-daemon oo7-portal pam_oo7
removed: gnome-keyring gnome-keyring-pam
```

The trial build's excluded step printed `No excluded packages found to remove`, which means this build's install did not pull the two gnome-keyring packages; the old image carried them as dependencies. The image is clean either way. The excluded list is correct and the dry run proves the removal is safe when the packages are present.

### Wiring

The `scripts/oo7-configure` step runs after the package install and fails if gnome-keyring is still installed, an oo7 package is missing, the stale gnome-keyring portal Secret file is present, or the wiring is incomplete. It:

- Ships `/usr/share/dbus-1/services/org.freedesktop.secrets.service` with `Exec=/usr/libexec/oo7-daemon`.
- Replaces the oo7-portal `/bin/false` + `SystemdService=` trampoline with `Exec=/usr/libexec/oo7-portal`, so the portal can start without a systemd user manager.
- Ships `/etc/xdg/xdg-desktop-portal/desk-portals.conf` with `org.freedesktop.impl.portal.Secret=oo7-portal;`. The `/etc/xdg` copy wins over the desk package's `/usr/share` file.
- Appends `auth optional pam_oo7.so` and `session optional pam_oo7.so auto_start` to `/etc/pam.d/greetd` and `/etc/pam.d/login`. It deliberately does not touch `system-auth`, so sudo does not receive the unlock payload.

### Verified

The build log ends with `verified 231 contract packages and the DEsk session files`. The headless suite passes:

```text
Host checks: 5 passed, 0 failed
Scenarios:   4 passed, 0 failed
OVERALL: PASS
```

Log: `build/logs/headless-oo7-trial2.log`.

The matrix regenerates to 444 rows with the four oo7 rows now present. The new totals are 241 present, 141 gaps, 1 P1 (`power-profiles-daemon`), 122 P2, 18 P3. `python3 scripts/utah-parity.py --check` passes.

### What is proven and what is not

Proven in this container: the 4-package install, the 2-package/4 MiB removal when the packages are present, the activation files, the portal drop-in selection, the PAM lines, the headless boot and session behavior, and the matrix.

Not proven, and not claimed: a real boot, greetd login, first-user setup, PAM unlock with a real keyring, wrong-password rejection, keyring migration, the systemd user unit activation (including `PrivateUsers=yes`), a real portal app id, and rollback. The container has no systemd user manager, logind seat, or login keyring. The oo7 daemon's `PrivateUsers=yes` and the `ImportCredential` are unverified in a real session.

### Rollback

The primary rollback is the `meja:pre-oo7` image tag or the previous deployment. On a booted trial system, install gnome-keyring and gnome-keyring-pam, remove the oo7 packages, restore the three PAM files from a backup or `authselect select local`, remove the two added service files and the `/etc/xdg` drop-in, and reboot. Keep a PAM backup before the first boot of the trial. The image tag is the reliable rollback; file-level rollback is error-prone.

The trial was merged to `main` at `a6bc989` after the container checks passed. Section 31 records the later spare-disk boot and login test, which proved the login, wrong-password rejection, Secret Service, and migration paths and found a PAM helper startup race that still blocks automatic unlock in the plain login sequence. The trial does not pass a full boot, PAM unlock, migration, and rollback gate yet, so the trial is on `main` as a verified container-level change with the boot limits recorded.

## 31. oo7 boot and login test on a spare disk

This run tested the oo7 replace on a real kernel and a real systemd, not in a container. The host has no `/dev/kvm`, no `qemu-system-x86_64`, and no `bootc`. QEMU 8.2 was installed from the Ubuntu archive and runs with TCG. The image kernel (7.3.5-200.fc44.x86_64) has ext4, virtio_blk, and sd_mod built in, so a spare 14 GiB ext4 disk was built from the image rootfs and booted with `-kernel` and no initramfs. The console is the serial port `ttyS0`. The boot reached `meja-trial login:` in about 53 s under TCG.

The boot path for the test is not the product path. A bootc install to a disk was attempted first. `bootc install to-disk` cannot re-read a loop partition table inside the container. `bootc install to-filesystem` with an `oci-archive` source started the ostree import but the host ran out of space, because the import needs the compressed image plus the uncompressed ostree objects. The host has 193 GiB total and the spare image set already uses about 30 GiB. The direct rootfs boot tests the same userspace, PAM, and Secret Service code without the ostree deployment, and it does not test the bootloader or a bootc update.

### Measured

- systemd 261 runs as PID 1. The only failed unit is `bootloader-update.service`, which is expected on a disk that is not a bootc deployment.
- greetd did not run. The `display-manager.service` alias symlink is present in the image and on a fresh disk (`/etc/systemd/system/display-manager.service -> /usr/lib/systemd/system/greetd.service`), and `systemctl is-enabled greetd` still says `disabled` on the real boot, because the unit has no `WantedBy` and nothing pulls `display-manager.service` into the boot transaction. The `greeter` account exists (uid 973, `/usr/sbin/nologin`), and `cage` and `gtkgreet` are installed. The U8c runbook says the account is missing; that statement is stale. Starting the greeter needs a wants link such as `graphical.target.wants/greetd.service` or a `WantedBy` on the unit.
- Wrong-password rejection works. A wrong password for the test account returns `Login incorrect` and the login prompt returns.
- A correct password logs in on the console. The audit record shows `PAM:authentication grantors=pam_unix,pam_oo7 res=success` and `PAM:session_open ... pam_oo7 ... res=success`, so `pam_oo7` is in the real `login` stack and does not break it.
- The Secret Service works. `oo7-cli store`, `lookup`, and `list` work with an explicit secret, the daemon starts from the shipped user unit with `PrivateUsers=yes`, and `oo7-portal` claims `org.freedesktop.impl.portal.desktop.oo7` on the session bus.
- Legacy migration works. A gnome-keyring 50.0 `login.keyring` with one item was seeded with the login password. `oo7-cli -s PASSWORD migrate FILE` reports `Migrated v0 keyring 'login' (1 items)`. A wrong secret does not reveal the item.
- Automatic PAM unlock works when the helper is up before the daemon. With `oo7-daemon-login` started first and the daemon started after it, the daemon logs `Secret delivered to daemon`, migrates the legacy keyring at start, and `oo7-cli lookup` returns the legacy secret with no password.

### The PAM handoff race

In the plain login sequence the automatic unlock does not happen. On this TCG host the timeline was: the `pam_oo7` session hook runs at 14:46:02.13, starts the helper, and logs `Successfully sent secret to oo7 daemon`; the `oo7-daemon` user unit starts at 14:46:03.39 and opens its PAM socket at 14:46:03.95; the daemon then tries to migrate the legacy keyring at 14:46:05 and fails with `Portal error Incorrect secret or corrupted keyring data`, so it creates a locked placeholder. The daemon never received the login secret. `oo7-daemon-login` exits at once with `No secret provided on stdin` when it has no secret on stdin, and the daemon looks for the helper at `$XDG_RUNTIME_DIR/oo7-daemon-login.sock`, not at the PAM socket. The two components are `pam_oo7` and `oo7-daemon-login` from oo7 0.7.0~beta^1.e91b98a. Enabling `oo7-daemon.service` at session start did not close the gap, because the unit still starts after the PAM session hook. The helper socket and the PAM socket both work when the ordering is right, so this is a startup ordering and helper contract issue, not a missing file.

### Password change

The upstream module README puts the module in three stacks: auth, session, and password. The trial only wired auth and session. `scripts/oo7-configure` now adds `password optional pam_oo7.so` to `/etc/pam.d/greetd` and `/etc/pam.d/login` and checks all three lines. A password change with `passwd` succeeded, but the keyring was not re-encrypted in this test, so password-change re-encryption is wired but not proven.

### Still owed

- A graphical greetd login with a GL/DRM device, and first-user setup through the greeter. greetd also needs a wants link before this can be tested.
- PAM unlock through the greetd stack, or a fix for the helper ordering above.
- A GTK or Flatpak secret read through the portal Secret interface with a real app id.
- A bootc-deployed disk, the bootloader, and a real bootc update.
- Rollback. The pre-oo7 image tag is kept as the rollback, but a live rollback was not run.

The test disk, kernel, initramfs, and logs are under `build/` and are not committed. The boot console logs are `build/logs/boot-console*.log`. The first boot used `ef786a212a71`. After the PAM password-stack fix the image was rebuilt as `8ce6ec9c096e`, and the boot was repeated: the two PAM files now carry all three lines, wrong-password rejection and login still work, `oo7-cli store` and `lookup` still work, and `oo7-cli migrate` still migrates the one-item login keyring. The persistent helper race was still present in both builds, which is expected because the fix does not change the helper or daemon code.

### Rebuild after the fix

The image was rebuilt after the PAM password-stack fix. The new image is `8ce6ec9c096e`, the contract is still 231 packages with 0 unavailable, and the headless suite passes (5/5 host, 4/4 scenarios, log `build/logs/headless-oo7-bootfix.log`). The spare disk was rebuilt from that image and booted again. The booted `/etc/pam.d/login` and `/etc/pam.d/greetd` each carry the auth, session, and password lines. Wrong-password rejection and the console login still pass. `oo7-cli store` and `lookup` with an explicit secret still work, and `oo7-cli -s PASSWORD migrate FILE` migrates the one-item gnome-keyring fixture with `rc=0` while a wrong secret returns `Incorrect secret or corrupted keyring data`. The automatic unlock still fails in the plain login sequence, because the helper and daemon ordering did not change.

## 32. greetd start, the oo7 login helper, and password change on a real boot

Date: 2026-12-06 (UTC). Scope: fix the two blockers that section 31 left open, plus two defects the same boots exposed, and prove them on a QEMU TCG spare disk with a real kernel and systemd. The method is the same as section 31: a 14 GiB ext4 disk from the image rootfs, booted with `-kernel` and the serial console on `ttyS0`. The image is `505185388c8a`, built after every change. The pre-oo7 image tag `localhost/meja:pre-oo7` (`3d721ee08215`) is unchanged.

### Blocker 1: greetd did not start

The unit was not the problem. `/usr/lib/systemd/system/greetd.service` is correct and its only install entry is `Alias=display-manager.service`. The problem was the first-boot preset pass. An image is built without a running systemd, so the build's `systemctl enable greetd.service` only wrote `/etc/systemd/system/display-manager.service`. On the first boot PID 1 logged `Applying preset policy`, then `Removed '/etc/systemd/system/display-manager.service'`, then `Populated /etc with preset unit settings`. `99-default-disable.preset` disables every unit that no earlier preset enables, and preset files are read in name order with the first match winning. Nothing enabled greetd, so the alias was removed and greetd stayed disabled. cups and bluetooth lost their enablement in the same pass.

The fix is `packages/meja.preset`, installed as `/usr/lib/systemd/system-preset/50-meja.preset`, with `enable greetd.service`, `enable cups.service`, and `enable bluetooth.service`. The number must sort before `90-default.preset` and `99-default-disable.preset`, because the first match wins. The Containerfile now uses `systemctl preset` instead of `systemctl enable` and fails the build unless the display-manager alias resolves to greetd, `greetd` is enabled, and the greeter command is the expected one. This is recorded as D28. The same change also covers cups and bluetooth, which the first boot had been turning off silently.

In a container, removing the three symlinks and running `systemctl preset greetd.service` recreates `display-manager.service -> greetd.service`, `multi-user.target.wants/cups.service`, and `bluetooth.target.wants/bluetooth.service`. On the booted spare disk, `systemctl is-enabled greetd` is `enabled` and `systemctl status greetd` is `active (running)`.

### The greeter command had a real argument defect

The greeter never reached the compositor even after the start fix. The `greetd` unit started `cage gtkgreet --command desk-session`. cage 0.2.0 parses options until `--`, so it read the greeter's `--command` as its own and stopped with `cage: invalid option -- '-'` before any graphical code ran. `/etc/greetd/config.toml` in `packaging/greetd.spec` now writes `command = "cage -- gtkgreet --command desk-session"`. On the spare disk the configured form now gets past getopt and stops in the seat layer when run by hand outside greetd, and under greetd the greeter runs with a real seat.

This boot did more than the contract asked. Under TCG with the bochs DRM device, `loginctl` shows session `c1`, user `greeter`, seat `seat0`, and `cage -- gtkgreet --command desk-session` (PID 437) with `gtkgreet --command desk-session` (PID 515). A grim capture through the greeter's Wayland socket produced a real 1280x800 screenshot of the gtkgreet login screen with the username field, the `desk-session` selector, and the Log in button. The capture is `build/logs/greeter-e2e.png`. So the graphical greeter renders on this host; what is still missing is a human at a display and a login through it, not a GL device.

### Blocker 2: the PAM unlock race

Section 31 saw the daemon start after the PAM session hook and fail to unlock. There were two causes, and the first one was found by reading the upstream history.

The pinned `pam_oo7` from oo7 `0.7.0~beta^1.e91b98a` starts `oo7-daemon-login` inside login's session, with the console as its controlling terminal. When login hands the terminal to the user's shell, the hangup sends SIGHUP and the helper dies before `oo7-daemon` connects to collect the secret. Upstream fixed this in `e55a1b1` ("pam: Detach the login helper from the login's terminal"), which is after the pinned commit: the fork child calls `setsid()` and ignores SIGHUP before `execve`. The helper now logs `Starting oo7-daemon-login` and `Listening on /run/user/1000/oo7-daemon-login.sock` at the session hook, survives the terminal hangup, and the daemon logs `Secret delivered to daemon` about a second later.

Meja now rebuilds only the PAM module from the same pinned commit with that fix, as `pam_oo7-0.7.0~beta^1.e91b98a-100.hum1`. `packaging/pam_oo7.spec` and `packaging/pam_oo7-detach-login-helper.patch` hold the rebuild; `packaging/build.sh` fetches the GitHub archive with its SHA-256 and vendors the workspace crates in `%prep`. Release 100 makes `meja-local` win over the factory copy. The daemon, CLI, and portal stay at the factory `-1.hum1.bfin` build; the socket protocol did not change. This is recorded as D29.

The second cause was daemon timing. The `oo7-daemon` user unit has `[Install] WantedBy=default.target`, but the RPM postinstall cannot enable a user unit without a user manager, so an image build leaves it disabled and the daemon started only on the first D-Bus client request. The Containerfile now runs `systemctl --global enable oo7-daemon.service`, and the build checks the user wants link. The daemon then starts at session start and collects the helper's secret immediately.

Measured on the final boot, plain console login as `mejat`: the helper starts at 19:07:33, the daemon logs `Connected to login helper` at 19:07:34.753, `Received login secret from helper` at 19:07:34.763, and `Unlocked keyring 'login'` at 19:07:37.2. With no password and only `DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus`, `oo7-cli lookup meja.migrate.test=1` returns the migrated legacy secret and `locked = false`. The old password no longer decrypts it. This is the plain login sequence, with no manual helper start.

### Defect 3: password change did not reach pam_oo7

`passwd(1)` reads only `/etc/pam.d/passwd`, and that file does not include `/etc/pam.d/login` or `/etc/pam.d/greetd`. The password stack was wired into the wrong two files, so a login password change never reached the module and the keyrings stayed encrypted with the old password. On the contaminated earlier boot the new password could not decrypt the keyring afterwards.

`scripts/oo7-configure` now adds `password optional pam_oo7.so` to `/etc/pam.d/passwd` and checks it, and the build asserts the line. The module still stays out of `system-auth`, so sudo never receives the payload. The clean end-to-end run changed the password from `mejat3st` to `Zebra-Quilt-90`, the daemon logged `Successfully changed password for collection: /org/freedesktop/secrets/collection/login` and `changed password for 1 collection(s)`, then a reboot and a login with the new password auto-unlocked the migrated keyring and the old password returned nothing.

One limit remains in the upstream daemon. When more than one keyring exists and a keyring is locked with a secret the module was not given, the daemon skips it with `Failed to unlock collection ... with old password`. The clean run had one keyring and changed it. A boot where a second keyring had been created earlier with a different secret left that second keyring on the old secret. Re-encrypting every keyring needs the daemon to try the old secret per keyring, which the pinned build only does when the keyring is locked and the old secret matches.

### Verified in the final boot

- systemd 261.2 is PID 1. The only failed unit is `bootloader-update.service`, expected on a disk that is not a bootc deployment.
- greetd is enabled and active. The greeter renders and the screenshot exists (above).
- Wrong password for `mejat` returns `Login incorrect` and the prompt returns.
- The correct password logs in. Audit shows `PAM:authentication grantors=pam_unix,pam_oo7` and `PAM:session_open ... pam_oo7` for `terminal=/dev/ttyS0`.
- Automatic unlock works with no password and no manual helper start.
- `oo7-cli store`, `lookup`, and `list` with an explicit secret still work. The gnome-keyring `login.keyring` fixture migrates and the item reads back with the login secret.
- Password change re-encrypts the login keyring, and the new password unlocks it at the next login.
- The PAM files carry three `pam_oo7` lines each in `/etc/pam.d/login` and `/etc/pam.d/greetd`, one in `/etc/pam.d/passwd`, and none in `/etc/pam.d/system-auth`.

### Checks

`python3 scripts/verify-rpm-contract.py --check` and `python3 scripts/install-packages.py --check` both report 231 packages and 0 unavailable. `./scripts/test-utah-parity.sh` passes at 444 rows. `./scripts/test-headless.sh` passes (5/5 host, 4/4 scenarios, log `build/logs/headless-final.log`) against `505185388c8a`.

### Still owed

- A human login through the greeter at a real display, and first-user setup. The screen renders; the capture is not a login.
- A portal Secret read with a real app id.
- A bootc-deployed disk, the bootloader, and a real bootc update.
- Rollback. The `meja:pre-oo7` tag is kept, but a live rollback was not run.
- Re-encryption of a second keyring that holds a different secret, as noted above.

The test disk, kernel, and initramfs are under `build/` and are not committed. The evidence logs are `build/logs/boot-console7.log` to `build/logs/boot-console15.log`, `build/logs/journal-e2e.log`, `build/logs/verify-unlock-clean.log`, and `build/logs/greeter-e2e.png`.

## 33. Remove gdm and the GNOME stack

Date: 2026-12-07 (UTC). Scope: remove gdm and the GNOME desktop that gdm pulls, and keep greetd, gtkgreet, cage, DEsk, oo7, PAM, and the login path working. The image is `21ade72b6093`. The rollback tags `localhost/meja:test` (`505185388c8a`) and `localhost/meja:pre-oo7` (`3d721ee08215`) are untouched. No RPM, repository metadata, or log file is committed.

### The inventory

gdm is the only display manager in the manifest, and nothing else required it: `rpm -q --whatrequires gdm` returns "no package requires gdm". gdm itself requires `gnome-session >= 50~alpha`, `gnome-session-wayland-session`, `gnome-settings-daemon`, and `gnome-shell`. gnome-shell requires `gnome-control-center`, `gnome-tour`, `tecla`, `switcheroo-control`, `xdg-desktop-portal-gnome`, and `gnome-shell-common`. gnome-settings-daemon requires `mutter` and `iio-sensor-proxy`. mutter requires `gnome-settings-daemon`, `gnome-control-center-filesystem`, and `startup-notification`. That is the GNOME desktop.

`dnf5 remove --assumeno gdm` on `505185388c8a` proposed removing 139 packages. That is the whole GNOME desktop plus 20 non-GNOME packages that only gdm pulled, and it would have taken useful surface out of the image:

- Networking: `NetworkManager-wifi`, `wpa_supplicant`, `wireless-regdb`, `iw`.
- Storage: `udisks2`, `libblockdev*` (11 packages), `mdadm`, `xfsprogs`, `btrfs-progs`, `ntfs-3g*`, `exfatprogs`, `f2fs-tools`, `udftools`, `nilfs-utils`, `libatasmart`, `libnvme`, `libbytesize`, `volume_key-libs`.
- X11 client tools: `xorg-x11-xinit`, `xrdb`, `setxkbmap`, `xhost`, `xmodmap`, `xorg-x11-xauth`, `libXmu`, `libXt`, and `cpp` (an xrdb Recommends).
- Desktop file access and Flatpak: `gvfs`, `gvfs-client`, `flatpak-libs`, `gcr`, `pinentry-gnome3`, `pinentry`.
- Power and hardware: `tuned`, `tuned-ppd`, `ethtool`, `hdparm`, `bolt`, `switcheroo-control`, `virt-what`.
- Bluetooth audio: `gnome-bluetooth`, `gnome-bluetooth-libs`, `bluez-obexd`, `pulseaudio-module-bluetooth`.
- Build residue and distro branding: `cpp`, `gettext`, `boost-*`, `protobuf-cpp`, `libmpc`, `fedora-logos`, `bluefin-artwork-logos`, `wsdd`.

The dry run is `build/logs/gnome-remove-dryrun.log`. The reverse-dependency data is in `build/logs/gnome-revdeps.log` to `build/logs/gnome-revdeps6.log`.

### The cascade, and why the change is an add, not a remove

Removing gdm with `--no-autoremove` still pulls 139 packages, because dnf treats the orphaned dependencies as unused. Removing gdm alone with `--no-autoremove` removes only 3 packages and leaves 136 orphans. Neither is what the image wants.

The change is therefore a manifest change. `gdm` leaves `packages/meja.toml` `[services]`, and the 20 non-GNOME keepers enter `[desk]`. The install transaction then never has to remove anything: the base image never had gdm, so the image is composed without it. The install resolves 878 packages instead of 944, and the built image is 1128 packages instead of 1191.

Five of the keepers are non-GNOME parity rows whose only consumer was the GNOME Sharing panel or GNOME Remote Desktop: `rygel`, `gupnp-av`, `gupnp-dlna`, `gst-editing-services`, and `uriparser`. They are inert here (no unit is enabled). They stay so this change removes the GNOME desktop and nothing else, and the parity present count does not move. Dropping them is a later cleanup.

Three GNOME rows stay because they are library dependencies of packages Meja keeps for non-GNOME reasons: `gtk4` (required by `ibus-gtk4`, `libnma-gtk4`, and the `NetworkManager-*-gnome` plugins), `gsettings-desktop-schemas` (required by `xdg-desktop-portal-gtk` and `glib-networking`), and `localsearch` with `tinysparql` (a hard dependency of `gtk3` and `gtk4`). The GNOME rows go from 13 present to 3 present.

### The build

`podman build -t meja-gnome:test .` completed with exit code 0 and image ID `21ade72b609371a2afead365781e08221f2e61c2f4c4ac444f6b0472a00dc336`. The install step printed `verified 250 contract packages and the DEsk session files`. The log is `build/logs/gnome-removal-build.log`. The contract is 250 packages and 0 unavailable.

The Containerfile no longer runs `systemctl disable gdm.service`, because gdm is not installed and that command would fail. It now asserts that gdm and six GNOME packages are absent, then applies the preset policy and checks that the display-manager alias resolves to greetd. That assertion is the regression guard for this decision.

### The headless suite

`./scripts/test-headless.sh --image meja-gnome:test --no-build` passes 5/5 host checks and 4/4 scenarios. The log is `build/logs/gnome-removal-headless.log`. The host checks are `manifest-contract` (250 packages, 0 unavailable), `install-contract` (250 packages, 0 unavailable), `image-verifier` (250 packages and the DEsk session files), `image-version` (DEsk v0.2.2), and the X11 probe build. The four scenarios are boot, interactive (Xwayland, X11 input, screenshot, clipboard), idle lock, and session autostart. The known limits are unchanged: no ScreenCast on pixman, no locked-screen capture, no real seat.

### The boot

The spare disk was rebuilt from `21ade72b6093` with the section 31 method: a 14 GiB ext4 disk from the image rootfs, booted with `-kernel` and the serial console on `ttyS0` under QEMU TCG. The log is `build/logs/gnome-removal-mkdisk.log`. Two boots were run: `build/logs/boot-console-gnome-boot1.log` and `build/logs/boot-console-gnome-boot2.log`.

Measured on the first boot:

- systemd 261.2 is PID 1 and reached the login prompt in about 87 s under TCG. The only failed unit is `bootloader-update.service`, expected on a disk that is not a bootc deployment.
- greetd is `enabled` and `active`. `loginctl` shows session `c1`, user `greeter`, seat `seat0`, with `cage -- gtkgreet --command desk-session` (PID 502) and `gtkgreet --command desk-session` (PID 581). `/run/user/977/wayland-0` exists.
- The greeter renders. A grim capture through the greeter's Wayland socket produced a 1280x800 screenshot of the gtkgreet login screen with the username field, the `desk-session` selector, and the Log in button. The capture is `build/logs/greeter-gnome-removal-boot1.png`. A second capture on the reboot is `build/logs/greeter-gnome-removal-boot2.png`.
- A wrong password for `mejat` returns `Login incorrect` and the login prompt returns.
- A correct password logs in on the console. `oo7-daemon-login` starts, listens on `/run/user/1000/oo7-daemon-login.sock`, and logs `Secret delivered to daemon` inside the login.
- `rpm -q gdm gnome-shell mutter gnome-session libadwaita` reports all five as not installed on the booted disk, and `rpm -qa | wc -l` is 1128.
- The PAM stacks carry the three `pam_oo7` lines each in `/etc/pam.d/login` and `/etc/pam.d/greetd`, and one in `/etc/pam.d/passwd`.
- The automatic unlock works in the plain login sequence, with no manual helper start. `oo7-cli lookup meja.migrate.test=1` returns `migrated-legacy-value` with no password and `locked = false`. The legacy gnome-keyring fixture was migrated at login: `login.keyring.migrated` exists and a `v1/` directory was created.
- A password change with `passwd` from `mejat3st` to `Zebra-Quilt-90` succeeds, and the daemon logs `Successfully changed password for collection: /org/freedesktop/secrets/collection/login` and `changed password for 1 collection(s)`.
- The explicit-password paths still work: `oo7-cli -s PASSWORD store` and `lookup` return the secret, and a wrong secret returns nothing.

Measured on the second boot, after the password change:

- The console login with `Zebra-Quilt-90` succeeds and the oo7 helper delivers the secret again.
- The automatic unlock returns the migrated secret with no password and `locked = false`.
- The old password `mejat3st` returns nothing, so the re-encryption reached the keyring.
- greetd is still `enabled` and `active`, and the greeter renders again (`build/logs/greeter-gnome-removal-boot2.png`).

### What this does not prove

- A human graphical login through the greeter at a real display. The greeter renders and the seat exists, but the capture is not a login and there is no keyboard.
- First-user setup.
- A GL/DRM ScreenCast test. This host is pixman/TCG.
- A portal Secret read with a real app id.
- A bootc-deployed disk, the bootloader, and a real bootc update.
- Live rollback. The two tags are kept and unchanged, but no rollback was run.
- The `sudo-rs` swap. It is a separate gate and this change does not touch it.
- Regenerated walkthrough frames. The checked-in `docs/walkthrough/` frames stay pinned to `505185388c8a`, so `./scripts/meja-walkthrough check` now reports every frame STALE against the current image. A capture against `21ade72b6093` runs and produces 15 of 16 frames, but `desk-preview` exits 0 and writes no file for the `20480x7200` calendar and the `11520x3200` memo on this 7.7 GiB host; the same sizes failed on `505185388c8a` too, so this is a host limit, not a regression. Halving them changes the frame aspect, so the walkthrough needs its own pass with more memory. The pin is stated in `.agents/skills/desk-walkthrough/SKILL.md`.

The test disk, kernel, and initramfs are under `build/` and are not committed. The evidence logs are `build/logs/gnome-remove-dryrun.log`, `build/logs/gnome-removal-build.log`, `build/logs/gnome-removal-headless.log`, `build/logs/gnome-removal-mkdisk.log`, `build/logs/boot-console-gnome-boot1.log`, `build/logs/boot-console-gnome-boot2.log`, `build/logs/greeter-gnome-removal-boot1.png`, and `build/logs/greeter-gnome-removal-boot2.png`.

## 34. Headless suite map, image facts, PAM, Secret Service, and portal selection

Date: 2026-12-07 UTC. Scope: restructure the headless suite so it states what each check proves and what it does not, and add the coverage that a pixman container can settle. Image: `localhost/meja:test` (`21ade72b6093`). No RPM, repository metadata, or log file is committed.

The suite had 5 host checks and 4 scenarios. Each scenario check was meaningful, but nothing recorded what a check approximated, and the gaps lived only in a "known limits" paragraph. The `projectbluefin/testsuite` suite-map pattern was the model: an authoritative coverage map, explicit stubs with reasons, and a freshness check that stops the map from drifting.

Added `docs/headless-suite-map.md` and `tests/headless/suite-map.toml` with 92 checks (69 active, 22 optional, 1 `gl-drm`) and 16 stubs. `scripts/headless-suite-map.py` reads them: `--list`, `--stubs`, `--check`, and `--check-run`. `--check` fails when the map, the doc, and the harness disagree, or a map check is not implemented. The harness runs it as the `suite-map` host check. A full run also calls `--check-run` over the run logs: a check that ran but is not in the map fails, and an active check that did not run fails. A skip is recorded and printed, so a silent skip cannot pass.

Added four groups of coverage:

- Image facts. `tests/headless/image-facts.sh` collects package, preset, PAM, portal, and session facts in one container run. `tests/headless/check-image-facts.py` judges 34 checks. This covers the no-gdm image and its greetd login path, the oo7 PAM wiring, and the `/etc/xdg` portal drop-in that must win over the desk package file.
- PAM and Secret Service. `tests/headless/pam-secret.sh` with `tests/headless/pam-probe.py` authenticates a throwaway user through the `desk`, `login`, `greetd`, `system-auth`, and `su` stacks with ctypes and libpam, then runs oo7-daemon on a private session bus: bus name, store, search, read, legacy `login.keyring` migration, and a wrong keyring password that stays locked. The committed fixture `tests/headless/fixtures/legacy-keyring/login.keyring` is a v0 keyring with a test password and no real secret.
- Portal backend selection. `tests/headless/portal.sh` starts DEsk headless and `xdg-desktop-portal` with `XDG_CURRENT_DESKTOP=DEsk`. It checks that the portal exports `org.freedesktop.portal.Secret`, that the oo7 backend owns its name, and that the GTK fallback starts. ScreenCast and Screenshot skip with the observed pixman reason.
- More in the existing scenarios. The boot scenario adds DEsk's own cairo `--dump` as a second render path. The interactive scenario adds an `image/png` clipboard round trip. The session scenario checks that `desk-session` exports `XDG_CURRENT_DESKTOP=DEsk` and `XDG_SESSION_TYPE=wayland`, which the portal config keys on.

The harness gained `--list`, `--map`, `--only NAME`, `--no-optional`, a SKIP count with a reason, and a clearer summary. `parity-matrix` moved into the suite. An optional scenario that skips prints `RESULT SKIP` with its reason and is counted, not passed.

The PAM probe found one trap. Run as root, `su` accepts any password because `pam_rootok` succeeds first. The probe now runs as the throwaway user, so every stack asks for the password. `system-auth` stays clean, so sudo cannot receive the oo7 unlock payload.

The wlr portal was probed with and without PipeWire. Without PipeWire it exits with `pipewire: couldn't connect to context` and `xdpw: failed to initialize screencast`. With PipeWire it sees `zwlr_screencopy_manager_v1` and exits with `Compositor supports neither ext_image_copy_capture or wlr_screencopy`, because its screencopy branch also requires `linux-dmabuf`. The portal scenario records the reason and skips. It does not claim ScreenCast.

An X11 client reading the Wayland clipboard returned `NO_SELECTION` in a manual probe, even with the XTest probe holding Xwayland up. Whether DEsk bridges X11 and Wayland selections is unresolved, so the suite asserts nothing either way and `x11-clipboard-bridge` is a stub.

Results: `./scripts/test-headless.sh` passes with 8 host checks, 34 image facts, and 6 scenarios (boot 10, interactive 9, idle 3, session 5, pam 17, portal 5 plus 1 recorded skip). `--check-run` matches 92 checks and records 1 skip. `OVERALL: PASS`, exit 0. The log is `build/logs/headless-suite-run.log`.

The suite still does not prove ScreenCast, a locked-screen picture, lock-screen unlock, real-seat input, a graphical greetd login, first-user setup, the PAM session order, a login-time keyring unlock, a password-change re-encryption, a portal app-id secret read, a Flatpak app, a bootc deployment, or a live rollback. Those are the 16 stubs in `docs/headless-suite-map.md`, each with its blocker and the workflow that can settle it.

## Walkthrough

Date: 2026-12-07 UTC. Scope: add an auto-updated DEsk walkthrough to the Meja repo. The image is unchanged at `505185388c8a`. The pre-oo7 rollback tag `localhost/meja:pre-oo7` (`3d721ee08215`) is untouched. No RPM, repository metadata, or log file is committed.

The tuna desktop reference at `~/desk/tuna-desktop` was read first. Its pattern is a feature TSV with ids and source frames, a frame proof, a page builder, a check, and a freshness or receipt step. Meja cannot reproduce the full CI media receipt here, so the safe subset is implemented. The producer is the local `meja:test` image, identified by its image ID and the capture input hash. There is no CI run id, no multi-stage bundle, and no signed receipt. The gap is stated in `docs/walkthrough.md`.

`docs/walkthrough.tsv` lists 20 features. Sixteen have frames that are kept. Four are marked not captured. The rendered frames come from `desk-preview`: the desk, the calendar, the agenda, the memo pad, the post box, the bookshelf, the All Apps book, the Control Panel, the lock screen, and the room at first light. The clock is visible in the desk frame but is not captured as a separate frame. The live frames come from one short `desk --headless` session captured with `grim`: Shell Settings, the calculator, Notebook, the Experience Index, and X11 apps. The gtkgreet frame is copied from `build/logs/greeter-e2e.png`, a real capture from the spare-disk boot. It proves that the greeter renders, not that a human logged in.

The drawer, the on-screen keyboard, and ScreenCast have no frame. The drawer needs a pointer on the brass handle, the on-screen keyboard has no frame in this image, and ScreenCast needs linux-dmabuf from a GL or DRM host. The page says so. A human graphical login, first-user setup, a portal app-id read, a bootc-deployed disk, and live rollback are also not claimed.

`scripts/meja-walkthrough` has `capture`, `build`, `page`, `check`, and `freshness` subcommands. `tests/walkthrough/capture.sh` runs inside one container with a warm room cache and writes to a staging tree. All long runs go in tmux sessions with logs under `build/logs/`. The `capture` step took three attempts to make repeatable. The first run failed because the host wrapper read `$STAGING` while the container wrote `$STAGING/frames`. The second run failed because the live runbooks had no `shot` step, so `grim` was never called. The third run failed because each live step started a new compositor session and the socket was still held. The final run reuses one session for all live frames and captures 16 frames with `fail=0`. The greeter frame makes 17.

`build` resizes the staged frames to 900 px, copies the greeter frame, and writes `docs/walkthrough/manifest.json` with a SHA-256 and byte count per frame plus the image ID and capture input hash. `check` compares the generated page, frame sizes, hashes, and freshness. `freshness` reports `CURRENT` only when the bytes match the manifest and the recorded image and capture inputs match the expected identity. The final check reports 16/16 current.

Two skills were added. `.agents/skills/desk-walkthrough/SKILL.md` covers the feature list, capture, page build, check, freshness, and regeneration. `.agents/skills/meja-oo7-replace/SKILL.md` covers the manifest order, the greetd preset fix, the `pam_oo7` detach rebuild, the unlock ordering, migration, password change, and rollback. `docs/glossary.md` and `handoff.md` were updated to the current state.

Checks after the change: `python3 scripts/verify-rpm-contract.py --check packages/base.toml packages/meja.toml` and `python3 scripts/install-packages.py --check packages/base.toml packages/meja.toml` both report 231 packages and 0 unavailable. `./scripts/test-utah-parity.sh` passes. `./scripts/test-headless.sh` passes 5/5 host checks and 4/4 scenarios. The image was not rebuilt, so the headless result is the earlier pass against `505185388c8a`, recorded in `build/logs/headless-final.log`.
