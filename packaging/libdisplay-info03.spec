Name:           libdisplay-info03
Version:        0.3.0
Release:        100%{?dist}
Summary:        libdisplay-info 0.3.0 soname compatibility for wlroots 0.18
License:        MIT
URL:            https://gitlab.freedesktop.org/emersion/libdisplay-info
Source0:        libdisplay-info-0.3.0.tar.xz
# sha256 6ae77cd937f9cf7d1321d35c116062c4911e8447010a6a713ac4286f7a9d5987
BuildArch:      x86_64

BuildRequires:  gcc
BuildRequires:  meson
BuildRequires:  ninja-build
BuildRequires:  pkgconf-pkg-config
BuildRequires:  pkgconfig(hwdata)

%description
This is a compatibility package that provides the libdisplay-info 0.3.0
shared library and its libdisplay-info.so.3 soname. It is not a replacement
for libdisplay-info 0.4.0; it exists so wlroots 0.18.3 can run alongside
mutter/GDM's libdisplay-info 0.4.0 in the same image.

%prep
%autosetup -n libdisplay-info-0.3.0

%build
%meson -Ddefault_library=shared
%meson_build

%install
%meson_install
# This package carries the runtime soname only. The headers, unversioned
# link, pkgconfig file, and command-line tool belong to development or
# tooling packages, not this compatibility package.
rm -rf %{buildroot}/usr/include/libdisplay-info
rm -f %{buildroot}/usr/bin/di-edid-decode
rm -f %{buildroot}/usr/lib64/libdisplay-info.so
rm -f %{buildroot}/usr/lib64/pkgconfig/libdisplay-info.pc

%files
%{_libdir}/libdisplay-info.so.0.3.0
%{_libdir}/libdisplay-info.so.3
%license LICENSE

%changelog
* Sat Dec 05 2026 Meja <meja@example.invalid> - 0.3.0-100
- Build from the upstream 0.3.0 source. Replace the TunaOS payload repack.
