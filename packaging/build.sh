#!/usr/bin/env bash
# Build the Meja packages incrementally and refresh the local RPM repository.
#
# Run inside the meja-build container (or any Hummingbird/Fedora 44 buildroot
# with the packages in packaging/BuildRequires installed):
#
#   packaging/build.sh                  build libseat, wlroots, desk; refresh repo/
#   packaging/build.sh --only libseat    build one package and refresh repo/
#   packaging/build.sh --only repo       refresh repo/ from existing RPMs
#
# Every step is logged to build/logs/build.log with a timestamp and the
# command that failed, so the doc can quote the exact step. The script is
# idempotent: rebuilding the same version overwrites the RPMs and repodata.

set -euo pipefail

ROOT=/work/meja
TOP="$ROOT/build/rpmbuild"
LOGS="$ROOT/build/logs"
REPO="$ROOT/repo"
SPECS="$ROOT/packaging"
SOURCES="$TOP/SOURCES"
mkdir -p "$LOGS" "$TOP"/{BUILD,BUILDRPMS,BUILDSRCS,RPMS,SOURCES,SPECS} "$REPO"

LOG="$LOGS/build.log"
STEP=0

log() {
    printf '%s [%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$STEP" "$*" | tee -a "$LOG"
}

die() {
    log "FAIL: $*" >&2
    exit 1
}

run() {
    log "+ $*"
    if ! "$@" >>"$LOG" 2>&1; then
        log "COMMAND FAILED: $*"
        tail -120 "$LOG" >&2 || true
        exit 1
    fi
}

verify_sha() {
    local file=$1 expected=$2
    local actual
    actual=$(sha256sum "$file" | awk '{print $1}')
    [ "$actual" = "$expected" ] || die "SHA-256 mismatch for $file: $actual != $expected"
    log "SHA-256 OK $(basename "$file") $actual"
}

fetch() {
    local url=$1 dest=$2 expected=$3
    if [ ! -f "$dest" ] || ! verify_sha "$dest" "$expected" 2>/dev/null; then
        rm -f "$dest"
        log "fetching $url"
        curl -fsSL --retry 3 --retry-delay 2 -o "$dest.part" "$url" \
            || die "could not fetch $url"
        mv "$dest.part" "$dest"
        verify_sha "$dest" "$expected"
    fi
}

build_one() {
    local name=$1 spec=$2 source=$3 expected=$4
    STEP=$((STEP + 1))
    log "=== BUILD $name ($spec) ==="
    cp -f "$SPECS/$spec" "$TOP/SPECS/"
    if [ -n "$source" ] && [ ! -f "$SOURCES/$source" ]; then
        die "missing source $SOURCES/$source"
    fi
    if [ -n "$source" ]; then
        verify_sha "$SOURCES/$source" "$expected"
    fi
    run rpmbuild -bb --define "_topdir $TOP" "$TOP/SPECS/$spec"
    local rpms
    rpms=$(find "$TOP/RPMS" -name "${name}-*.rpm" ! -name '*-debuginfo-*.rpm' ! -name '*-debugsource-*.rpm' | sort)
    [ -n "$rpms" ] || die "no RPM produced for $name"
    log "OK $name"
    printf '%s\n' "$rpms"
}

refresh_repo() {
    STEP=$((STEP + 1))
    log "=== REFRESH $REPO ==="
    mkdir -p "$REPO"
    find "$REPO" -maxdepth 1 -type f -name '*.rpm' -delete
    find "$REPO" -maxdepth 1 -type d -name repodata -exec rm -rf {} +
    find "$TOP/RPMS" -name '*.rpm' \
        ! -name '*-debuginfo-*.rpm' ! -name '*-debugsource-*.rpm' \
        -exec cp -f {} "$REPO/" \;
    # The local repo is x86_64-only for M1. Keep repodata at the repo root.
    command -v createrepo_c >/dev/null || run dnf -y install createrepo_c
    run createrepo_c "$REPO"
    log "OK repo: $(find "$REPO" -maxdepth 1 -name '*.rpm' | wc -l) RPMs, repodata regenerated"
}

ONLY=()
while [ $# -gt 0 ]; do
    case "$1" in
        --only)
            [ $# -ge 2 ] || die "--only needs a package name"
            ONLY+=("$2")
            shift
            ;;
        --help|-h)
            sed -n '2,16p' "$0"
            exit 0
            ;;
        *)
            die "unknown argument: $1"
            ;;
    esac
    shift
done

want() {
    [ ${#ONLY[@]} -eq 0 ] || printf '%s\n' "${ONLY[@]}" | grep -qx "$1"
}

log "Meja package build started"
log "host: $(uname -srm)  cpus: $(nproc)"

if want libseat || [ ${#ONLY[@]} -eq 0 ]; then
    fetch "https://github.com/kennylevinsen/seatd/archive/refs/tags/0.9.3.tar.gz" \
        "$SOURCES/seatd-0.9.3.tar.gz" \
        302564d54d8e28191fadfd734f2675ecb0c9e0615a58011b89ef15dfa4dbaa96
    # The upstream archive is seatd-0.9.3.tar.gz; the spec names it that way.
    build_one libseat libseat.spec "seatd-0.9.3.tar.gz" \
        302564d54d8e28191fadfd734f2675ecb0c9e0615a58011b89ef15dfa4dbaa96 || true
fi

if want wlroots || [ ${#ONLY[@]} -eq 0 ]; then
    fetch "https://gitlab.freedesktop.org/wlroots/wlroots/-/releases/0.18.3/downloads/wlroots-0.18.3.tar.gz" \
        "$SOURCES/wlroots-0.18.3.tar.gz" \
        164a7c8bf9f8ae2c1fb00e7bddb6f08cad7e81b3eb35577b48483b1ac265a087
    build_one wlroots0.18 wlroots0.18.spec "wlroots-0.18.3.tar.gz" \
        164a7c8bf9f8ae2c1fb00e7bddb6f08cad7e81b3eb35577b48483b1ac265a087 || true
fi

if want desk || [ ${#ONLY[@]} -eq 0 ]; then
    if [ ! -f "$SOURCES/desk-0.2.2.tar.gz" ]; then
        if [ -d /work/DEsk/.git ]; then
            log "generating desk-0.2.2.tar.gz from the DEsk git checkout"
            git -C /work/DEsk archive --format=tar.gz --prefix=desk-0.2.2/ v0.2.2 \
                -o "$SOURCES/desk-0.2.2.tar.gz"
        else
            die "desk source not found: set up /work/DEsk or place desk-0.2.2.tar.gz in $SOURCES"
        fi
    fi
    build_one desk desk.spec "desk-0.2.2.tar.gz" \
        cb13b3e8ea8941666e2c4d0cabd05c9aecdb998b9fef10e56d56f696e3c2e0ee || true
fi

if [ ${#ONLY[@]} -eq 0 ] || printf '%s\n' "${ONLY[@]}" | grep -qx repo; then
    refresh_repo
fi

log "Meja package build finished"