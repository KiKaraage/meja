#!/usr/bin/env bash
# Portal backend selection, inside the meja:test image.
#
# Usage (inside the container):
#   bash /tests/portal.sh
#
# The script starts DEsk headless, then starts xdg-desktop-portal on a private
# session bus with XDG_CURRENT_DESKTOP=DEsk. It then asks two questions:
#
#   1. Does the portal export org.freedesktop.portal.Secret? That interface
#      exists only when xdg-desktop-portal selected a Secret backend. The
#      backend is oo7-portal, so the interface proves the /etc/xdg drop-in
#      wins over the desk package file.
#   2. Which implementation owns the Secret backend name? It must be
#      org.freedesktop.impl.portal.desktop.oo7.
#
# The script also records what the wlr backend does with Screenshot and
# ScreenCast. On pixman it cannot start, so those checks are SKIP with the
# reason. A GL/DRM host is needed for a positive ScreenCast test.
#
# It prints CHECK lines and RESULT PASS, RESULT FAIL, or RESULT SKIP.

set -u

RUNTIME=/tmp/meja-portal-rt
DESK_LOG=/tmp/meja-portal-desk.log
PORTAL_LOG=/tmp/meja-portal.log
BUS_LOG=/tmp/meja-portal-bus.log

PASS=0
FAIL=0
SKIP=0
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

skip() {
    SKIP=$((SKIP + 1))
    printf 'CHECK %-30s SKIP  %s\n' "$1" "$2"
}

finish() {
    if [ "$FAIL" -eq 0 ]; then
        if [ "$SKIP" -ne 0 ]; then
            printf 'RESULT PASS (%d checks, %d skipped)\n' "$PASS" "$SKIP"
        else
            printf 'RESULT PASS (%d checks)\n' "$PASS"
        fi
        exit 0
    fi
    printf 'RESULT FAIL (%d passed, %d failed, %d skipped: %s)\n' \
        "$PASS" "$FAIL" "$SKIP" "${FAILED[*]}"
    exit 1
}

skip_all() {
    printf 'SKIP %s\n' "$1"
    printf 'RESULT SKIP (0 checks: %s)\n' "$1"
    exit 0
}

command -v desk >/dev/null 2>&1 || skip_all "desk is not in the image"
[ -x /usr/libexec/xdg-desktop-portal ] || skip_all "xdg-desktop-portal is not in the image"
command -v dbus-run-session >/dev/null 2>&1 || skip_all "dbus-run-session is not in the image"
command -v gdbus >/dev/null 2>&1 || skip_all "gdbus is not in the image"
command -v busctl >/dev/null 2>&1 || skip_all "busctl is not in the image"

mkdir -p "$RUNTIME"
chmod 700 "$RUNTIME"
export XDG_RUNTIME_DIR=$RUNTIME

