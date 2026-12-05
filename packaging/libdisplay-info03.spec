Name:           libdisplay-info03
Version:        0.3.0
Release:        100%{?dist}
Summary:        libdisplay-info 0.3.0 soname compatibility for wlroots 0.18
License:        MIT
URL:            https://gitlab.freedesktop.org/wayland/libdisplay-info
BuildArch:      x86_64

# The 0.3.0 library provides libdisplay-info.so.3, which wlroots 0.18.3 and
# DEsk link against.  Utah's factory also provides libdisplay-info 0.4.0
# (libdisplay-info.so.4) for mutter/GDM.  The two sonames can coexist, but
# the RPM names collide, so this package carries the 0.3.0 payload under a
# distinct name.  Source is the Hummingbird TunaOS build; the signature was
# verified with the TunaOS key before use.
Source0:        libdisplay-info-0.3.0-2.1.bfin1.x86_64.rpm

%description
This is a compatibility package that provides the libdisplay-info 0.3.0
shared library and its libdisplay-info.so.3 soname.  It is not a replacement
for libdisplay-info 0.4.0; it exists so wlroots 0.18.3 can run alongside
mutter/GDM's libdisplay-info 0.4.0 in the same image.

%prep
mkdir -p payload
rpm2cpio %{SOURCE0} | (cd payload && cpio -idm --quiet)

%build
# Payload-only compatibility package.

%install
rm -rf %{buildroot}
mkdir -p %{buildroot}/usr/lib64 \
         %{buildroot}/usr/share/licenses/libdisplay-info03
cp -a payload/usr/lib64/libdisplay-info.so.0.3.0 \
      payload/usr/lib64/libdisplay-info.so.3 \
      %{buildroot}/usr/lib64/
cp -a payload/usr/share/licenses/libdisplay-info/LICENSE \
      %{buildroot}/usr/share/licenses/libdisplay-info03/LICENSE

%files
/usr/lib64/libdisplay-info.so.0.3.0
/usr/lib64/libdisplay-info.so.3
/usr/share/licenses/libdisplay-info03/LICENSE

%changelog
* Sat Dec 05 2026 Meja <meja@example.invalid> - 0.3.0-100
- Compatibility package for libdisplay-info 0.3.0 soname.