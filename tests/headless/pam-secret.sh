#!/usr/bin/env bash
# The PAM and Secret Service checks, inside the meja:test image.
#
# Usage (inside the container, as root):
#   bash /tests/pam-secret.sh
#
# The script creates a throwaway local user, sets a known password, and then:
#
#   1. Authenticates that user against the image's real PAM stacks with
#      tests/headless/pam-probe.py. The desk, login, and greetd stacks must
#      accept the right password and reject a wrong one.
#   2. Runs a private session bus, starts oo7-daemon as that user with the
#      login password on stdin, and does a Secret Service round trip.
#   3. Repeats the round trip with a legacy gnome-keyring login.keyring in
#      place, and checks that oo7 migrates it and reads the old item.
#   4. Repeats it with a wrong keyring password and checks that oo7 rejects
#      the secret and keeps the keyring locked.
#
# What this proves: the PAM stacks and the oo7 wiring are correct on this
# image, and oo7 reads, writes, and migrates keyrings.
# What it does not prove: a login, a session, a keyring unlock at login, a
# password change that re-encrypts the keyring, or a graphical greeter. Those
# need a real boot; see docs/headless-testing.md and meja-spare-disk-boot.
#
# The script prints one CHECK line per assertion, then RESULT PASS, RESULT
# FAIL, or RESULT SKIP with a reason. A SKIP is not a pass and is counted.

set -u

TESTUSER=mejaprobe
TESTPASS='Meja-Probe-9'
WRONGPASS='Wrong-Probe-1'
KEYPASS='mejat3st'
KEYRING_FIXTURE=${KEYRING_FIXTURE:-/fixture}
FIXTURE_LABEL='meja.migrate.test'
FIXTURE_VALUE='migrated-legacy-value'
HOME_DIR=/home/$TESTUSER
RUNTIME=/tmp/meja-rt
WORK=/tmp/meja-pam-secret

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
    local summary
    summary="RESULT PASS ($PASS checks"
    if [ "$SKIP" -ne 0 ]; then
        summary="$summary, $SKIP skipped"
    fi
    if [ "$FAIL" -eq 0 ]; then
        printf '%s)\n' "$summary"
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

command -v python3 >/dev/null 2>&1 || skip_all "python3 is not in the image"
[ -f /tests/pam-probe.py ] || skip_all "the PAM probe is not mounted at /tests"
command -v secret-tool >/dev/null 2>&1 || skip_all "secret-tool is not in the image"
[ -x /usr/libexec/oo7-daemon ] || skip_all "oo7-daemon is not in the image"
command -v dbus-run-session >/dev/null 2>&1 || skip_all "dbus-run-session is not in the image"
command -v setpriv >/dev/null 2>&1 || skip_all "setpriv is not in the image"

# ---- the throwaway user ----
if ! id "$TESTUSER" >/dev/null 2>&1; then
    useradd -m -s /bin/bash "$TESTUSER" >/dev/null 2>&1 \
        || skip_all "cannot create the throwaway user $TESTUSER"
fi
printf '%s:%s\n' "$TESTUSER" "$TESTPASS" | chpasswd >/dev/null 2>&1 \
    || skip_all "cannot set the throwaway password"

# ---- 1. PAM authentication on the real stacks ----
# The probe runs as the throwaway user, not as root. As root, su's pam_rootok
# succeeds before the password is asked, so a root probe would prove nothing
# about su. su is in the list because its auth stack has no pam_oo7 and it
# must still reject a wrong password: adding oo7 to login and greetd must not
# weaken it. As the user, every stack asks for the password.
for svc in desk login greetd system-auth su; do
    out=$(setpriv --reuid="$TESTUSER" --regid="$TESTUSER" --init-groups \
        python3 /tests/pam-probe.py "$svc" "$TESTUSER" "$TESTPASS" 2>&1)
    rc=$?
    if [ "$rc" -eq 0 ]; then
        pass "pam-$svc-right" "$(printf '%s' "$out" | tr '\n' ' ')"
    elif [ "$rc" -eq 3 ]; then
        skip "pam-$svc-right" "PAM could not start the stack: $(printf '%s' "$out" | tr '\n' ' ')"
    else
        fail "pam-$svc-right" "$(printf '%s' "$out" | tr '\n' ' ')"
    fi
    out=$(setpriv --reuid="$TESTUSER" --regid="$TESTUSER" --init-groups \
        python3 /tests/pam-probe.py "$svc" "$TESTUSER" "$WRONGPASS" 2>&1)
    rc=$?
    if [ "$rc" -eq 1 ]; then
        pass "pam-$svc-wrong" "wrong password rejected"
    elif [ "$rc" -eq 3 ]; then
        skip "pam-$svc-wrong" "PAM could not start the stack: $(printf '%s' "$out" | tr '\n' ' ')"
    else
        fail "pam-$svc-wrong" "wrong password accepted: $(printf '%s' "$out" | tr '\n' ' ')"
    fi
done

# ---- the private-bus helper ----
# Each phase runs one script as the throwaway user on a fresh session bus.
# The keyring password goes in a file, so it never reaches the process list.
mkdir -p "$RUNTIME" "$WORK"
chown "$TESTUSER" "$RUNTIME" "$WORK"
chmod 700 "$RUNTIME"
chmod 700 "$WORK"