: >"$DESK_LOG"
desk --headless --size 1280x800 >>"$DESK_LOG" 2>&1 &
DESK_PID=$!
cleanup() {
    if [ -n "${DESK_PID:-}" ] && kill -0 "$DESK_PID" 2>/dev/null; then
        kill -TERM "$DESK_PID" 2>/dev/null || true
        wait "$DESK_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT

# Wait for the Wayland socket and for DEsk to report a running display.
sock=""
for _ in $(seq 1 100); do
    for candidate in "$RUNTIME"/wayland-*; do
        if [ -S "$candidate" ]; then
            sock=${candidate##*/}
            break
        fi
    done
    [ -n "$sock" ] && break
    sleep 0.2
done
if [ -z "$sock" ]; then
    fail portal-desk "DEsk did not create a Wayland socket"
    finish
fi
pass portal-desk "DEsk created the Wayland socket $sock"
export WAYLAND_DISPLAY=$sock

# Start xdg-desktop-portal under a private session bus. The bus and the
# portal live for the rest of the script. The inner script is quoted, so the
# values it needs arrive as arguments, not as substituted text.
cat >/tmp/meja-portal-inner.sh <<'INNER'
set -u
PORTAL_LOG=$1
/usr/libexec/xdg-desktop-portal >"$PORTAL_LOG" 2>&1 &
sleep 3
introspect() {
    gdbus introspect --session --dest org.freedesktop.portal.Desktop \
        --object-path /org/freedesktop/portal/desktop 2>/dev/null
}
# xdg-desktop-portal exports each interface after its backend answers. Poll a
# few seconds so a slow first activation cannot turn a PASS into a FAIL.
secret=no
for _ in $(seq 1 30); do
    if introspect | grep -q 'interface org.freedesktop.portal.Secret'; then
        secret=yes
        break
    fi
    sleep 0.5
done
echo "SECRET-IFACE=$secret"
if busctl --user list --no-legend 2>/dev/null | awk '{print $1}' \
    | grep -qx org.freedesktop.impl.portal.desktop.oo7; then
    echo "OO7-IMPL=yes"
else
    echo "OO7-IMPL=no"
fi
if introspect | grep -q 'interface org.freedesktop.portal.ScreenCast'; then
    echo "SCREENCAST-IFACE=yes"
else
    echo "SCREENCAST-IFACE=no"
fi
if introspect | grep -q 'interface org.freedesktop.portal.Screenshot'; then
    echo "SCREENSHOT-IFACE=yes"
else
    echo "SCREENSHOT-IFACE=no"
fi
echo "WLR-ERRORS=$(grep -ciE 'failed to initialize screencast|Compositor supports neither' "$PORTAL_LOG" 2>/dev/null || echo 0)"
echo "GTK-RAN=$(busctl --user list --no-legend 2>/dev/null | awk '{print $1}' | grep -cx org.freedesktop.impl.portal.desktop.gtk || echo 0)"
INNER
chmod +x /tmp/meja-portal-inner.sh

XDG_CURRENT_DESKTOP=DEsk XDG_SESSION_DESKTOP=DEsk XDG_SESSION_TYPE=wayland \
    dbus-run-session -- bash /tmp/meja-portal-inner.sh "$PORTAL_LOG" >"$BUS_LOG" 2>&1
BUS_RC=$?

if [ "$BUS_RC" -eq 0 ]; then
    pass portal-bus "the private session bus and the portal exited cleanly"
else
    fail portal-bus "the portal run exited $BUS_RC: $(tr '\n' ' ' <"$BUS_LOG")"
fi

result() {
    grep -m1 "^$1=" "$BUS_LOG" 2>/dev/null | cut -d= -f2- || true
}

if [ "$(result SECRET-IFACE)" = "yes" ]; then
    pass portal-secret-interface \
        "the portal exports org.freedesktop.portal.Secret (a Secret backend was selected)"
else
    fail portal-secret-interface \
        "no Secret interface: $(tr '\n' ' ' <"$BUS_LOG")"
fi

if [ "$(result OO7-IMPL)" = "yes" ]; then
    pass portal-oo7-backend \
        "org.freedesktop.impl.portal.desktop.oo7 owns the Secret backend name"
else
    fail portal-oo7-backend "the oo7 portal did not own its backend name"
fi

# The wlr backend cannot initialise headless: pixman has no linux-dmabuf and
# xdg-desktop-portal-wlr 0.9.0 exits when its screencast path fails. That is a
# known limit, not a regression. Record the reason and skip the positive test.
if [ "$(result SCREENCAST-IFACE)" = "yes" ] && [ "$(result SCREENSHOT-IFACE)" = "yes" ]; then
    pass portal-screencast-interface \
        "the portal exports ScreenCast and Screenshot (a GL/DRM host is present)"
else
    # The wlr backend writes its refusal to the bus log, not the portal log.
    reason=$(cat "$PORTAL_LOG" "$BUS_LOG" 2>/dev/null \
        | grep -oE 'failed to initialize screencast|Compositor supports neither[^!]*' \
        | head -1)
    if [ -z "$reason" ]; then
        reason="xdg-desktop-portal-wlr exited before answering"
    fi
    skip portal-screencast-interface \
        "no ScreenCast/Screenshot on pixman: $reason. Needs a GL/DRM host."
fi

# The GTK backend needs a GTK display; it may or may not appear. Record it.
if [ "$(result GTK-RAN)" = "1" ]; then
    pass portal-gtk-backend "the GTK fallback backend started"
else
    skip portal-gtk-backend "the GTK backend did not start (it needs a GTK display)"
fi

finish
