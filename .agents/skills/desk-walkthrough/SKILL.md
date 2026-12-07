---
name: desk-walkthrough
description: Use when building, checking, or regenerating the auto-updated DEsk walkthrough in the Meja repo. Covers the feature list, captured frames, the page builder, consistency checks, freshness, and the honest gaps.
---

# Meja DEsk walkthrough workflow

Use this skill for `docs/walkthrough.md`, `docs/walkthrough.tsv`, the frames under `docs/walkthrough/`, and `scripts/meja-walkthrough`. The walkthrough is the DEsk feature page for Meja. It is built from frames that the `meja:test` image produces on this host. No seat, keyboard, or GPU is needed for the captured frames.

Terms such as DEsk, Xwayland, ScreenCast, and linux-dmabuf are defined in `docs/glossary.md`.

## When to use

- After changing `docs/walkthrough.tsv` or adding a feature to the page.
- After rebuilding `meja:test`, when the frames need to be regenerated.
- When the walkthrough page or a frame is stale and must be refreshed.
- Before claiming a feature is shown in the walkthrough.
- When deciding whether a feature can be captured here or needs a human display.

## Facts

- The page is `docs/walkthrough.md`. The feature list is `docs/walkthrough.tsv`.
- Frames are PNG files in `docs/walkthrough/`, resized to 900 px wide.
- `docs/walkthrough/manifest.json` records the SHA-256, byte count, and producer of each frame, plus the image ID and the capture input hash of the capture run.
- The manifest is the freshness pin. A frame is `CURRENT` only when the checked-in bytes match the recorded hash AND the recorded image ID and capture inputs match the expected identity. Without a manifest every frame is `STALE`.
- The two producers are `desk-preview` (renders the desk assets with no compositor) and a short live `desk --headless` session captured with `grim`.
- The spare-disk greeter frame is copied from `build/logs/greeter-e2e.png`. It is not produced by the automatic capture. It is a real capture from a QEMU TCG boot, but no human login is claimed. After the GNOME removal (D31) it comes from the `21ade72b6093` boot, and `build/logs/greeter-e2e-pre-gnome.png` keeps the `505185388c8a` capture for comparison.
- Four entries are deliberately not captured: the clock, the drawer, the on-screen keyboard, and ScreenCast. Do not fake a frame for these.

## Prerequisites

- A built `meja:test` image. Use `--image` with another name when needed. The checked-in frames are pinned to the image ID in `docs/walkthrough/manifest.json`; the current pin is `21ade72b6093`. After a rebuild or a tree change, run `capture` and `build` again.
- `podman`, `bash`, `python3`, `tmux`, and Pillow on the host.
- `tests/headless/bin/xwayland-input` built for the X11 frame. `scripts/test-headless.sh` builds it.
- `build/logs/greeter-e2e.png` for the greeter frame. Copy it from the spare-disk boot evidence if it is missing. The image ID in the manifest must match the image the frames came from, so a rebuilt image makes every frame STALE until `capture` and `build` run again.
- The contact sheets use an input size that this host can render, and the producer writes a larger sheet from it. The workable pairs are calendar `5120x1800` to `20480x5400`, agenda `5120x3200` to `10240x6400`, memo `5760x1600` to `17280x3200`, book `5120x3200` to `10240x6400`, lock `5120x1800` to `10240x2700`, and boot `5120x800` to `10240x800`. The full calendar sheet is `81920x21600` and the full memo sheet is `34560x6400`; neither fits the 7.6 GiB host memory, so these inputs are a stated limit, not the native sheet size.

## Run the workflow

All long commands go in a named tmux session with a log under `build/logs/`. Never run a capture or image build in the foreground.

1. Capture frames into the staging directory:

   ```sh
   tmux new-session -d -s meja-walkthrough \
     "cd $PWD && ./scripts/meja-walkthrough capture > build/logs/walkthrough-capture.log 2>&1"
   ```

   Wait for the session to end, then read `build/logs/walkthrough-capture.log`. A good run ends with `capture done (fail=0)` and `captured 15 frames`. The greeter is not captured, so the 15 staged frames plus the greeter copy in the next step make 16 docs frames. The wrapper uses one container and a warm `build/walkthrough-cache`, so the room bake happens once. The first run can take a few minutes.

2. Build the checked-in frames, page, and manifest:

   ```sh
   ./scripts/meja-walkthrough build
   ```

   This resizes the staged frames to 900 px, copies the greeter frame, rewrites the manifest with the image ID and tree, and writes the page.

3. Check consistency and freshness:

   ```sh
   ./scripts/meja-walkthrough check
   ```

   This compares the generated page with `docs/walkthrough.md`, checks every kept frame exists, checks its size against the manifest, checks its hash against the manifest, and then runs `freshness`. A good run ends with `freshness 16/16 current`.

