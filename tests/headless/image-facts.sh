#!/usr/bin/env bash
# Collect image facts for the headless harness.
#
# Usage (inside the meja:test image):
#   bash /tests/image-facts.sh
#
# The script prints one FACT line per fact: a name and a value, separated by
# one space. It asserts nothing. The host-side check-image-facts.py reads the
# facts and prints PASS, FAIL, or SKIP per check, so the assertions and their
# reasons stay in one readable place.
#
# Every fact here is a file, a package, or a command result. No fact needs a
# display, a seat, or a session bus, so the collection is fast and stable.

set -u

fact() {
    printf 'FACT %s %s\n' "$1" "${2-}"
}

# A file's content with newlines flattened, or the marker "absent".
file_flat() {
    if [ -f "$1" ]; then
        tr '\n' '|' <"$1"
    else
        printf 'absent'
    fi
}

# Count the lines that match an exact string in a file.
count_exact() {
    local file=$1 line=$2
    if [ ! -f "$file" ]; then
        printf 'absent'
        return
    fi
    grep -cxF -- "$line" "$file" 2>/dev/null || printf '0'
}

fact rpm_total "$(rpm -qa | wc -l)"
fact gdm_installed "$(rpm -q gdm >/dev/null 2>&1 && echo yes || echo no)"
fact gnome_keyring_installed "$(rpm -q gnome-keyring >/dev/null 2>&1 && echo yes || echo no)"
fact gnome_keyring_pam_installed "$(rpm -q gnome-keyring-pam >/dev/null 2>&1 && echo yes || echo no)"
fact oo7_packages "$(rpm -qa --queryformat '%{NAME}\n' 2>/dev/null | grep -cE '^(oo7-(cli|daemon|portal)|pam_oo7)$')"
fact greetd_enabled "$(systemctl is-enabled greetd 2>/dev/null || echo unknown)"
fact display_manager "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null || echo absent)"
fact greeter_command "$(grep -E '^command *=' /etc/greetd/config.toml 2>/dev/null | head -1 | cut -d= -f2- | sed 's/^ *//; s/ *$//; s/^"//; s/"$//' || echo absent)"
fact greeter_user "$(grep -E '^user *=' /etc/greetd/config.toml 2>/dev/null | head -1 | cut -d= -f2- | sed 's/^ *//; s/ *$//; s/^"//; s/"$//' || echo absent)"
fact cage "$(command -v cage || echo absent)"
fact gtkgreet "$(command -v gtkgreet || echo absent)"
fact greetd "$(command -v greetd || echo absent)"
fact session_file "$(file_flat /usr/share/wayland-sessions/desk.desktop)"
fact session_exec "$(grep -E '^Exec=' /usr/share/wayland-sessions/desk.desktop 2>/dev/null | head -1 || echo absent)"

# PAM: the three pam_oo7 lines on the login paths, none on system-auth.
for svc in greetd login; do
    fact "pam_${svc}_auth" "$(count_exact "/etc/pam.d/$svc" 'auth       optional   pam_oo7.so')"
    fact "pam_${svc}_session" "$(count_exact "/etc/pam.d/$svc" 'session    optional   pam_oo7.so auto_start')"
    fact "pam_${svc}_password" "$(count_exact "/etc/pam.d/$svc" 'password   optional   pam_oo7.so')"
done
fact pam_passwd_password "$(count_exact /etc/pam.d/passwd 'password   optional   pam_oo7.so')"
fact pam_system_auth_oo7 "$(grep -c 'pam_oo7' /etc/pam.d/system-auth 2>/dev/null || true)"
fact pam_desk_service "$(file_flat /etc/pam.d/desk)"

# The portal preference: /etc/xdg wins over the desk package file.
fact portal_conf "$(file_flat /etc/xdg/xdg-desktop-portal/desk-portals.conf)"
fact portal_package_conf "$(file_flat /usr/share/xdg-desktop-portal/desk-portals.conf)"
fact portal_backends "$(cd /usr/share/xdg-desktop-portal/portals 2>/dev/null && ls *.portal 2>/dev/null | tr '\n' '|' || echo absent)"
fact secret_activation "$(file_flat /usr/share/dbus-1/services/org.freedesktop.secrets.service)"
fact oo7_portal_activation "$(file_flat /usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.oo7.service)"
fact oo7_portal_unit "$(file_flat /usr/lib/systemd/user/oo7-portal.service)"
fact oo7_daemon_unit "$(file_flat /usr/lib/systemd/user/oo7-daemon.service)"
fact stale_secret_portal "$([ -e /usr/share/dbus-1/services/org.freedesktop.impl.portal.Secret.service ] && echo yes || echo no)"
fact wlr_binary "$([ -x /usr/libexec/xdg-desktop-portal-wlr ] && echo yes || echo no)"
fact desk_version "$(/usr/bin/desk --version 2>/dev/null | head -1 || echo absent)"
fact contract_file "$([ -s /usr/share/meja/contract.txt ] && wc -l </usr/share/meja/contract.txt || echo absent)"
fact session_bus_tool "$(command -v dbus-run-session || echo absent)"
fact keyring_client "$(command -v secret-tool || echo absent)"
fact pam_probe_python "$(python3 -c 'import ctypes; ctypes.CDLL("libpam.so.0")' 2>/dev/null && echo yes || echo no)"
