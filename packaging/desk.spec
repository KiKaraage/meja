Name:           desk
Version:        0.2.2
Release:        100%{?dist}
Summary:        A skeuomorphic Wayland desktop

License:        MIT
URL:            https://github.com/fyzugx/DEsk
# DEsk v0.2.2 source archive. The build script verifies the SHA-256 before
# rpmbuild sees it.
Source0:        desk-0.2.2.tar.gz
# sha256 cb13b3e8ea8941666e2c4d0cabd05c9aecdb998b9fef10e56d56f696e3c2e0ee

BuildRequires:  gcc
BuildRequires:  meson
BuildRequires:  ninja-build
BuildRequires:  pkgconf-pkg-config
BuildRequires:  python3
BuildRequires:  wayland-devel
BuildRequires:  wayland-protocols-devel
BuildRequires:  libxkbcommon-devel
BuildRequires:  libinput-devel
BuildRequires:  cairo-devel
BuildRequires:  pango-devel
BuildRequires:  gtk3-devel
BuildRequires:  pixman-devel
BuildRequires:  fontconfig-devel
BuildRequires:  freetype-devel
BuildRequires:  libdrm-devel
BuildRequires:  libglvnd-devel
BuildRequires:  mesa-libEGL-devel
BuildRequires:  mesa-libgbm-devel
BuildRequires:  systemd-devel
BuildRequires:  pulseaudio-libs-devel
BuildRequires:  pam-devel
BuildRequires:  libxcb-devel
BuildRequires:  xcb-util-wm-devel
BuildRequires:  wlroots0.18-devel

%description
%{summary}.

DEsk draws the desk: windows as sheets of paper on a walnut desk, the
drawer, the bookcase, the post box, and the Control Panel. This package
builds the compositor, its session and helper scripts, Shell Settings, the
Experience Index, the optional GTK3 notebook/look/mat helpers, the theme and
icon sets, the portal configuration, and the PAM service for the screen
lock.

%prep
%autosetup -n desk-%{version}

%build
%meson
%meson_build

%install
%meson_install

%files
%license LICENSE
%doc README.md
%{_bindir}/desk
%{_bindir}/desk-*
%{_datadir}/desk
%{_datadir}/applications/desk*.desktop
%{_datadir}/applications/desk-mimeapps.list
%{_datadir}/wayland-sessions/desk.desktop
%{_datadir}/xdg-desktop-portal/desk-portals.conf
/etc/pam.d/desk
/etc/xdg/xdg-desktop-portal-wlr/DEsk
%{_datadir}/icons/DEsk
%{_datadir}/themes/DEsk
%{_datadir}/icons/hicolor/128x128/apps/desk*.png
%{_datadir}/icons/hicolor/512x512/apps/desk.png

%post
if [ -x /usr/bin/gtk-update-icon-cache ]; then
    /usr/bin/gtk-update-icon-cache -q -f /usr/share/icons/hicolor || true
fi
if [ -x /usr/bin/update-desktop-database ]; then
    /usr/bin/update-desktop-database -q /usr/share/applications || true
fi

%postun
if [ -x /usr/bin/gtk-update-icon-cache ]; then
    /usr/bin/gtk-update-icon-cache -q -f /usr/share/icons/hicolor || true
fi
if [ -x /usr/bin/update-desktop-database ]; then
    /usr/bin/update-desktop-database -q /usr/share/applications || true
fi

%changelog
* Sat Dec 05 2026 Meja package factory <meja@localhost> - 0.2.2-1
- Build DEsk 0.2.2 against the local wlroots 0.18.3 package.