# AGENTS.md

This repo builds Meja, an OS image based on Project Hummingbird (quay.io/hummingbird-community/os-minimal) that runs DEsk 0.2.2 on wlroots 0.18.3. Read `docs/decisions.md` and `docs/glossary.md` before changing package choices or architecture. Check `projectbluefin/utah` for how the image behaves + `projectbluefin/utah-packages` for desktop-neutral packages. Prefer Utah or TunaOS OCI as package sources. Avoid Fedora runtime packages.

## Rules

- Treat a seamless Utah-to-Meja migration as a first-class goal.
- Sign only when the image is ready for daily driving.
- No em dashes (U+2014): Use colon, semicolon, comma, parentheses, or rewrite.
- No hard-wrapped Markdown document.
- Write prose in Simplified Technical English. Use short sentences. One idea per sentence. Use common words. Define acronyms on first use.
- Use tmux for long-running processes. Start a named session, keep the log in `build/logs/`, and detach cleanly.
- Keep the runtime image to Hummingbird, `projectbluefin/utah-packages`, and the Meja packages OCI. Disable build-time repositories after the install transaction.
- Do not enable Fedora repositories in the runtime image.
- Keep commits atomic by scope. Record the reason in the commit body or in `docs/decisions.md`.
- Do not commit RPM files or `repo/repodata`. Build Meja packages from source in the build container. TTF/OTF fonts are allowed to be committed if the OFL license is included.
- Do not claim screen sharing works on a pixman or headless desk. wlroots 0.18 needs linux-dmabuf for ScreenCast. Use a GL/DRM host for the positive test.

## Build and check

Use the existing `meja-build` container for RPMBUILD work. It has the toolchain; it may not have network or every devel package.

```sh
# inside the build container, with /work/meja bound to this repo
packaging/build.sh

# build the local packages OCI and the runtime image
podman build -t meja-packages:latest -f packaging/meja-packages.Containerfile .
podman build -t meja:test .

# check the manifest without building
python3 scripts/verify-rpm-contract.py --check packages/base.toml packages/meja.toml
python3 scripts/install-packages.py --check packages/base.toml packages/meja.toml
./scripts/test-utah-parity.sh
```

The image must verify 250 contract packages and 0 unavailable. Update these numbers when the manifest changes.

## Runtime tests

Use headless DEsk for fast checks:

```sh
podman run --rm --network=none -v /tmp/shots:/shots meja:test bash -lc '
  mkdir -p /tmp/runtime && chmod 700 /tmp/runtime
  export XDG_RUNTIME_DIR=/tmp/runtime
  desk --headless --size 1280x800 --screenshot /shots/desk.png --delay 10000 --exit-after-screenshot
'
```

Run the automated headless regression suite:

    ./scripts/test-headless.sh

It checks the 250-package contract and the Utah parity matrix, reads the image facts for the no-gdm login path, the oo7 PAM wiring, and the portal drop-in, and boots `meja:test` under pixman for Xwayland, X11 and image clipboard, idle lock, session autostart, screenshots, PAM authentication, the oo7 Secret Service and keyring migration, and portal backend selection. It prints PASS/FAIL/SKIP per check and a skip always names its reason. The full check list, the stubs, and the known limits are in `docs/headless-suite-map.md` and `docs/headless-testing.md`. The suite keeps tmux sessions and logs under `build/logs/`.

For screen sharing, start a session bus, PipeWire, and `xdg-desktop-portal`, then call the ScreenCast portal. The pixman/headless result is a known limit. Do not claim ScreenCast works headless. See `docs/headless-testing.md` and `docs/decisions.md` D16.

## See also

- `docs/decisions.md` - hard-to-reverse choices and why.
- `docs/rpm-signing.md` - release signing runbook.
- `docs/glossary.md` - project terms.
- `docs/buildlog.md` - build history, failures, and fixes.
- `docs/headless-testing.md` - headless test harness, checks, and limits.
- `docs/headless-suite-map.md` - the per-check coverage map and the stubs with reasons.
- `tests/headless/suite-map.toml` - the machine-readable suite map.
- `docs/oo7-switch.md` - the oo7 Secret Service switch, how it was tested, and its limits.
- `.agents/skills/meja-spare-disk-boot/SKILL.md` - spare-disk QEMU boot and login test workflow.
- `.agents/skills/meja-headless-testing/SKILL.md` - automated pixman/headless DEsk regression workflow.
- `.agents/skills/meja-headless-limits/SKILL.md` - what headless passes prove, the limits, and when to escalate.
- `handoff.md` - current Utah parity implementation handoff, work division, and next steps.
- `docs/matrices/UTAH-PARITY.md` - Utah non-GNOME parity matrix and gap plan.
- `docs/matrices/DEsk-WLROOTS-0.20.md` - wlroots 0.20 audit.
