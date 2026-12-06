Name:           agreety
Version:        0.10.3
Release:        100%{?dist}
Summary:        Simple text-based greeter for greetd

License:        GPL-3.0-only
URL:            https://kl.wtf/projects/agreety
%global _build_id_links none
# Upstream greetd 0.10.3 tarball. agreety lives in the greetd repository as
# a workspace member, so this spec uses the same source tarball and SHA-256
# as the greetd spec. The build script verifies the file before rpmbuild
# sees it.
Source0:        greetd-%{version}.tar.gz
# sha256 ee5cb70e0add4ca9c9fe57e47581ab0002d44c07743fb5492469f3b570db640b

BuildRequires:  cargo
BuildRequires:  rust
BuildRequires:  gcc
BuildRequires:  make
BuildRequires:  pam-devel
BuildRequires:  pkgconf-pkg-config

%description
agreety is a small text-based greeter for greetd. It looks like agetty and
login(1), reads a username and password, and asks greetd to create a
session. It is the text login fallback beside the graphical gtkgreet.

%prep
%autosetup -n greetd-%{version}

# Build the greetd workspace with agreety. Building the workspace together
# is required: the nix crate feature that exposes utsname is enabled by the
# greetd member, and agreety imports nix::sys::utsname. Vendoring the
# workspace makes the build offline. The vendor tree is a build artifact.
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
install -D -m755 target/release/agreety %{buildroot}%{_bindir}/agreety

%files
%license LICENSE
%doc README.md
%{_bindir}/agreety
%exclude /usr/lib/.build-id

%changelog
* Sat Dec 05 2026 Meja package factory <meja@localhost> - 0.10.3-1
- Build agreety 0.10.3 from the greetd upstream source tarball with cargo.
