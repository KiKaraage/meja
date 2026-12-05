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
# The command-line tool is not part of the runtime or devel packages.
rm -f %{buildroot}/usr/bin/di-edid-decode

%files
%{_libdir}/libdisplay-info.so.0.3.0
%{_libdir}/libdisplay-info.so.3
%license LICENSE

%package devel
Summary: Development files for libdisplay-info03
Requires: %{name}%{?_isa} = %{version}-%{release}

%description devel
The libdisplay-info03-devel package contains the headers, the unversioned
shared library link, and the pkg-config file needed to build against
libdisplay-info 0.3.0.

%files devel
%{_includedir}/libdisplay-info
%{_libdir}/libdisplay-info.so
%{_libdir}/pkgconfig/libdisplay-info.pc

%changelog
* Sat Dec 05 2026 Meja <meja@example.invalid> - 0.3.0-100
- Build from the upstream 0.3.0 source. Add the devel subpackage.
