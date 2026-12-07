#!/usr/bin/env bash
# Run the headless DEsk checks inside the meja:test image.
#
# Usage (inside the container):
#   bash /tests/scenario.sh <boot|interactive|idle|session>
#
# The script starts DEsk itself, waits for its log lines, runs the checks
# that the headless pixman backend supports, and prints one CHECK line per
# assertion. It prints RESULT PASS or RESULT FAIL as its last line.
#
# It does not start a seat, a real keyboard, or a real pointer. It tests the
# compositor, Xwayland, the clipboard, screenshots, and idle lock. ScreenCast
# and a locked-screen visual capture are known limits; see the host harness.

set -u

MODE=${1:-}
SHOTS=/shots
TESTBIN=/testbin
TESTCONFIG=/testconfig
RUNTIME=${XDG_RUNTIME_DIR:-/tmp/runtime}
DESK_LOG=/tmp/desk.log
WLDISPLAY=wayland-0
mkdir -p "$RUNTIME"
chmod 700 "$RUNTIME"
export XDG_RUNTIME_DIR=$RUNTIME
PASS=0
FAIL=0
FAILED=()

pass() {
    PASS=$((PASS + 1))
    printf 'CHECK %-30s PASS  %s\n' "$1" "$2"
}

fail() {
    FAIL=$((FAIL + 1))
    FAILED+=("$1")
    printf 'CHECK %-30s FAIL  %s\n' "$1" "$2"
}

finish() {
    # Keep the full DEsk log on the host next to the scenario log. The
    # container's /shots is a host build/headless/shots directory.
    cp "$DESK_LOG" /shots/desk.log 2>/dev/null || true
    if [ "$FAIL" -ne 0 ] || [ "${MEJA_VERBOSE:-0}" != 0 ]; then
        printf '\n--- desk log (last 80 lines) ---\n'
        tail -80 "$DESK_LOG" 2>/dev/null | sed 's/^/  /' || true
    fi
    if [ "$FAIL" -eq 0 ]; then
        printf 'RESULT PASS (%d checks)\n' "$PASS"
        exit 0
    fi
    printf 'RESULT FAIL (%d passed, %d failed: %s)\n' "$PASS" "$FAIL" "${FAILED[*]}"
    exit 1
}

wait_log() {
    local pattern=$1 timeout=${2:-30}
    local end=$((SECONDS + timeout))
    while [ "$SECONDS" -lt "$end" ]; do
        if grep -Fq -- "$pattern" "$DESK_LOG" 2>/dev/null; then
            return 0
        fi
        if [ -n "${DESK_PID:-}" ] && ! kill -0 "$DESK_PID" 2>/dev/null; then
            return 1
        fi
        sleep 0.2
    done
    return 1
}

expect_log() {
    local name=$1 pattern=$2
    if grep -Fq -- "$pattern" "$DESK_LOG" 2>/dev/null; then
        pass "$name" "found: $pattern"
    else
        fail "$name" "missing: $pattern"
    fi
}

check_png() {
    local name=$1 file=$2 want_w=$3 want_h=$4
    if [ ! -s "$file" ]; then
        fail "$name" "missing or empty: $file"
        return
    fi
    local out
    if out=$(python3 /tests/check-png.py "$file" "$want_w" "$want_h" 2>&1); then
        pass "$name" "$out"
    else
        fail "$name" "$out"
    fi
}

start_desk() {
    : > "$DESK_LOG"
    desk --headless --size 1280x800 "$@" >>"$DESK_LOG" 2>&1 &
    DESK_PID=$!
    export WAYLAND_DISPLAY=$WLDISPLAY
    export DISPLAY=:0
    export XDG_RUNTIME_DIR=$RUNTIME
}

stop_desk() {
    if [ -n "${DESK_PID:-}" ] && kill -0 "$DESK_PID" 2>/dev/null; then
        kill -TERM "$DESK_PID" 2>/dev/null || true
        local i
        for i in $(seq 1 50); do
            kill -0 "$DESK_PID" 2>/dev/null || break
            sleep 0.1
        done
        kill -KILL "$DESK_PID" 2>/dev/null || true
        wait "$DESK_PID" 2>/dev/null || true
    fi
    DESK_PID=
    pkill -TERM -f '/testbin/xwayland-input' 2>/dev/null || true
    pkill -TERM -f '/testbin/x11clip' 2>/dev/null || true
}

