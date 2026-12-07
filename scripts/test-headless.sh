#!/usr/bin/env bash
# Headless regression tests for the Meja image.
#
# Usage:
#   scripts/test-headless.sh [--image NAME] [--no-build] [--no-optional]
#                            [--only NAME]... [--list] [--map]
#
# The suite has three groups:
#   host      manifest, parity, image contents, and the suite-map check
#   image     the image facts: the no-gdm login path, the oo7 PAM wiring,
#             and the portal drop-in
#   scenario  boot, interactive, idle, and session (required), then pam and
#             portal (optional)
#
# It prints PASS, FAIL, or SKIP per check. A SKIP always prints its reason.
# It exits 0 only when every check passed and the suite map matched the run.
#
# The check list, what each check proves, and the stubs are in
# docs/headless-suite-map.md and tests/headless/suite-map.toml.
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
NO_OPTIONAL=0
ONLY=()
ACTION=run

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
        --no-optional)
            NO_OPTIONAL=1
            shift
            ;;
        --only)
            [ $# -ge 2 ] || { echo "--only needs a name" >&2; exit 2; }
            ONLY+=("$2")
            shift 2
            ;;
        --list)
            ACTION=list
            shift
            ;;
        --map)
            ACTION=map
            shift
            ;;
        -h|--help)
            sed -n '2,29p' "$0"
            exit 0
            ;;
        *)
            echo "unknown argument: $1" >&2
            exit 2
            ;;
    esac
done

HOST_PASS=0
HOST_FAIL=0
HOST_SKIP=0
SCEN_PASS=0
SCEN_FAIL=0
SCEN_SKIP=0
FAILED=()

need() {
    command -v "$1" >/dev/null 2>&1
}

# --list and --map do not need the image.
if [ "$ACTION" = list ]; then
    python3 "$ROOT/scripts/headless-suite-map.py" --list
    exit $?
fi
if [ "$ACTION" = map ]; then
    python3 "$ROOT/scripts/headless-suite-map.py" --check
    printf '\n== Checks ==\n'
    python3 "$ROOT/scripts/headless-suite-map.py" --list
    printf '\n== Stubs (not implemented; each names the blocker) ==\n'
    python3 "$ROOT/scripts/headless-suite-map.py" --stubs
    exit $?
fi

# A real run writes and clears its logs. --list and --map above leave them alone.
LOGDIR="$ROOT/build/logs"
OUTDIR="$ROOT/build/headless"
SHOTS="$OUTDIR/shots"
BIN="$ROOT/tests/headless/bin"
FIXTURE="$ROOT/tests/headless/fixtures/legacy-keyring"
HOSTLOG="$LOGDIR/headless-host.log"
mkdir -p "$LOGDIR" "$SHOTS" "$BIN"
: >"$HOSTLOG"
# Stale image facts from an earlier run must not be counted twice.
rm -f "$LOGDIR/headless-image-facts.log"

