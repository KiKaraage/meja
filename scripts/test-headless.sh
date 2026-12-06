#!/usr/bin/env bash
# Headless regression tests for the Meja image.
#
# Usage:
#   scripts/test-headless.sh [--image NAME] [--no-build]
#
# The script checks the 226-package manifest contract on the host, checks the
# installed image contract and desk version, then runs four in-container
# scenarios: boot, interactive (Xwayland, input, screenshot, clipboard), idle
# lock, and the desk-session wrapper with autostart. It prints PASS/FAIL per
# check and exits 0 only when every check passes.
#
# Long container runs go into tmux sessions named meja-headless-* with logs
# under build/logs/. Screenshots go to build/headless/shots/.
#
# Requirements: podman, bash, python3, and gcc with X11/Xtst development
# files. If the host lacks the X11 headers, the meja-build container is used
# as a fallback when it is running.

set -u

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
IMAGE=meja:test
NO_BUILD=0

while [ $# -gt 0 ]; do
    case "$1" in
        --image)
            [ $# -ge 2 ] || { echo "--image needs a name" >&2; exit 2; }
            IMAGE=$2
            shift 2
            ;;
        --no-build)
            NO_BUILD=1
            shift
            ;;
        -h|--help)
            sed -n '2,20p' "$0"
            exit 0
            ;;
        *)
            echo "unknown argument: $1" >&2
            exit 2
            ;;
    esac
done

LOGDIR="$ROOT/build/logs"
OUTDIR="$ROOT/build/headless"
SHOTS="$OUTDIR/shots"
BIN="$ROOT/tests/headless/bin"
mkdir -p "$LOGDIR" "$SHOTS" "$BIN"

HOST_PASS=0
HOST_FAIL=0
SCENARIO_PASS=0
SCENARIO_FAIL=0

pass_host() {
    HOST_PASS=$((HOST_PASS + 1))
    printf '[PASS] %s\n' "$1"
}

fail_host() {
    HOST_FAIL=$((HOST_FAIL + 1))
    printf '[FAIL] %s\n' "$1"
}

run_host() {
    local name=$1
    shift
    local out
    if out=$("$@" 2>&1); then
        pass_host "$name: $(printf '%s' "$out" | tr '\n' ' ')"
    else
        fail_host "$name: $(printf '%s' "$out" | tr '\n' ' ')"
    fi
}

need() {
    command -v "$1" >/dev/null 2>&1
}

for tool in podman python3; do
    if ! need "$tool"; then
        echo "missing required tool: $tool" >&2
        exit 2
    fi
done

if ! podman image exists "$IMAGE" >/dev/null 2>&1; then
    echo "image $IMAGE not found. Build it with:" >&2
    echo "  podman build -t meja:test ." >&2
    exit 2
fi

# Build the tiny X11 input probe. It is a test binary, not a package and not
# part of the runtime image. The host build is preferred because it needs no
# container; the meja-build container is the fallback.
build_xwayland_client() {
    local src="$ROOT/tests/headless/xwayland-input.c"
    local out="$BIN/xwayland-input"
    if [ -x "$out" ] && [ "$src" -ot "$out" ]; then
        echo "using existing $out"
        return 0
    fi
    if need gcc && pkg-config --exists x11 xtst 2>/dev/null; then
        gcc -O2 -o "$out" "$src" $(pkg-config --cflags --libs x11 xtst) \
            && chmod +x "$out"
        [ -x "$out" ] && echo "built $out" && return 0
        return 1
    fi
    if podman container exists meja-build >/dev/null 2>&1 \
        && podman exec meja-build test -x /usr/bin/gcc >/dev/null 2>&1; then
        podman exec meja-build gcc -O2 -o /work/meja/tests/headless/bin/xwayland-input \
            /work/meja/tests/headless/xwayland-input.c -lX11 -lXtst \
            && echo "built $out with meja-build" && return 0
        return 1
    fi
    echo "cannot build the X11 input probe: install gcc with X11/Xtst devel, or start the meja-build container" >&2
    return 1
}

check_manifest() {
    local out
    out=$(python3 "$ROOT/scripts/verify-rpm-contract.py" --check \
        "$ROOT/packages/base.toml" "$ROOT/packages/meja.toml" 2>&1) || {
        printf '%s\n' "$out"
        return 1
    }
    printf '%s\n' "$out" | grep -q 'validated 226 contract packages' \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out" | grep -q 'documented as unavailable: 0' \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out" | tr '\n' ' '
}

check_install_manifest() {
    local out
    out=$(python3 "$ROOT/scripts/install-packages.py" --check \
        "$ROOT/packages/base.toml" "$ROOT/packages/meja.toml" 2>&1) || {
        printf '%s\n' "$out"
        return 1
    }
    printf '%s\n' "$out" | grep -q 'validated 226 contract packages' \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out" | grep -q 'documented as unavailable: 0' \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out" | tr '\n' ' '
}

check_image_verifier() {
    local out
    out=$(podman run --rm --network=none "$IMAGE" bash -lc \
        '/usr/local/libexec/meja-verify-rpm-contract /usr/share/meja/base.toml /usr/share/meja/meja.toml' 2>&1) \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out" | grep -q 'verified 226 contract packages and the DEsk session files' \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out"
}

