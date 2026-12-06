#!/usr/bin/env bash
# Build the Meja packages incrementally and refresh the local RPM repository.
#
# Run inside the meja-build container (or any Hummingbird/Fedora 44 buildroot
# with the packages in packaging/BuildRequires installed):
#
#   packaging/build.sh                  build the Meja packages and fonts; refresh repo/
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
# Patches sit beside the specs in packaging/ and are sources for rpmbuild.
cp -f "$SPECS"/*.patch "$SOURCES"/ 2>/dev/null || true

LOG="$LOGS/build.log"
STEP=0
BUILT=0
BUILT_RPMS=()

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

build_spec() {
    local name=$1 spec=$2
    STEP=$((STEP + 1))
    BUILT=1
    log "=== BUILD $name ($spec) ==="
    cp -f "$SPECS/$spec" "$TOP/SPECS/"
    run rpmbuild -bb --define "_topdir $TOP" "$TOP/SPECS/$spec"
    local rpms
    rpms=$(find "$TOP/RPMS" -name "${name}-*.rpm" ! -name '*-debuginfo-*.rpm' ! -name '*-debugsource-*.rpm' | sort)
    [ -n "$rpms" ] || die "no RPM produced for $name"
    log "OK $name"
    while IFS= read -r rpm; do
        [ -n "$rpm" ] && BUILT_RPMS+=("$rpm")
    done <<< "$rpms"
    printf '%s\n' "$rpms"
}

build_one() {
    local name=$1 spec=$2 source=$3 expected=$4
    if [ -n "$source" ]; then
        [ -f "$SOURCES/$source" ] || die "missing source $SOURCES/$source"
        verify_sha "$SOURCES/$source" "$expected"
    fi
    build_spec "$name" "$spec"
}

refresh_repo() {
    STEP=$((STEP + 1))
    log "=== REFRESH $REPO ==="
    mkdir -p "$REPO"
    find "$REPO" -maxdepth 1 -type d -name repodata -exec rm -rf {} +
    if [ ${#BUILT_RPMS[@]} -gt 0 ]; then
        local rpm name
        for rpm in "${BUILT_RPMS[@]}"; do
            name=$(rpm -qp --qf '%{NAME}\n' "$rpm")
            find "$REPO" -maxdepth 1 -type f -name "${name}-*.rpm" -delete
            cp -f "$rpm" "$REPO/"
        done
    fi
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

if want libdisplay-info03 || want wlroots || [ ${#ONLY[@]} -eq 0 ]; then
    # Build the 0.3.0 soname from the upstream source. This package is on
    # the critical path. Stop on failure so the repo is not refreshed with
    # a partial or stale build.
    fetch "https://gitlab.freedesktop.org/emersion/libdisplay-info/-/releases/0.3.0/downloads/libdisplay-info-0.3.0.tar.xz" \
        "$SOURCES/libdisplay-info-0.3.0.tar.xz" \
        6ae77cd937f9cf7d1321d35c116062c4911e8447010a6a713ac4286f7a9d5987
    build_one libdisplay-info03 libdisplay-info03.spec \
        libdisplay-info-0.3.0.tar.xz \
        6ae77cd937f9cf7d1321d35c116062c4911e8447010a6a713ac4286f7a9d5987
fi

if want wlroots || [ ${#ONLY[@]} -eq 0 ]; then
    fetch "https://gitlab.freedesktop.org/wlroots/wlroots/-/releases/0.18.3/downloads/wlroots-0.18.3.tar.gz" \
        "$SOURCES/wlroots-0.18.3.tar.gz" \
        164a7c8bf9f8ae2c1fb00e7bddb6f08cad7e81b3eb35577b48483b1ac265a087
    build_one wlroots0.18 wlroots0.18.spec "wlroots-0.18.3.tar.gz" \
        164a7c8bf9f8ae2c1fb00e7bddb6f08cad7e81b3eb35577b48483b1ac265a087 || true
fi

if want cage || [ ${#ONLY[@]} -eq 0 ]; then
    # Cage 0.2.0 is the newest release that builds against the Meja
    # wlroots 0.18 stack. 0.2.1 needs wlroots-0.19 and the 0.3.x
    # releases need wlroots-0.20, so they are not an option here.
    fetch "https://github.com/cage-kiosk/cage/releases/download/v0.2.0/cage-0.2.0.tar.gz" \
        "$SOURCES/cage-0.2.0.tar.gz" \
        557c194d18af7202a9ec2e8be6dd7129f6c16d0f4528f4079ba26ccd57b6ef88
    build_one cage cage.spec "cage-0.2.0.tar.gz" \
        557c194d18af7202a9ec2e8be6dd7129f6c16d0f4528f4079ba26ccd57b6ef88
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

if want greetd || want agreety || [ ${#ONLY[@]} -eq 0 ]; then
    # greetd and agreety share one upstream source tree. agreety is a Rust
    # workspace member of the greetd repository, so both packages build from
    # the same tarball and SHA-256.
    fetch "https://git.sr.ht/~kennylevinsen/greetd/archive/0.10.3.tar.gz" \
        "$SOURCES/greetd-0.10.3.tar.gz" \
        ee5cb70e0add4ca9c9fe57e47581ab0002d44c07743fb5492469f3b570db640b
    if want greetd || [ ${#ONLY[@]} -eq 0 ]; then
        build_one greetd greetd.spec "greetd-0.10.3.tar.gz" \
            ee5cb70e0add4ca9c9fe57e47581ab0002d44c07743fb5492469f3b570db640b
    fi
    if want agreety || [ ${#ONLY[@]} -eq 0 ]; then
        build_one agreety agreety.spec "greetd-0.10.3.tar.gz" \
            ee5cb70e0add4ca9c9fe57e47581ab0002d44c07743fb5492469f3b570db640b
    fi
fi

if want gtkgreet || [ ${#ONLY[@]} -eq 0 ]; then
    fetch "https://git.sr.ht/~kennylevinsen/gtkgreet/archive/0.8.tar.gz" \
        "$SOURCES/gtkgreet-0.8.tar.gz" \
        e5c70219da191a60e2e009412603e05c36cee15bbbf7657dbbeaa1d21a692873
    build_one gtkgreet gtkgreet.spec "gtkgreet-0.8.tar.gz" \
        e5c70219da191a60e2e009412603e05c36cee15bbbf7657dbbeaa1d21a692873
fi

if want google-noto-sans-cjk-fonts || [ ${#ONLY[@]} -eq 0 ]; then
    fetch "https://github.com/googlefonts/noto-cjk/releases/download/Sans2.004/03_NotoSansCJK-OTC.zip" \
        "$SOURCES/03_NotoSansCJK-OTC.zip" \
        528f4e1b25ff3badb0321b38d015d954c4c0de926c7830ef50e4a1948f6a3eed
    cp -f "$SPECS"/fonts/* "$SOURCES"/
    build_spec google-noto-sans-cjk-fonts google-noto-sans-cjk-fonts.spec
fi

if want google-noto-serif-cjk-fonts || [ ${#ONLY[@]} -eq 0 ]; then
    fetch "https://github.com/googlefonts/noto-cjk/releases/download/Serif2.003/04_NotoSerifCJKOTC.zip" \
        "$SOURCES/04_NotoSerifCJKOTC.zip" \
        c76ed8fd491ce98182ec6430238b90a1eabea8857c7db64e9037efa38e198a31
    cp -f "$SPECS"/fonts/* "$SOURCES"/
    build_spec google-noto-serif-cjk-fonts google-noto-serif-cjk-fonts.spec
fi

if want fonts-klee || [ ${#ONLY[@]} -eq 0 ]; then
    fetch "https://github.com/google/fonts/raw/main/ofl/kleeone/KleeOne-Regular.ttf" \
        "$SOURCES/KleeOne-Regular.ttf" \
        bf4063f030cc2ae6adf0a11424a1888e5c0eb4438f1f6d02f52294af868e9b3a
    fetch "https://github.com/google/fonts/raw/main/ofl/kleeone/KleeOne-SemiBold.ttf" \
        "$SOURCES/KleeOne-SemiBold.ttf" \
        b031ec426c23ca1143ef1f7d58bee7a79efe119ed654152f121c922202b303fd
    fetch "https://github.com/google/fonts/raw/main/ofl/kleeone/OFL.txt" \
        "$SOURCES/OFL.txt" \
        e376b0df8e8a2345a9533db6f0a5333a1107975569ad9d1973a7ee557161ca38
    build_spec fonts-klee fonts-klee.spec
fi

if want pam_oo7 || [ ${#ONLY[@]} -eq 0 ]; then
    # The pinned factory module starts the oo7 login helper inside login's
    # session. A text-console login hangs the terminal up when it hands over to
    # the shell, and the SIGHUP kills the helper before oo7-daemon collects the
    # secret. Meja rebuilds only the PAM module from the same commit with the
    # upstream e55a1b1 detach fix; the daemon, CLI, and portal stay factory.
    fetch "https://codeload.github.com/linux-credentials/oo7/tar.gz/e91b98a7235a4971c6cbb7f0533034afc8a8f618" \
        "$SOURCES/oo7-e91b98a.tar.gz" \
        e74d00748676ae1ac31bc5154370717b4feafefcfca228305877cf841e7c8484
    build_one pam_oo7 pam_oo7.spec "oo7-e91b98a.tar.gz" \
        e74d00748676ae1ac31bc5154370717b4feafefcfca228305877cf841e7c8484
fi

if want xdg-desktop-portal-wlr || [ ${#ONLY[@]} -eq 0 ]; then
    fetch "https://github.com/emersion/xdg-desktop-portal-wlr/archive/refs/tags/v0.9.0.tar.gz" \
        "$SOURCES/v0.9.0.tar.gz" \
        b1ffd69748e565a2628ac2a6837f9e46697d6e44a0f11d2719b46d99572f1c13
    build_one xdg-desktop-portal-wlr xdg-desktop-portal-wlr.spec \
        "v0.9.0.tar.gz" \
        b1ffd69748e565a2628ac2a6837f9e46697d6e44a0f11d2719b46d99572f1c13 || true
fi

if want fonts-dejavu-core || [ ${#ONLY[@]} -eq 0 ]; then
    fetch "https://github.com/dejavu-fonts/dejavu-fonts/releases/download/version_2_37/dejavu-fonts-ttf-2.37.tar.bz2" \
        "$SOURCES/dejavu-fonts-ttf-2.37.tar.bz2" \
        fa9ca4d13871dd122f61258a80d01751d603b4d3ee14095d65453b4e846e17d7
    build_one fonts-dejavu-core fonts-dejavu-core.spec dejavu-fonts-ttf-2.37.tar.bz2 \
        fa9ca4d13871dd122f61258a80d01751d603b4d3ee14095d65453b4e846e17d7
fi

if [ ${#ONLY[@]} -eq 0 ] || printf '%s\n' "${ONLY[@]}" | grep -qx repo || [ "$BUILT" -eq 1 ]; then
    refresh_repo
fi

log "Meja package build finished"