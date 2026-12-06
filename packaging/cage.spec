Name:           cage
Version:        0.2.0
Release:        100%{?dist}
Summary:        A minimal Wayland kiosk compositor

License:        MIT
URL:            https://github.com/cage-kiosk/cage
%global _build_id_links none
# Upstream cage 0.2.0 release tarball. The build script verifies the
# SHA-256 before rpmbuild sees it.
Source0:        cage-%{version}.tar.gz
# sha256 557c194d18af7202a9ec2e8be6dd7129f6c16d0f4528f4079ba26ccd57b6ef88

BuildRequires:  gcc
BuildRequires:  meson
BuildRequires:  ninja-build
BuildRequires:  pkgconf-pkg-config
BuildRequires:  wayland-devel
BuildRequires:  wayland-protocols-devel
BuildRequires:  libxkbcommon-devel
BuildRequires:  pixman-devel
BuildRequires:  wlroots0.18-devel

%description
Cage is a minimal Wayland kiosk compositor. It starts one fullscreen
application and provides the DRM, input, and session integration that
application needs. greetd runs cage as the greeter compositor and
gtkgreet as the greeter client.

This build is 0.2.0 because it is the newest release whose Meson build
requires wlroots-0.18. The later releases require wlroots-0.19 and
wlroots-0.20, which would conflict with the wlroots 0.18 stack that
DEsk and its session are built against.

%prep
%autosetup -n cage-%{version}

%build
%meson -Dman-pages=disabled
%meson_build

%install
%meson_install

%files
%license LICENSE
%doc README.md
%{_bindir}/cage
%exclude /usr/lib/.build-id

%changelog
* Sun Dec 06 2026 Meja package factory <meja@localhost> - 0.2.0-1
- Build cage 0.2.0 against wlroots 0.18 for the greetd greeter.