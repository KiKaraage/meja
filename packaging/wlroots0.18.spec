Name:           wlroots0.18
Version:        0.18.3
Release:        100%{?dist}
Summary:        A modular Wayland compositor library

License:        MIT
URL:            https://gitlab.freedesktop.org/wlroots/wlroots
# Upstream wlroots 0.18.3 release tarball. The build script verifies the
# SHA-256 before rpmbuild sees it.
Source0:        wlroots-0.18.3.tar.gz
# sha256 164a7c8bf9f8ae2c1fb00e7bddb6f08cad7e81b3eb35577b48483b1ac265a087

# Built for DEsk's 0.18 API gate. The options below are the ones DEsk's
# installer uses: Xwayland and the DRM/libinput/X11 backends, GLES2/GBM,
# session support, and no libliftoff, colour management or xcb-errors.
BuildRequires:  gcc
BuildRequires:  meson
BuildRequires:  ninja-build
BuildRequires:  pkgconf-pkg-config
BuildRequires:  python3
BuildRequires:  wayland-devel
BuildRequires:  wayland-protocols-devel
BuildRequires:  libdrm-devel
BuildRequires:  libinput-devel
BuildRequires:  libxkbcommon-devel
BuildRequires:  libseat-devel
BuildRequires:  libdisplay-info03-devel
BuildRequires:  hwdata-devel
BuildRequires:  libX11-devel
BuildRequires:  libxcb-devel
BuildRequires:  xcb-util-renderutil-devel
BuildRequires:  libglvnd-devel
BuildRequires:  mesa-libEGL-devel
BuildRequires:  mesa-libgbm-devel
BuildRequires:  xorg-x11-server-Xwayland-devel
BuildRequires:  pixman-devel
BuildRequires:  libudev-devel

%description
%{summary}.

wlroots 0.18 is the compositor library DEsk is written against. This
package builds the release with the options DEsk needs: Xwayland, the
DRM/libinput/X11 backends, GLES2 and GBM, session support, and no
libliftoff, colour management or xcb-errors.

%package        devel
Summary:        Development files for %{name}
Requires:       %{name}%{?_isa} = %{version}-%{release}
Conflicts:      pkgconfig(wlroots)

%description    devel
Development files for %{name}: the wlroots-0.18 headers and the
wlroots-0.18.pc pkg-config file.

%prep
%autosetup -n wlroots-%{version}

%build
%meson \
    -Dexamples=false \
    -Dwerror=false \
    -Dbackends=drm,libinput,x11 \
    -Drenderers=gles2 \
    -Dallocators=gbm \
    -Dsession=enabled \
    -Dxwayland=enabled \
    -Dlibliftoff=disabled \
    -Dcolor-management=disabled \
    -Dxcb-errors=disabled \
    -Dicon_directory=/usr/share/icons
%meson_build

%install
%meson_install

%files
%license LICENSE
%doc README.md
%{_libdir}/libwlroots-0.18.so

%files devel
%{_includedir}/wlroots-0.18/wlr
%{_libdir}/pkgconfig/wlroots-0.18.pc

%changelog
* Sat Dec 05 2026 Meja package factory <meja@localhost> - 0.18.3-1
- Build wlroots 0.18.3 with the options DEsk 0.2.2 requires.