mode_boot() {
    rm -f /shots/boot.png
    : > "$DESK_LOG"
    local rc=0
    desk --headless --size 1280x800 \
        --dump /shots/boot-dump.png \
        --screenshot /shots/boot.png --delay 3000 --exit-after-screenshot \
        >"$DESK_LOG" 2>&1 || rc=$?
    if [ "$rc" -eq 0 ]; then
        pass boot-exit "exit 0"
    else
        fail boot-exit "exit $rc"
    fi
    expect_log boot-version "DEsk v0.2.2 (BETA)"
    expect_log boot-pixman "the screen is put together on the processor (pixman)"
    expect_log boot-first-frame "the first frame"
    expect_log boot-start "a first start"
    expect_log boot-running "DEsk running on WAYLAND_DISPLAY=wayland-0"
    expect_log boot-capture "capturing screenshot to /shots/boot.png"
    check_png boot-screenshot /shots/boot.png 1280 800
    # The chrome dump is DEsk's own cairo render of the scene, made before
    # grim copies the output. It proves the scene is drawn, not only that the
    # output buffer is readable.
    expect_log boot-dump-log "dumped chrome to /shots/boot-dump.png"
    check_png boot-dump /shots/boot-dump.png 1280 800
}

mode_interactive() {
    rm -f /shots/interactive.png
    : > "$DESK_LOG"
    # DESK_SESSION runs DEsk's autostart path without the login wrapper.
    export DESK_SESSION=1
    start_desk

    if wait_log "DEsk running on WAYLAND_DISPLAY=wayland-0" 30; then
        pass interactive-start "DEsk is running on $WLDISPLAY"
    else
        fail interactive-start "DEsk did not report a running display"
    fi

    # The input probe opens the display. That connection is also what starts
    # Xwayland, so wait for the log line that says Xwayland is ready before
    # judging the window and input checks.
    rm -f /tmp/xwayland-client.out /tmp/xwayland-client.log
    timeout 60 /testbin/xwayland-input /tmp/xwayland-client.out \
        >/tmp/xwayland-client.log 2>&1 &
    local client_pid=$!
    if wait_log "X11 programs: Xwayland is up on DISPLAY=:0" 40; then
        pass xwayland-up "Xwayland is up on DISPLAY=:0"
    else
        fail xwayland-up "Xwayland did not become ready"
    fi

    local i
    for i in $(seq 1 150); do
        if grep -Fq 'RESULT_OK' /tmp/xwayland-client.out 2>/dev/null; then
            break
        fi
        if ! kill -0 "$client_pid" 2>/dev/null; then
            break
        fi
        sleep 0.2
    done
    wait "$client_pid" 2>/dev/null
    local crc=$?
    if [ "$crc" -eq 0 ] && grep -Fq 'RESULT_OK' /tmp/xwayland-client.out 2>/dev/null \
        && grep -Fq 'XINPUT-OK' /tmp/xwayland-client.out 2>/dev/null; then
        pass input-probe "X11 XTest key reached the client (XINPUT-OK)"
    else
        fail input-probe "client rc=$crc: $(tr '\n' ' ' </tmp/xwayland-client.out 2>/dev/null)"
    fi
    expect_log xwayland-window "an X11 window comes onto the desk: XWAYLAND-OK"

    if wait_log "the desk is up" 40; then
        pass desktop-up "the desk is up"
    else
        fail desktop-up "the desk did not reach the up state"
    fi

    # Clipboard: regular and primary selections, the two data paths DEsk
    # creates for wl-clipboard and middle-click paste.
    wl-copy "MEJA-CLIPBOARD" 2>/dev/null &
    local copy_pid=$!
    sleep 1
    local got
    got=$(timeout 5 wl-paste 2>/dev/null || true)
    if [ "$got" = "MEJA-CLIPBOARD" ]; then
        pass clipboard-regular "wl-copy/wl-paste roundtrip"
    else
        fail clipboard-regular "got '${got}', expected 'MEJA-CLIPBOARD'"
    fi
    wl-copy --primary "MEJA-PRIMARY" 2>/dev/null &
    local primary_pid=$!
    sleep 1
    got=$(timeout 5 wl-paste --primary 2>/dev/null || true)
    if [ "$got" = "MEJA-PRIMARY" ]; then
        pass clipboard-primary "primary selection roundtrip"
    else
        fail clipboard-primary "got '${got}', expected 'MEJA-PRIMARY'"
    fi
    kill "$copy_pid" "$primary_pid" 2>/dev/null || true
    wait "$copy_pid" "$primary_pid" 2>/dev/null || true

    # The image path: DEsk keeps a PNG on the clipboard and offers it back.
    # This is a different code path from words, and a different buffer limit,
    # so it can break on its own.
    python3 -c '
import struct, zlib
w, h = 64, 48
def row(y):
    return b"".join(bytes((((x * 7) % 256), ((y * 11) % 256), 128)) for x in range(w))
raw = b"".join(b"\x00" + row(y) for y in range(h))
def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
png = (b"\x89PNG\r\n\x1a\n"
       + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
open("/tmp/meja-probe.png", "wb").write(png)
'
    wl-copy --type image/png < /tmp/meja-probe.png 2>/dev/null &
    local image_copy_pid=$!
    sleep 1
    if timeout 5 wl-paste --type image/png > /tmp/meja-got.png 2>/dev/null \
        && cmp -s /tmp/meja-probe.png /tmp/meja-got.png; then
        pass clipboard-image "image/png roundtrip through the clipboard"
    else
        fail clipboard-image "image/png roundtrip failed"
    fi
    kill "$image_copy_pid" 2>/dev/null || true
    wait "$image_copy_pid" 2>/dev/null || true

    # The X11 bridge: Xwayland's XWM links the X11 CLIPBOARD selection to
    # DEsk's Wayland seat selection. Test both directions. The probe creates
    # its own requestor window. start_desk sets DISPLAY and WAYLAND_DISPLAY
    # after DEsk starts, so the probe never sees them before DEsk names its
    # socket.
    local x11_known=MEJA-X11-BRIDGE
    local x11_back=MEJA-X11-BACK
    local x11_detail=""
    local x11_ok=1
    local x11_owner x11_utf8 x11_string

    # Keep one X11 client connected. Xwayland exits when the last X11 client
    # goes, and a fresh XWM would race the short owner and read probes.
    rm -f /tmp/x11clip-hold.log
    timeout 60 /testbin/x11clip hold >/tmp/x11clip-hold.log 2>&1 &
    local x11_hold_pid=$!
    local k
    for k in $(seq 1 50); do
        grep -Fq 'HOLDING' /tmp/x11clip-hold.log 2>/dev/null && break
        sleep 0.2
    done

    wl-copy "$x11_known" 2>/dev/null &
    local x11_copy_pid=$!
    sleep 1
    x11_owner=$(timeout 10 /testbin/x11clip owner 2>&1 || true)
    x11_utf8=$(timeout 10 /testbin/x11clip read UTF8_STRING 2>&1 || true)
    x11_string=$(timeout 10 /testbin/x11clip read STRING 2>&1 || true)
    if printf '%s' "$x11_owner" | grep -Fq 'NO_SELECTION'; then
        x11_ok=0
        x11_detail+="X11 owner: $(printf '%s' "$x11_owner" | tr '\n' ' '); "
    elif ! printf '%s' "$x11_owner" | grep -Fq 'TARGETS:'; then
        x11_ok=0
        x11_detail+="X11 owner has no TARGETS: $(printf '%s' "$x11_owner" | tr '\n' ' '); "
    fi
    if ! printf '%s' "$x11_utf8" | grep -Fq "bytes=$x11_known"; then
        x11_ok=0
        x11_detail+="UTF8_STRING: $(printf '%s' "$x11_utf8" | tr '\n' ' '); "
    fi
    if ! printf '%s' "$x11_string" | grep -Fq "bytes=$x11_known"; then
        x11_ok=0
        x11_detail+="STRING: $(printf '%s' "$x11_string" | tr '\n' ' '); "
    fi
    kill "$x11_copy_pid" 2>/dev/null || true
    wait "$x11_copy_pid" 2>/dev/null || true

    rm -f /tmp/x11-ready /tmp/x11clip-write.log
    timeout 20 /testbin/x11clip write "$x11_back" /tmp/x11-ready \
        >/tmp/x11clip-write.log 2>&1 &
    local x11_write_pid=$!
    for k in $(seq 1 50); do
        [ -s /tmp/x11-ready ] && break
        sleep 0.2
    done
    if [ ! -s /tmp/x11-ready ]; then
        x11_ok=0
        x11_detail+="X11 write did not take CLIPBOARD: $(tr '\n' ' ' </tmp/x11clip-write.log 2>/dev/null); "
    else
        local x11_back_got=""
        for k in $(seq 1 20); do
            x11_back_got=$(timeout 5 wl-paste 2>/dev/null || true)
            [ "$x11_back_got" = "$x11_back" ] && break
            sleep 0.25
        done
        if [ "$x11_back_got" != "$x11_back" ]; then
            x11_ok=0
            x11_detail+="wl-paste got '$x11_back_got', expected '$x11_back'; "
        fi
    fi
    kill "$x11_write_pid" "$x11_hold_pid" 2>/dev/null || true
    wait "$x11_write_pid" "$x11_hold_pid" 2>/dev/null || true
    pkill -TERM -f '/testbin/x11clip' 2>/dev/null || true

    if [ "$x11_ok" -eq 1 ]; then
        pass x11-clipboard-bridge \
            "$(printf '%s' "$x11_owner" | head -1); X11 read UTF8_STRING and STRING as '$x11_known'; wl-paste read '$x11_back'"
    else
        fail x11-clipboard-bridge "$x11_detail"
    fi

    if WAYLAND_DISPLAY=$WLDISPLAY XDG_RUNTIME_DIR=$RUNTIME \
        grim /shots/interactive.png 2>/tmp/grim.err; then
        check_png interactive-screenshot /shots/interactive.png 1280 800
    else
        fail interactive-screenshot "grim failed: $(tr '\n' ' ' </tmp/grim.err 2>/dev/null)"
    fi

    stop_desk
}

mode_idle() {
    : > "$DESK_LOG"
    export DESK_IDLE_TEST_S=3
    start_desk

    if wait_log "lock: locked" 20; then
        pass idle-lock "DEsk logged lock: locked"
    else
        fail idle-lock "no lock: locked in the log"
    fi
    if wait_log "screen: nobody has touched anything for 3 s: dark, the door locked first" 20; then
        pass idle-dark "idle dark confirms the door locked first"
    else
        fail idle-dark "missing the idle dark log line"
    fi
    if kill -0 "${DESK_PID:-}" 2>/dev/null; then
        pass idle-alive "DEsk is still running while locked"
    else
        fail idle-alive "DEsk exited while locked"
    fi
    stop_desk
}

mode_session() {
    rm -f /shots/session.png
    : > "$DESK_LOG"
    # The login wrapper runs DEsk as a child, sets DESK_SESSION, and logs to
    # stderr because DESK_LOG=- is set. Copy the test config to a writable
    # directory: the wrapper may add GTK settings there.
    mkdir -p /tmp/testconfig
    cp -a /testconfig/. /tmp/testconfig/
    export XDG_CONFIG_HOME=/tmp/testconfig
    rm -f /tmp/autostart-probe.out

    # DESK_LOG=- is an environment value for desk-session only. The shell
    # variable DESK_LOG still names the file this scenario checks.
    DESK_LOG=- desk-session --headless --size 1280x800 >>"$DESK_LOG" 2>&1 &
    DESK_PID=$!

    if wait_log "DEsk running on WAYLAND_DISPLAY=wayland-0" 30; then
        pass session-start "desk-session started DEsk"
    else
        fail session-start "desk-session did not report a running display"
    fi

    local ok=0 i
    for i in $(seq 1 50); do
        if [ -f /tmp/autostart-probe.out ]; then
            ok=1
            break
        fi
        sleep 0.2
    done
    if [ "$ok" -eq 1 ]; then
        pass session-autostart "autostart probe ran: $(tr '\n' ' ' </tmp/autostart-probe.out)"
    else
        fail session-autostart "autostart probe did not run"
    fi
    expect_log session-autostart-log "autostart: Meja autostart probe"

    # The portal picks its backend by desktop name. desk-session must export
    # DEsk, or xdg-desktop-portal reads the default config and the oo7 Secret
    # preference is never seen. The autostart probe records the environment
    # it inherited from the session.
    if grep -qx 'XDG_CURRENT_DESKTOP=DEsk' /tmp/autostart-probe.out 2>/dev/null \
        && grep -qx 'XDG_SESSION_TYPE=wayland' /tmp/autostart-probe.out 2>/dev/null; then
        pass session-desktop "desk-session exports XDG_CURRENT_DESKTOP=DEsk and wayland"
    else
        fail session-desktop "session env: $(tr '\n' ' ' </tmp/autostart-probe.out 2>/dev/null)"
    fi

    if WAYLAND_DISPLAY=$WLDISPLAY XDG_RUNTIME_DIR=$RUNTIME \
        grim /shots/session.png 2>/tmp/grim.err; then
        check_png session-screenshot /shots/session.png 1280 800
    else
        fail session-screenshot "grim failed: $(tr '\n' ' ' </tmp/grim.err 2>/dev/null)"
    fi

    stop_desk
}

case "$MODE" in
    boot) mode_boot ;;
    interactive) mode_interactive ;;
    idle) mode_idle ;;
    session) mode_session ;;
    *)
        printf 'CHECK %-30s FAIL  unknown mode: %s\n' "mode" "${MODE:-<empty>}"
        finish
        ;;
esac

finish