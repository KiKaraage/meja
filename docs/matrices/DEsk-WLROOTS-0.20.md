# DEsk on wlroots 0.20 — compatibility audit

Status: **done, empirical**. Date: 2026-12-05.
Supersedes the "unknown, probably API changes" note in `TUNAOS-HUMMINGBIRD-WLROOTS.md`.

## Verdict

DEsk **does not build** against wlroots 0.20.2 as-is. It is **15 call sites across 12
distinct APIs, all in `src/wm.c`** — every one of them mechanical except
`wlr_output_state_set_gamma_lut` (night light) and `wlr_xwayland_set_cursor`.
No other translation unit uses a removed symbol.

So the choice is not "0.20 is incompatible" but "0.20 costs a small, bounded
patch series". Details below; recommendation at the end.

## Method (reproducible)

Sources, not release notes:

```
curl -L https://gitlab.freedesktop.org/wlroots/wlroots/-/archive/0.18.3/wlroots-0.18.3.tar.gz
curl -L https://gitlab.freedesktop.org/wlroots/wlroots/-/archive/0.20.2/wlroots-0.20.2.tar.gz
```

Then: generate the `wlr/config.h` + `wlr/version.h` meson templates by hand,
point `-I` at the 0.20.2 include tree, and run a real syntax check of the
compositor TU:

```
gcc -fsyntax-only -std=gnu11 -DWLR_USE_UNSTABLE -DDESK_HAVE_XWAYLAND \
    -Werror=implicit-function-declaration \
    -I<wlroots-0.20.2 include> -I<generated protocol headers> \
    -Iinclude -Isrc $(pkg-config --cflags wayland-server xkbcommon pixman-1 \
    libdrm fontconfig freetype2 cairo pangocairo) src/wm.c
```

Notes on the harness:
- `wayland-protocols` 1.45 and `wayland-scanner` 1.22 here; 0.20 wants the
  `*-enum.h` headers that wayland-scanner ≥ 1.23 emits, so they were generated
  from the XML to match what a wlroots 0.20 install ships. This is harness
  plumbing, not a DEsk issue.
- `xcb-ewmh`/`xcb-icccm` dev headers are absent on this box, so the xcb types
  were stubbed. The `xcb_size_hints_t` / `XCB_ICCCM_*` errors that appear in a
  stub run are **artifacts** and are excluded below.
- `-DDESK_HAVE_XWAYLAND` matters: without it the whole Xwayland block is
  `#ifdef`-ed out and four of the breaks are invisible.

## The breaks

| # | `src/wm.c` | wlroots 0.18 | wlroots 0.20 | fix |
|---|---|---|---|---|
| 1 | 2703 | `wlr_xdg_surface_get_geometry(s, &g)` | removed | read `s->geometry` |
| 2 | 2754 | `wlr_xwayland_surface_set_maximized(s, on)` | `(s, horz, vert)` | pass `on, on` |
| 3 | 2780 | `wlr_xwayland_icccm_input_model(s)` | renamed `wlr_xwayland_surface_icccm_input_model` | rename |
| 4 | 8843, 8845 | `wlr_output_state_set_gamma_lut(st, n, r, g, b)` | removed → `wlr_output_state_set_color_transform(st, tr)` with `wlr_color_transform_init_lut_3x1d()` | rewrite `night_commit()` |
| 5 | 23895 | `wlr_swapchain_acquire(sc, &age)` | `wlr_swapchain_acquire(sc)` | drop the `NULL` |
| 6 | 26912 | `so->pending_commit_damage` | moved into `WLR_PRIVATE` | `so->damage_ring.current` (public, same meaning: current vs. previous buffer) |
| 7 | 26964 | `so->pending_commit_damage` | same | `wlr_scene_output_needs_frame(so)` — public, and its body is exactly DEsk's check plus `gamma_lut_changed` |
| 8 | 31609 | `wlr_surface_accepts_touch(seat, surface)` | `(surface, seat)` | swap args |
| 9 | 32062 | `wlr_surface_accepts_tablet_v2(tablet, surface)` | `(surface, tablet)` | swap args |
| 10 | 34228 | `XDG_TOPLEVEL_CONFIGURE_BOUNDS_SINCE_VERSION` via 0.18's `wlr_xdg_shell.h` → `#include "xdg-shell-protocol.h"` | 0.20 includes `<wayland-protocols/xdg-shell-enum.h>` instead; the scanner macro is no longer transitive | include our generated `xdg-shell-protocol.h` in `wm.c`, or drop the version test |
| 11 | 34792 | `wlr_xwayland_or_surface_wants_focus(s)` | `wlr_xwayland_surface_override_redirect_wants_focus(s)` | rename; bodies are byte-identical, so behaviour is preserved |
| 12 | 34922 | `wlr_xwayland_surface_set_maximized(s, true)` | `(s, horz, vert)` | pass `true, true` |
| 13 | 35208 | `wlr_xwayland_set_cursor(xw, pixels, stride, w, h, hx, hy)` | `wlr_xwayland_set_cursor(xw, buffer, hx, hy)` | wrap the ARGB image in a `wlr_buffer` first |
| 14 | 35768 | `wlr_presentation_create(display, backend)` | `(display, backend, version)` | pass `2` (0.18's presentation version) |
| 15 | 36052 | `ti_mgr->events.text_input` | `events.new_text_input` | rename |

Difficulty: 13 of 15 are one-liners. #4 and #13 need real code (~20 lines and
a buffer wrapper). #10 is a build-plumbing fix, not logic.

