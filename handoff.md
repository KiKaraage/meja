# Handoff: Utah parity implementation

Status: working document. Date: 2026-12-05. Scope: Meja's non-GNOME Utah parity work.

## Current state

- The matrix and scope decisions are updated. Baseline commit: `a94bd35`.
- The image manifest is unchanged. No packages have been added yet.
- Matrix counts: 444 contract rows, 381 non-GNOME runtime rows, 56 present, 325 gaps, 174 P1, 133 P2, and 18 P3.
- Main files: `docs/matrices/UTAH-PARITY.md`, `docs/matrices/utah-parity.tsv`, `docs/decisions.md` D25 and D26, `scripts/utah-parity.py`, and `scripts/test-utah-parity.sh`.
- Meja bundles Podman and containerd. The matrix does not list `containerd` because it is not a Utah contract package. It is part of Meja's runtime bundle.
- D26 (greetd and gtkgreet) is accepted but not implemented. It changes the login path and must be coordinated with the `sudo-rs` and `oo7` work.

## Scope decisions

- Flatpak is P1: `flatpak` and `flatpak-spawn`. The app set, remote, runtime policy, and preinstall hooks are a separate workstream.
- PulseAudio stays the default. PipeWire is P3. The P1 PipeWire diagnostics stay P1 because they are diagnostics.
- Containers are P1: `buildah`, `distrobox`, `toolbox`, and `systemd-container`.
- The minimum VM host stack for a Flatpak VMM pilot is P2: `qemu-kvm`, `libvirt-daemon-kvm`, `libvirt-client`, `libvirt-daemon-config-network`, `virtiofsd`, and `qemu-guest-agent`. The full VM and guest-agent stack is P3: `waypipe`, `spice-vdagent`, `open-vm-tools`, and `hyperv-daemons`.
- IBus is P1. The stack includes `ibus-gtk4`, `ibus-typing-booster`, `emoji-picker`, and the Korean, Japanese, and Chinese engines. The first language list is still open. Fcitx is P3.
- `kanata`, `ydotool`, and `brltty` are P1.
- The auth packages are P1: fingerprint, TPM, smartcard, PAM, FIDO2, U2F, and GnuPG utilities.
- `sudo-rs` is P1 as a swap for GNU `sudo`. `oo7` is P1 as a Secret Service redesign. Both need configuration and testing, not just packages.

## Work division

Divide the work by risk. The 174 P1 packages split into four batches.

| Batch | Scope | Count | Why it is separate |
| --- | --- | ---: | --- |
| 1: Safe package surface | Firmware, networking, fonts, CLI, audio diagnostics, base core, file systems, power, printing, Mesa GLU | 131 | No login, secrets, Flatpak, container, or input stack changes |
| 2a: Platform and apps | Flatpak, containers | 6 | App policy and rootless containers are their own work |
| 2b: Input | IBus stack | 15 | Depends on DEsk's Wayland text-input path |
| 3: Security, secrets, sudo | Security P1 plus `sudo-rs` | 22 | PAM, login, and secret changes can lock you out |

The split is 131 + 6 + 15 + 22 = 174. Batch 1 is the largest and the safest. Batch 3 is the smallest and the riskiest.

Workstreams:

- Packaging and CI: manifests, resolution checks, image builds, RPM snapshot refresh, and matrix regeneration. One package PR per batch, then a separate matrix refresh PR.
- Desktop integration: `sudo-rs` and PAM, `oo7` and the portal, IBus session setup, Flatpak policy, and VMM Flatpak permissions. This is where most of the real work is.
- QA and device: fingerprint, TPM, smartcard, FIDO2, U2F, printing, scanning, audio, VPN, and VM tests. Package presence is not enough.
- Docs and decisions: keep D25, the matrix, and the runbooks current. The counts change after every image build.

## Critical path

The login stack is the critical path. `sudo-rs` and `oo7` both touch PAM. Greetd is a separate login change. Do not swap to `sudo-rs` on GDM and then redo it on greetd. Pick the target login stack first, or make the PAM changes login-manager agnostic and test them on both.

The second critical path is DEsk's text-input and virtual-keyboard support. IBus is P1, but if DEsk does not forward those protocols, the packages will not work. Spike that before adding the 15 IBus packages.

The third is the Flatpak VMM app and its permission set. That pilot needs Flatpak and the P2 VM host stack, so it comes later.

