Name:           xdg-desktop-portal-wlr
Version:        0.9.0
Release:        100%{?dist}
Summary:        Wayland desktop portal backend for wlroots compositors

License:        MIT
URL:            https://github.com/emersion/xdg-desktop-portal-wlr
Source0:        %{url}/archive/refs/tags/v%{version}.tar.gz
# sha256 b1ffd69748e565a2628ac2a6837f9e46697d6e44a0f11d2719b46d99572f1c13

BuildRequires:  gcc
BuildRequires:  meson
BuildRequires:  ninja-build
BuildRequires:  pkgconf-pkg-config
BuildRequires:  python3
BuildRequires:  wayland-devel
BuildRequires:  wayland-protocols-devel >= 1.24
BuildRequires:  pipewire-devel
BuildRequires:  inih-devel
BuildRequires:  mesa-libgbm-devel
BuildRequires:  libdrm-devel
BuildRequires:  systemd-devel

%description
xdg-desktop-portal-wlr is the wlroots backend for xdg-desktop-portal.  It
provides the Screenshot and ScreenCast interfaces used by browsers and video
call apps.  This build uses the compositor's wlr-screencopy protocol and
PipeWire for streaming; it does not require wlroots 0.20 or ext-image-copy.

%prep
%autosetup -n xdg-desktop-portal-wlr-%{version}

# systemd is disabled only for the user unit; the portal is D-Bus activated
# by xdg-desktop-portal, and the image does not run a systemd user manager in
# the session. sd-bus still uses libsystemd. Man pages are disabled to keep
# the package to the backend and its portal file.
%build
%meson -Dsystemd=disabled -Dman-pages=disabled -Dsd-bus-provider=libsystemd
%meson_build

%install
%meson_install

%files
%license LICENSE
%{_libexecdir}/xdg-desktop-portal-wlr
%{_datadir}/xdg-desktop-portal/portals/wlr.portal
%{_datadir}/dbus-1/services/org.freedesktop.impl.portal.desktop.wlr.service

%changelog
* Sat Dec 05 2026 Meja package factory <meja@localhost> - 0.9.0-100
- Build xdg-desktop-portal-wlr 0.9.0 against wlroots 0.18 screencopy.