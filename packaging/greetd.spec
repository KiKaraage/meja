Name:           greetd
Version:        0.10.3
Release:        100%{?dist}
Summary:        Minimal and flexible login manager daemon

License:        GPL-3.0-only
URL:            https://kl.wtf/projects/greetd
%global _build_id_links none
# Upstream greetd 0.10.3 tarball. The build script verifies the SHA-256
# before rpmbuild sees it. greetd and agreety share this source tree; agreety
# is a workspace member of the same repository.
Source0:        greetd-%{version}.tar.gz
# sha256 ee5cb70e0add4ca9c9fe57e47581ab0002d44c07743fb5492469f3b570db640b

BuildRequires:  cargo
BuildRequires:  rust
BuildRequires:  gcc
BuildRequires:  make
BuildRequires:  pam-devel
BuildRequires:  pkgconf-pkg-config

%description
greetd is a minimal and flexible login manager daemon. It starts any
command after a successful PAM authentication and does not assume an X
session. This package installs the daemon, its default configuration, and
the systemd unit that starts it.

%prep
%autosetup -n greetd-%{version}

# The greetd 0.10.3 build has a Rust workspace. Build the workspace once so
# the feature set of the whole tree is visible to every member, then vendor
# the crates for an offline build. The vendor tree is a build artifact and is
# not installed.
cargo vendor --locked vendor
mkdir -p .cargo
cat > .cargo/config.toml <<'EOF'
[source.crates-io]
replace-with = "vendored-sources"

[source.vendored-sources]
directory = "vendor"
EOF

%build
cargo build --release --locked --offline

%install
install -D -m755 target/release/greetd %{buildroot}%{_bindir}/greetd
install -D -m644 greetd.service %{buildroot}%{_unitdir}/greetd.service
install -D -m644 config.toml %{buildroot}%{_sysconfdir}/greetd/config.toml
# greetd 0.10.3 does not ship a PAM service file. This is the standard
# stack used by the Debian greetd package: authenticate with the system
# PAM stack, then set up the session with the system session stack.
install -D -m644 /dev/null %{buildroot}%{_sysconfdir}/pam.d/greetd
cat > %{buildroot}%{_sysconfdir}/pam.d/greetd <<'PAM_EOF'
auth required pam_securetty.so
auth substack system-auth
auth include postlogin
account required pam_nologin.so
account include system-auth
password include system-auth
session optional pam_keyinit.so revoke
session required pam_limits.so
session include system-auth
PAM_EOF

%files
%license LICENSE
%doc README.md
%{_bindir}/greetd
%exclude /usr/lib/.build-id
%{_unitdir}/greetd.service
%config(noreplace) %{_sysconfdir}/greetd/config.toml
%config(noreplace) /etc/pam.d/greetd

%changelog
* Sat Dec 05 2026 Meja package factory <meja@localhost> - 0.10.3-1
- Build greetd 0.10.3 from the upstream source tarball with cargo.