selected() {
    # No --only list means everything runs.
    [ ${#ONLY[@]} -eq 0 ] && return 0
    local want
    for want in "${ONLY[@]}"; do
        [ "$want" = "$1" ] && return 0
    done
    return 1
}

pass_host() {
    HOST_PASS=$((HOST_PASS + 1))
    printf '[PASS] %s\n' "$1"
    printf '[PASS] %s\n' "$1" >>"$HOSTLOG"
}

fail_host() {
    HOST_FAIL=$((HOST_FAIL + 1))
    FAILED+=("$1")
    printf '[FAIL] %s\n' "$1"
    printf '[FAIL] %s\n' "$1" >>"$HOSTLOG"
}

skip_host() {
    HOST_SKIP=$((HOST_SKIP + 1))
    printf '[SKIP] %s\n' "$1"
    printf '[SKIP] %s\n' "$1" >>"$HOSTLOG"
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

# Build one tiny X11 test probe. Probes are test binaries, not packages and
# not part of the runtime image. The host build is preferred because it needs
# no container; the meja-build container is the fallback.
build_probe() {
    local name=$1 pkgs=$2 libs=$3
    local src="$ROOT/tests/headless/$name.c"
    local out="$BIN/$name"
    if [ -x "$out" ] && [ "$src" -ot "$out" ]; then
        echo "$name: using existing binary"
        return 0
    fi
    if need gcc && pkg-config --exists $pkgs 2>/dev/null; then
        gcc -O2 -o "$out" "$src" $(pkg-config --cflags --libs $pkgs) \
            && chmod +x "$out"
        [ -x "$out" ] && echo "$name: built from source" && return 0
        return 1
    fi
    if podman container exists meja-build >/dev/null 2>&1 \
        && podman exec meja-build test -x /usr/bin/gcc >/dev/null 2>&1; then
        podman exec meja-build gcc -O2 -o "/work/meja/tests/headless/bin/$name" \
            "/work/meja/tests/headless/$name.c" $libs \
            && echo "$name: built with meja-build" && return 0
        return 1
    fi
    echo "cannot build $name: install gcc with the X11 devel files, or start the meja-build container" >&2
    return 1
}

# Build both X11 probes: the input client and the clipboard probe.
build_x11_probes() {
    local failed=0
    build_probe xwayland-input "x11 xtst" "-lX11 -lXtst" || failed=1
    build_probe x11clip "x11" "-lX11" || failed=1
    [ "$failed" -eq 0 ] || return 1
}

check_manifest() {
    local out
    out=$(python3 "$ROOT/scripts/verify-rpm-contract.py" --check \
        "$ROOT/packages/base.toml" "$ROOT/packages/meja.toml" 2>&1) || {
        printf '%s\n' "$out"
        return 1
    }
    printf '%s\n' "$out" | grep -q 'validated 250 contract packages' \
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
    printf '%s\n' "$out" | grep -q 'validated 250 contract packages' \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out" | grep -q 'documented as unavailable: 0' \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out" | tr '\n' ' '
}

check_parity() {
    local out
    out=$(bash "$ROOT/scripts/test-utah-parity.sh" 2>&1) || {
        printf '%s\n' "$out"
        return 1
    }
    printf '%s\n' "$out" | grep -q 'PASS: Utah parity matrix' \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out" | tr '\n' ' '
}

check_image_verifier() {
    local out
    out=$(podman run --rm --network=none "$IMAGE" bash -lc \
        '/usr/local/libexec/meja-verify-rpm-contract /usr/share/meja/base.toml /usr/share/meja/meja.toml' 2>&1) \
        || { printf '%s\n' "$out"; return 1; }
    printf '%s\n' "$out" | grep -q 'verified 250 contract packages and the DEsk session files' \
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

# Collect the image facts and judge them. The facts file and its CHECK lines
# are kept as logs, so --check-run can compare the run against the suite map.
check_image_facts() {
    local facts="$LOGDIR/headless-image-facts.log"
    local out
    out=$(podman run --rm --network=none -v "$ROOT/tests/headless:/tests:ro" \
        "$IMAGE" bash /tests/image-facts.sh 2>&1) || {
        printf '%s\n' "$out" | tail -5
        return 1
    }
    printf '%s\n' "$out" >"$facts"
    local judged
    judged=$(python3 "$ROOT/tests/headless/check-image-facts.py" "$facts" 2>&1) || {
        printf '%s\n' "$judged" >>"$facts"
        printf '%s\n' "$judged" | tail -20
        return 1
    }
    # Keep the judged CHECK lines next to the facts, so --check-run can match
    # the run against the suite map.
    printf '%s\n' "$judged" >>"$facts"
    printf '%s\n' "$judged" | tr '\n' ' '
}

check_suite_map() {
    local out
    out=$(python3 "$ROOT/scripts/headless-suite-map.py" --check 2>&1) || {
        printf '%s\n' "$out"
        return 1
    }
    printf '%s\n' "$out"
}

run_scenario() {
    local mode=$1
    local optional=${2:-0}
    local log="$LOGDIR/headless-$mode.log"
    local tmux="meja-headless-$$-${mode}"
    local mounts=(-v "$SHOTS:/shots" -v "$BIN:/testbin:ro"
        -v "$ROOT/tests/headless/config:/testconfig:ro"
        -v "$ROOT/tests/headless:/tests:ro")
    [ -d "$FIXTURE" ] && mounts+=(-v "$FIXTURE:/fixture:ro")
    local script=/tests/scenario.sh
    case "$mode" in
        pam) script=/tests/pam-secret.sh ;;
        portal) script=/tests/portal.sh ;;
    esac
    local cmd=(podman run --rm --network=none "${mounts[@]}"
        "$IMAGE" bash "$script" "$mode")

    : >"$log"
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
        SCEN_PASS=$((SCEN_PASS + 1))
    elif grep -q '^RESULT SKIP' "$log"; then
        local reason
        reason=$(grep -m1 '^SKIP ' "$log" | cut -c6-)
        printf '[SKIP] scenario %s: %s\n' "$mode" "${reason:-no reason given}"
        SCEN_SKIP=$((SCEN_SKIP + 1))
    else
        printf '[FAIL] scenario %s\n' "$mode"
        SCEN_FAIL=$((SCEN_FAIL + 1))
        FAILED+=("scenario-$mode")
    fi
}

printf '== Meja headless test ==\n'
printf 'image: %s\n' "$IMAGE"
printf 'logs:  %s\n' "$LOGDIR"
printf '\n'

if selected build-x11-probes || selected host; then
    if [ "$NO_BUILD" -eq 0 ]; then
        run_host build-x11-probes build_x11_probes
    else
        if [ -x "$BIN/xwayland-input" ] && [ -x "$BIN/x11clip" ]; then
            pass_host "build-x11-probes: using the existing test binaries"
        else
            fail_host "build-x11-probes: a test binary is missing and --no-build was given"
        fi
    fi
elif [ "$NO_BUILD" -eq 0 ]; then
    # A scenario selection still needs the probes. Build them without a
    # check line; only the host selection reports the build as a check.
    build_x11_probes >/dev/null 2>&1 || true
fi

if selected manifest-contract || selected host; then
    run_host manifest-contract check_manifest
fi
if selected install-contract || selected host; then
    run_host install-contract check_install_manifest
fi
if selected parity-matrix || selected host; then
    run_host parity-matrix check_parity
fi
if selected image-verifier || selected host; then
    run_host image-verifier check_image_verifier
fi
if selected image-version || selected host; then
    run_host image-version check_image_version
fi
if selected image-facts || selected host; then
    run_host image-facts check_image_facts
fi
if selected suite-map || selected host; then
    run_host suite-map check_suite_map
fi

for mode in boot interactive idle session; do
    if selected "$mode" || [ ${#ONLY[@]} -eq 0 ]; then
        run_scenario "$mode" 0
    fi
done
for mode in pam portal; do
    [ "$NO_OPTIONAL" -eq 1 ] && continue
    if selected "$mode" || [ ${#ONLY[@]} -eq 0 ]; then
        run_scenario "$mode" 1
    fi
done

printf '\n== Known headless limits (stubs) ==\n'
python3 "$ROOT/scripts/headless-suite-map.py" --stubs \
    | sed 's/^/  /'

printf '\n== Summary ==\n'
printf 'Host checks: %d passed, %d failed, %d skipped\n' \
    "$HOST_PASS" "$HOST_FAIL" "$HOST_SKIP"
facts_line=$(grep -m1 '^FACTS ' "$LOGDIR/headless-image-facts.log" 2>/dev/null || true)
if [ -n "$facts_line" ]; then
    printf 'Image facts: %s\n' "${facts_line#FACTS }"
fi
printf 'Scenarios:   %d passed, %d failed, %d skipped\n' \
    "$SCEN_PASS" "$SCEN_FAIL" "$SCEN_SKIP"

# The full run must match the suite map. A partial run (--only) cannot, so it
# reports the checks it ran without judging coverage.
if [ ${#ONLY[@]} -eq 0 ]; then
    map_logs=("$HOSTLOG")
    for mode in boot interactive idle session pam portal; do
        [ -f "$LOGDIR/headless-$mode.log" ] && map_logs+=("$LOGDIR/headless-$mode.log")
    done
    [ -f "$LOGDIR/headless-image-facts.log" ] && map_logs+=("$LOGDIR/headless-image-facts.log")
    if ! python3 "$ROOT/scripts/headless-suite-map.py" --check-run "${map_logs[@]}"; then
        FAILED+=("suite-map-run")
    fi
fi

if [ "$HOST_FAIL" -eq 0 ] && [ "$SCEN_FAIL" -eq 0 ] && [ ${#FAILED[@]} -eq 0 ]; then
    printf 'OVERALL: PASS\n'
    exit 0
fi
printf 'OVERALL: FAIL\n'
exit 1
