Name:           gtkgreet
Version:        0.8
Release:        100%{?dist}
Summary:        GTK3 graphical greeter for greetd

License:        GPL-3.0-only
URL:            https://kl.wtf/projects/gtkgreet
%global _build_id_links none
# Upstream gtkgreet 0.8 release tarball. The build script verifies the
# SHA-256 before rpmbuild sees it.
Source0:        gtkgreet-%{version}.tar.gz
# sha256 e5c70219da191a60e2e009412603e05c36cee15bbbf7657dbbeaa1d21a692873

BuildRequires:  gcc
BuildRequires:  meson
BuildRequires:  ninja-build
BuildRequires:  pkgconf-pkg-config
BuildRequires:  gtk3-devel
BuildRequires:  json-c-devel

%description
gtkgreet is a GTK3 greeter for greetd. It runs under a Wayland compositor
such as cage and draws the greetd login prompt in GTK3. This build disables
layer-shell support because DEsk has no layer shell, and it disables man
page generation to keep the package to the binary.

%prep
%autosetup -n gtkgreet-%{version}

%build
%meson -Dlayershell=disabled -Dman-pages=disabled
%meson_build

%install
%meson_install

%files
%license LICENSE
%doc README.md
%{_bindir}/gtkgreet
%exclude /usr/lib/.build-id
%{_datadir}/locale/*/LC_MESSAGES/gtkgreet.mo

%changelog
* Sat Dec 05 2026 Meja package factory <meja@localhost> - 0.8-1
- Build gtkgreet 0.8 with GTK3 and json-c, with layer-shell disabled.
