Name:           libseat
Version:        0.9.3
Release:        100%{?dist}
Summary:        Seat management library and seatd daemon

License:        MIT
URL:            https://github.com/kennylevinsen/seatd
# Upstream seatd 0.9.3 archive. The SHA-256 is recorded here because the
# Hummingbird build container is offline-friendly and rpmbuild's URL fragment
# handling is not worth depending on; the build script verifies the tarball
# before rpmbuild sees it.
Source0:        seatd-0.9.3.tar.gz
# sha256 302564d54d8e28191fadfd734f2675ecb0c9e0615a58011b89ef15dfa4dbaa96

BuildRequires:  gcc
BuildRequires:  meson
BuildRequires:  ninja-build
BuildRequires:  pkgconf-pkg-config
BuildRequires:  systemd-devel

%description
libseat is a library for seat management. It provides a simple API for
acquiring and releasing seats, and the seatd daemon that manages them.
The logind backend is used so the library follows the systemd session of
the compositor.

%package devel
Summary:        Development files for libseat
Requires:       libseat%{?_isa} = %{version}-%{release}

%description devel
The libseat-devel package contains the header file, the unversioned shared
library link, and the pkg-config file needed to build against libseat.

%prep
%setup -q -n seatd-0.9.3

%build
%meson -Dlibseat-logind=systemd -Dman-pages=disabled
%meson_build

%install
%meson_install

%files
%license LICENSE
%{_libdir}/libseat.so.*
%{_bindir}/seatd
%{_bindir}/seatd-launch

%files devel
%{_includedir}/libseat.h
%{_libdir}/libseat.so
%{_libdir}/pkgconfig/libseat.pc

%post -p /sbin/ldconfig
%postun -p /sbin/ldconfig

%changelog
* Sat Dec 05 2026 Meja package factory <meja@localhost> - 0.9.3-1
- Build libseat 0.9.3 with the systemd logind backend for Hummingbird.