as_user() {
    local script=$1 password=$2 log=$3
    printf '%s' "$password" >"$WORK/pass"
    chown "$TESTUSER" "$WORK/pass"
    chmod 600 "$WORK/pass"
    setpriv --reuid="$TESTUSER" --regid="$TESTUSER" --init-groups \
        env HOME="$HOME_DIR" XDG_RUNTIME_DIR="$RUNTIME" \
        dbus-run-session -- bash "$script" "$WORK/pass" >"$log" 2>&1
    local rc=$?
    rm -f "$WORK/pass"
    return $rc
}

# Phase 2: a fresh keyring, store one secret, read it back.
cat >"$WORK/roundtrip.sh" <<'INNER'
set -u
pass=$(cat "$1")
printf '%s' "$pass" | /usr/libexec/oo7-daemon --login >/tmp/meja-oo7.log 2>&1 &
sleep 3
if busctl --user list --no-legend 2>/dev/null | awk '{print $1}' \
    | grep -qx org.freedesktop.secrets; then
    echo "BUS-OK"
fi
printf 'meja-probe-secret' | secret-tool store --label='Meja probe' app meja kind probe 2>/dev/null
echo "STORE-RC=$?"
echo "LOOKUP=$(secret-tool lookup app meja kind probe 2>/dev/null)"
echo "COUNT=$(secret-tool search app meja 2>/dev/null | grep -c '^secret = meja-probe-secret')"
INNER

rm -rf "$HOME_DIR/.local/share/keyrings"
roundtrip_log="$WORK/roundtrip.log"
as_user "$WORK/roundtrip.sh" "$TESTPASS" "$roundtrip_log"

if grep -qx 'BUS-OK' "$roundtrip_log"; then
    pass secret-bus "oo7-daemon owns org.freedesktop.secrets on a private bus"
else
    fail secret-bus "no org.freedesktop.secrets owner: $(tr '\n' ' ' <"$roundtrip_log")"
fi
if grep -qx 'LOOKUP=meja-probe-secret' "$roundtrip_log"; then
    pass secret-roundtrip "secret-tool stored and read back the secret"
else
    fail secret-roundtrip "$(tr '\n' ' ' <"$roundtrip_log")"
fi
if grep -qx 'COUNT=1' "$roundtrip_log"; then
    pass secret-search "secret-tool search found exactly one matching item"
else
    fail secret-search "$(grep -c '^COUNT=' "$roundtrip_log" >/dev/null; tr '\n' ' ' <"$roundtrip_log")"
fi

# ---- 3. Legacy keyring migration ----
# The fixture is a gnome-keyring v0 login.keyring built with KEYPASS and one
# item. The host mounts it read-only. The scenario copies it in, so the
# fixture itself is never modified.
if [ -f "$KEYRING_FIXTURE/login.keyring" ]; then
    cat >"$WORK/migrate.sh" <<'INNER'
set -u
pass=$(cat "$1")
printf '%s' "$pass" | /usr/libexec/oo7-daemon --login >/tmp/meja-migrate.log 2>&1 &
sleep 4
echo "LOOKUP=$(secret-tool lookup meja.migrate.test 1 2>/dev/null)"
INNER

    seed_fixture() {
        rm -rf "$HOME_DIR/.local/share/keyrings"
        mkdir -p "$HOME_DIR/.local/share/keyrings"
        cp -a "$KEYRING_FIXTURE/." "$HOME_DIR/.local/share/keyrings/"
        chown -R "$TESTUSER" "$HOME_DIR/.local/share/keyrings"
    }

    seed_fixture
    migrate_log="$WORK/migrate.log"
    as_user "$WORK/migrate.sh" "$KEYPASS" "$migrate_log"
    if grep -qx "LOOKUP=$FIXTURE_VALUE" "$migrate_log"; then
        pass secret-migration "oo7 migrated the legacy login.keyring and read its item"
    else
        fail secret-migration "$(tr '\n' ' ' <"$migrate_log")"
    fi
    if [ -f "$HOME_DIR/.local/share/keyrings/v1/login.keyring" ]; then
        pass secret-migration-file "the migrated keyring is a v1 file"
    else
        fail secret-migration-file "no v1 login.keyring after migration"
    fi

    seed_fixture
    wrong_log="$WORK/wrong.log"
    as_user "$WORK/migrate.sh" "$WRONGPASS" "$wrong_log"
    if grep -qx 'LOOKUP=' "$wrong_log"; then
        pass secret-wrong-password "a wrong keyring password left the keyring locked"
    else
        fail secret-wrong-password "$(tr '\n' ' ' <"$wrong_log")"
    fi
    if grep -q 'Incorrect secret' /tmp/meja-migrate.log 2>/dev/null; then
        pass secret-wrong-reason "oo7 logged Incorrect secret and kept the keyring locked"
    else
        fail secret-wrong-reason "oo7 did not log the incorrect-secret reason"
    fi
else
    reason="no keyring fixture at $KEYRING_FIXTURE"
    skip secret-migration "$reason"
    skip secret-migration-file "$reason"
    skip secret-wrong-password "$reason"
    skip secret-wrong-reason "$reason"
fi

finish