## Suggested sequence

1. Spikes first: DEsk text-input, Flatpak VMM app and permissions, `sudo-rs` and `oo7` on a spare image, and rootless Podman, Buildah, and Distrobox. These are small and de-risk the batches.
2. Batch 1: add the 131 packages, build the image, run the headless suite and the safe hardware checks.
3. Matrix refresh: refresh the Meja RPM snapshot, regenerate the TSV, update the doc counts, and run the parity test.
4. Batch 2a: Flatpak and containers. Test one Flatpak app with a file picker and screenshot, plus a rootless container with a mounted directory.
5. Batch 2b: IBus only if the text-input spike passes. Test one language and one framework on a GL/DRM host with a real keyboard.
6. Batch 3: `sudo-rs` and `oo7` on a spare image, with console access and a rollback plan. Test boot, PAM, wheel group, `sudo -i`, `sudo -u`, first-user setup, secret storage, and the portal. Coordinate this with the greetd decision.
7. VMM Flatpak pilot: one app, one tiny guest, shared directory, clipboard or file transfer. Keep the full VM stack out of this pilot.
8. Deferred: PipeWire, Fcitx, full VMs, and the GNOME/GDM identity work.

## Per-batch acceptance and tests

Batch 1:

- Headless boot, session start, package contract, and the existing DEsk tests.
- Resolution check for the full batch.
- Font coverage for Arabic, CJK, math, symbol, and emoji.
- A test print and a basic network check.
- No PAM or login changes.

Batch 2a:

- One Flatpak app with a file picker and a screenshot.
- One rootless container with a mounted directory.
- Podman, Buildah, Distrobox, and Toolbox behavior checked together.

Batch 2b:

- DEsk text-input spike first.
- One language, one framework, and a real keyboard on a GL/DRM host.
- Candidate window, commit, and GTK, Qt, and terminal apps.
- If DEsk lacks the protocol path, stop and file a DEsk feature task.

Batch 3:

- Spare image with console access and a rollback plan.
- Boot, PAM, wheel group, `sudo -i`, `sudo -u`, and first-user setup.
- `oo7` secret storage, portal preference, and a fresh user.
- Test the final login stack, not an intermediate one.

VMM Flatpak pilot:

- One Flatpak VMM app and one tiny guest.
- `/dev/kvm`, the libvirt socket or D-Bus name, disk image paths, and host command access checked in the Flatpak manifest.
- Shared directory, clipboard, and file transfer tested.
- Record the host commands the app needs. Adjust the P2 and P3 split if the app needs a different stack.

## Guardrails

- Do not add all 174 packages in one pull request.
- Do not mix PAM or login changes with a large desktop package batch.
- Do not switch PipeWire in the same change as adding the P1 audio diagnostics.
- Do not enable libvirt or add the full VM stack before the VMM pilot.
- Do not install both IBus and Fcitx.
- Do not treat package presence as functional parity.
- Keep matrix refresh separate from package changes.
- Refresh `docs/matrices/meja-rpms.txt` and regenerate the TSV after every image build.

## Open questions

- Which languages and engines are in the first IBus wave? The matrix assumes Korean, Japanese, and Chinese.
- Which Flatpak VMM app and permission set should the pilot use? The minimum host stack is QEMU/KVM, libvirt, the default network, Virtiofsd, and the guest agent. The app and its Flatpak permissions are not chosen.
- What is the Flatpak app set and remote policy? Flatpak is in scope, but the apps and runtime versions are not chosen.
- What triggers the PipeWire migration? Start with PulseAudio. Revisit with a test that shows a real audio, Bluetooth, or latency need.
- Is the GDM and GNOME dependency stack in scope for removal?
- What is the rollout plan for the sudo swap and oo7? Both are P1, but they need a test image and a rollback plan.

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

Build the image and packages using the existing commands in `AGENTS.md`. Use tmux for long-running builds and keep logs under `build/logs/`.

## Definition of done for the parity push

- Batches 1, 2a, 2b, and 3 are implemented and merged.
- The matrix counts are regenerated and the doc matches the image.
- The headless suite passes.
- The hardware tests pass for fingerprint, TPM, smartcard, printing, scanning, audio, and the VMM pilot.
- The `sudo-rs` and `oo7` changes have a rollback plan and a tested path.
- The IBus pilot passes on the final login stack.
- The handoff is updated with the next open decision.