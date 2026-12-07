#!/usr/bin/env bash
# Capture one walkthrough frame set inside the meja:test image.
#
# Usage (inside the container):
#   bash capture.sh MANIFEST_TSV OUTDIR
#
# The host harness (scripts/meja-walkthrough) runs this in a single container
# with a warm XDG_CACHE_HOME, so the room bake happens once for the whole set.
# Each manifest state is one desk-preview flag set (rendered, no compositor).
# States that need a live compositor run a short desk session instead, with
# fixed waits, so the frames are repeatable.
#
# Manifest columns (tab separated):
#   id    kind    in_size    source
#
# in_size is the -s argument for desk-preview, or the live session size.
# It is a capture input, not the producer output size.
#
# kind is one of:
#   preview   desk-preview with the source flag set (source may be empty).
#   live      a live desk session; the source is a runbook key handled below.
#   binary    a static binary asset from the image (source is the image path).
#
# The script writes OUTDIR/<id>.png plus a capture log. It never writes
# outside OUTDIR.
set -u

MANIFEST=${1:-}
OUTDIR=${2:-}
[ -n "$MANIFEST" ] && [ -f "$MANIFEST" ] || { echo "capture.sh: no manifest" >&2; exit 2; }
[ -n "$OUTDIR" ] || { echo "capture.sh: no output dir" >&2; exit 2; }
mkdir -p "$OUTDIR"

export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/tmp/rt-top}
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
export XDG_CACHE_HOME=${XDG_CACHE_HOME:-/tmp/cache-top}
mkdir -p "$XDG_CACHE_HOME"

LOG="$OUTDIR/capture.log"
: > "$LOG"
say() { printf '%s %s\n' "$(date -u +%H:%M:%S)" "$*" | tee -a "$LOG"; }

read_runbook() {
    local key=$1
    case "$key" in
        desk) echo "shot" ;;
        calculator) echo "ctl:calculator"; echo "shot" ;;
        notepad) echo "launch:desk-notepad"; echo "shot" ;;
        settings) echo "launch:desk-settings"; echo "shot" ;;
        index) echo "launch:desk-index"; echo "shot" ;;
        x11) echo "trigger"; echo "shot" ;;
        *) echo "" ;;
    esac
}

wait_log() {
    local pattern=$1 timeout=$2 file=$3
    local n=0 max=$((timeout * 5))
    while [ "$n" -lt "$max" ]; do
        grep -Fq -- "$pattern" "$file" 2>/dev/null && return 0
        sleep 0.2
        n=$((n + 1))
    done
    return 1
}

DESK_LOG=/tmp/desk-top.log
start_session() {
    local size=$1
    : > "$DESK_LOG"
    export DESK_SESSION=1
    desk --headless --size "$size" >>"$DESK_LOG" 2>&1 &
    DESK_PID=$!
    export WAYLAND_DISPLAY=wayland-0
    export DISPLAY=:0
    if wait_log "the desk is up" 90 "$DESK_LOG"; then
        say "session up ($size)"
    else
        say "session did not reach 'the desk is up' in 90 s"
        return 1
    fi
    return 0
}

stop_session() {
    if [ -n "${DESK_PID:-}" ] && kill -0 "$DESK_PID" 2>/dev/null; then
        kill -TERM "$DESK_PID" 2>/dev/null || true
        local i
        for i in $(seq 1 25); do
            kill -0 "$DESK_PID" 2>/dev/null || break
            sleep 0.2
        done
        kill -KILL "$DESK_PID" 2>/dev/null || true
        wait "$DESK_PID" 2>/dev/null || true
    fi
    DESK_PID=
    pkill -TERM -f 'xwayland-input' 2>/dev/null || true
}

live_shot() {
    local id=$1 settle=$2
    sleep "$settle"
    if WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" \
        grim "$OUTDIR/$id.png" 2>>"$LOG"; then
        say "live $id ok"
    else
        say "live $id grim FAILED"
    fi
}

capture_preview() {
    local id=$1 size=$2 flags=$3
    local tmp="$OUTDIR/.raw-$id.png"
    rm -f "$tmp"
    # shellcheck disable=SC2086 # flags is one space separated list
    if desk-preview -o "$tmp" -s "$size" $flags >>"$LOG" 2>&1; then
        if [ -s "$tmp" ]; then
            mv "$tmp" "$OUTDIR/$id.png"
            say "preview $id ok ($flags)"
            return 0
        fi
        say "preview $id produced no file"
        return 1
    fi
    say "preview $id FAILED ($flags)"
    return 1
}

capture_binary() {
    local id=$1 path=$2
    if [ -s "$path" ]; then
        cp "$path" "$OUTDIR/$id.png"
        say "binary $id ok ($path)"
        return 0
    fi
    say "binary $id missing ($path)"
    return 1
}

capture_live() {
    local id=$1 size=$2 key=$3
    local steps
    steps=$(read_runbook "$key")
    if [ -z "$steps" ]; then
        say "live $id unknown runbook key: $key"
        return 1
    fi
    if [ -z "${DESK_PID:-}" ] && ! start_session "$size"; then
        say "live $id session start FAILED"
        return 1
    fi
    export WAYLAND_DISPLAY=wayland-0
    export DISPLAY=:0
    local settle=2
    while IFS= read -r step; do
        case "$step" in
            shot)
                live_shot "$id" "$settle"
                settle=1
                ;;
            ctl:*)
                local arg=${step#ctl:}
                desk-ctl "$arg" >>"$LOG" 2>&1 || say "live $id desk-ctl $arg failed"
                settle=3
                ;;
            launch:*)
                local cmd=${step#launch:}
                "$cmd" >>"$LOG" 2>&1 &
                settle=4
                ;;
            trigger)
                /testbin/xwayland-input --trigger >>"$LOG" 2>&1 || true
                settle=4
                ;;
            *)
                say "live $id unknown step: $step"
                ;;
        esac
    done <<< "$steps"
    [ -s "$OUTDIR/$id.png" ]
}

fail=0
while IFS=$'\t' read -r id kind size source; do
    case "${id:-}" in
        ''|'#'*) continue ;;
    esac
    size=${size:-1280x800}
    case "$kind" in
        preview) capture_preview "$id" "$size" "$source" || fail=1 ;;
        binary) capture_binary "$id" "$source" || fail=1 ;;
        live) capture_live "$id" "$size" "$source" || fail=1 ;;
        *) say "$id unknown kind: $kind"; fail=1 ;;
    esac
done < "$MANIFEST"
stop_session
rm -f "$OUTDIR"/.raw-*.png
say "capture done (fail=$fail)"
exit "$fail"