check_image_version() {
    local out
    out=$(podman run --rm --network=none "$IMAGE" /usr/bin/desk --version 2>&1) \
        || { printf '%s\n' "$out"; return 1; }
    [ "$out" = "DEsk v0.2.2 (BETA)" ] || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out"
}

run_scenario() {
    local mode=$1
    local log="$LOGDIR/headless-$mode.log"
    local tmux="meja-headless-$$-${mode}"
    local cmd=(podman run --rm --network=none
        -v "$SHOTS:/shots"
        -v "$BIN:/testbin:ro"
        -v "$ROOT/tests/headless/config:/testconfig:ro"
        -v "$ROOT/tests/headless:/tests:ro"
        "$IMAGE" bash /tests/scenario.sh "$mode")

    : > "$log"
    local used_tmux=0
    if need tmux && [ "${MEJA_NO_TMUX:-0}" != 1 ]; then
        tmux kill-session -t "$tmux" 2>/dev/null || true
        local cmdstr
        printf -v cmdstr '%q ' "${cmd[@]}"
        if tmux new-session -d -s "$tmux" \
            "cd $(printf '%q' "$ROOT") && $cmdstr >> $(printf '%q' "$log") 2>&1"; then
            used_tmux=1
            local end=$((SECONDS + 180))
            while tmux has-session -t "$tmux" 2>/dev/null && [ "$SECONDS" -lt "$end" ]; do
                sleep 0.5
            done
            if tmux has-session -t "$tmux" 2>/dev/null; then
                printf 'SCENARIO TIMEOUT: %s\n' "$mode" >>"$log"
                tmux kill-session -t "$tmux" 2>/dev/null || true
            fi
            tmux kill-session -t "$tmux" 2>/dev/null || true
        fi
    fi
    if [ "$used_tmux" -eq 0 ]; then
        if ! timeout 180 "${cmd[@]}" >>"$log" 2>&1; then
            printf 'SCENARIO ERROR or timeout: %s\n' "$mode" >>"$log"
        fi
    fi

    if [ -f "$SHOTS/desk.log" ]; then
        cp "$SHOTS/desk.log" "$LOGDIR/headless-$mode-desk.log" || true
        rm -f "$SHOTS/desk.log"
    fi
    printf '\n--- scenario %s (log: %s/headless-%s.log) ---\n' \
        "$mode" "${LOGDIR#$ROOT/}" "$mode"
    if [ -f "$LOGDIR/headless-$mode-desk.log" ]; then
        printf '  DEsk log: %s/headless-%s-desk.log\n' \
            "${LOGDIR#$ROOT/}" "$mode"
    fi
    sed 's/^/  /' "$log"
    if grep -q '^RESULT PASS' "$log" && ! grep -qE '^CHECK [^ ]+ FAIL( |$)' "$log"; then
        printf '[PASS] scenario %s\n' "$mode"
        SCENARIO_PASS=$((SCENARIO_PASS + 1))
    else
        printf '[FAIL] scenario %s\n' "$mode"
        SCENARIO_FAIL=$((SCENARIO_FAIL + 1))
    fi
}

printf '== Meja headless test ==\n'
printf 'image: %s\n' "$IMAGE"
printf 'logs:  %s\n' "$LOGDIR"
printf '\n'

if [ "$NO_BUILD" -eq 0 ]; then
    run_host build-xwayland-client build_xwayland_client
else
    if [ -x "$BIN/xwayland-input" ]; then
        pass_host "build-xwayland-client: using the existing test binary"
    else
        fail_host "build-xwayland-client: no test binary and --no-build was given"
    fi
fi

run_host manifest-contract check_manifest
run_host install-contract check_install_manifest
run_host image-verifier check_image_verifier
run_host image-version check_image_version

run_scenario boot
run_scenario interactive
run_scenario idle
run_scenario session

printf '\n== Known headless limits ==\n'
cat <<'EOF'
- ScreenCast is not tested and is not claimed to work. A pixman renderer
  has no linux-dmabuf, and xdg-desktop-portal-wlr 0.9.0 needs linux-dmabuf
  for its screencast path. A positive ScreenCast test needs a GL/DRM host.
- Locked-screen visual capture is not tested. grim is denied on the locked
  output. The idle-lock check asserts DEsk's lock and dark log lines.
- A real seat, keyboard, and mouse are not exercised. The input check is an
  X11 XTest key probe through Xwayland; it does not test the compositor
  seat's keyboard path.
- The lock screen itself is not visually captured. The lock transition is
  asserted from DEsk's log lines.
EOF

printf '\n== Summary ==\n'
printf 'Host checks: %d passed, %d failed\n' "$HOST_PASS" "$HOST_FAIL"
printf 'Scenarios:   %d passed, %d failed\n' "$SCENARIO_PASS" "$SCENARIO_FAIL"
if [ "$HOST_FAIL" -eq 0 ] && [ "$SCENARIO_FAIL" -eq 0 ]; then
    printf 'OVERALL: PASS\n'
    exit 0
fi
printf 'OVERALL: FAIL\n'
exit 1