4. Commit the feature list, page, frames, and manifest together. Record the reason in the commit body. The image is not changed by this workflow.

## Subcommands

- `capture`: produce staging frames from the image. Uses tmux automatically and writes `build/logs/walkthrough-capture.log`.
- `build`: resize staged frames, copy the greeter frame, write the page and manifest.
- `page`: write the markdown page only. Use this after editing captions in the TSV, without rebuilding frames.
- `check`: page diff, frame existence, sizes, hashes, and freshness.
- `freshness [--expect-image ID] [--expect-tree T]`: print `CURRENT`, `STALE`, or `MISSING` per frame and exit 1 unless every kept frame is current.

## Feature list format

`docs/walkthrough.tsv` is tab separated with columns `id`, `section`, `title`, `caption`, `source`, `capture`, `size`, `in_size`, `status`.

- `id` is the frame file name base and the manifest key.
- `section` groups entries in the page.
- `title` and `caption` are prose shown on the page.
- `source` is `preview:<flags>` for `desk-preview`, `live:<runbook-key>` for a live session, `spare-disk` for the greeter, or empty for a not-captured entry.
- `capture` is `capture`, `spare-disk`, or `manual`.
- `size` is the producer output size. `check` uses it to verify the aspect of the checked-in 900 px frame.
- `in_size` is the `-s` argument for `desk-preview`, or the live session size. `capture` passes it to the producer.
- `status` is `kept` for a real frame or `not-captured` for an honest gap.

`size` and `in_size` are equal for a simple frame, such as `1280x800`. They differ for a contact sheet: the producer writes a larger sheet than the input, and the shape depends on the sheet layout. A `not-captured` row uses `not-captured` in both columns. The clock row is the one exception: it reuses the desk preview size `1280x800` because it is the same preview.

`tests/walkthrough/capture.tsv` is generated from the TSV by `capture`. Its size column is the `in_size` value. Do not edit it by hand.

## Adding a feature

1. Decide whether a repeatable frame exists. Use `desk-preview --help` for a rendered state. Use a short live session for an app window.
2. Add one row to `docs/walkthrough.tsv`. Write a short Simplified Technical English caption. Do not claim interaction a still image cannot show. Set `in_size` to the input the producer takes and `size` to the output it writes; check the staged frame with `file` before you trust the aspect.
3. If the feature needs a new live runbook step, add it to `read_runbook` in `tests/walkthrough/capture.sh`. Always end a live runbook with a `shot` step; without it `grim` is never called.
4. Capture, build, check. Inspect the frame before committing.
5. If the feature needs a human display, a real keyboard, or a GL/DRM host, add a `not-captured` row instead. State the reason in the caption.

## Failure playbook

- `capture done (fail=1)`: read `build/walkthrough/frames/frames/capture.log`. A missing `live ... ok` line usually means the runbook has no `shot` step. `failed to create display` means `WAYLAND_DISPLAY` or `XDG_RUNTIME_DIR` was not exported for `grim`.
- `0/16 frames`: check that the host wrapper reads `$STAGING/frames`, not `$STAGING`. The container writes to `/out/frames`.
- `no manifest.json` or `every frame is STALE`: run `build`. The manifest is written by `build`, not `capture`.
- `size mismatch` in `check`: the staged frame has a different size than the TSV `size` column. Run `file` on the staged frame, set `size` to the real output, keep `in_size` as the input you passed to the producer, then rebuild.
- `page is stale`: run `scripts/meja-walkthrough page` and commit the regenerated page.
- `hash mismatch`: the frame was edited after the manifest was written. Run `build` or restore the frame.
- `image mismatch` in `freshness`: the frames were captured from a different image. Recapture against the current `meja:test`.
- `tree mismatch` in `freshness`: the repo changed after the frames were captured. This is expected after a commit. Recapture, build, and commit the new manifest in the same commit as the tree it records.

## Honest gaps

- The walkthrough shows still frames. It does not prove that clicking, dragging, or keyboard shortcuts work. `scripts/test-headless.sh` covers the automated behaviour checks.
- The drawer, the on-screen keyboard, and ScreenCast have no frames. ScreenCast needs linux-dmabuf from a GL/DRM host.
- A human graphical login, first-user setup, a portal app-id read, a bootc-deployed disk, and live rollback are not shown. Do not add frames for these until they are actually run.
- The greeter frame proves that gtkgreet renders on the spare-disk boot. It is not a login.
- There is no CI run id, no multi-stage artifact bundle, and no signed media receipt. The freshness pin is the image ID and the capture input hash. This is the safe subset of the tuna pattern, documented in `docs/walkthrough.md`.

See `docs/walkthrough.md`, `docs/walkthrough.tsv`, `docs/headless-testing.md`, and `AGENTS.md` for the rules.