### What is *not* broken

Checked and fine on 0.20.2: every wlroots header DEsk includes still exists
(only the build-generated `config.h`/`version.h` are absent from a source tree);
`wlr_scene_output_build_state`, `wlr_output_swapchain_manager`, the scene graph,
`wlr_seat`/`wlr_keyboard`/`wlr_pointer`, layer-shell, xdg-decoration, screencopy,
output-management, idle, data-control and tablet-v2 APIs DEsk touches all
survive. `src/session.c`, `src/lock.c`, `src/clips.c`, `src/orient.c`,
`src/occasion.c`, `src/thing-*.c` use 44 wlroots symbols between them and **none**
of them is removed.

## Behavioural differences that outlive the patch series

1. **The two Xwayland crash workarounds switch off.** `DESK_XWAYLAND_PATCHES`
   is gated `#if WLR_VERSION_MAJOR == 0 && WLR_VERSION_MINOR == 18`
   (`src/wm.c:35160`). Under 0.20 they vanish: the double-`close()` of the X
   socket and the double-destroy of a server that dies before ready.
   `docs/design.md:2060` says to verify those two holes are closed upstream
   before dropping them. **That verification is still outstanding** and is the
   one item here that is a risk, not a chore.
2. **Night light may not work under software rendering.** The gamma LUT becomes
   a colour transform, which needs renderer support; DEsk deliberately still
   supports the pixman path (`docs/design.md` §5). Expect a fallback, not a
   regression, but it needs testing on the pixman path.
3. **0.20 would fix DEsk's screen-sharing hole.** `docs/design.md:1080,1091`:
   on 0.18, `xdg-desktop-portal-wlr` cannot start a screencast at all without
   linux-dmabuf, and per-window capture needs `ext-image-copy-capture`, which
   is 0.19+. On 0.20 both become available. This is the one real *upside* of
   moving, and it is an OS-image-level feature, not a desktop nicety.

## Dependency floors (decides which is cheaper to package)

| | wayland | libdrm | pixman | xkbcommon |
|---|---|---|---|---|
| wlroots 0.18.3 | ≥ 1.23 | ≥ 2.4.122 | ≥ 0.42 | no floor |
| wlroots 0.20.2 | ≥ 1.23 | ≥ 2.4.129 | ≥ 0.42 | ≥ 1.8.0 |

0.18.3 is the easier thing to build on an older base; 0.20.2 needs a newer
libdrm and xkbcommon. The `tunaos-hummingbird` repo already publishes 0.20.2,
which proves the Hummingbird base *can* satisfy those floors — but that repo
carries its own dependency set, so it does not prove the stock base does.

## Recommendation

**Milestone 1: build `wlroots0.18` (0.18.3) ourselves and ship DEsk unpatched.**

- DEsk stays on the only path its author tests; the Xwayland workarounds stay on.
- One spec file, no fork, no patch series to rebase every DEsk release.
- The night light keeps using the plain gamma LUT.
- Cost: one RPM and its `-devel` subpackage.

**Milestone 3: the 0.20 move, as a deliberate experiment.**
The 15-site series above, plus verifying the two Xwayland holes upstream, plus
pixman-path testing for night light. Payoff: working screen sharing and
per-window capture. Do not do this before the image boots.

**Do not** take `tunaos-hummingbird`'s published 0.20.2 RPM for M1 even though
it exists — that trades one spec file for a 15-site fork on day one, and drags
the untested Xwayland path in with it.

## Next check

Probe the actual base image (`quay.io/hummingbird-community/os-minimal`, the
digest Utah pins) for `wayland-server`, `libdrm`, `pixman`, `xkbcommon` and
`libseat` versions. That decides whether 0.18.3 builds against the base as-is
or needs a libdrm bump. No container tooling on this box, so this needs either
`podman run --rm <img> rpm -q …` or the image SBOM.
