Name:           fonts-dejavu-core
Version:        2.37
Release:        100%{?dist}
Summary:        DejaVu core fonts: Sans, Serif, and Sans Mono
License:        Bitstream-Vera AND LicenseRef-Fedora-Public-Domain
URL:            https://dejavu-fonts.github.io/
Source0:        https://github.com/dejavu-fonts/dejavu-fonts/releases/download/version_2_37/dejavu-fonts-ttf-2.37.tar.bz2
BuildArch:      noarch

# DEsk's Dockerfile installs fonts-dejavu-core for foot's monospace and as
# a generic fallback.  The core TTF release is enough; the LGC subsets and
# the source build are not needed by DEsk.
%description
DejaVu is a font family based on Bitstream Vera.  This package installs the
core DejaVu Sans, Serif, and Sans Mono TrueType fonts, the upstream fontconfig
configuration, and the license.

%prep
%autosetup -c -n dejavu-fonts-ttf-2.37

%build
# Font-only package.

%install
rm -rf %{buildroot}
install -d %{buildroot}/usr/share/fonts/dejavu \
         %{buildroot}/usr/share/fontconfig/conf.avail \
         %{buildroot}/usr/share/licenses/fonts-dejavu-core
install -pm644 dejavu-fonts-ttf-2.37/ttf/DejaVuSans.ttf \
               dejavu-fonts-ttf-2.37/ttf/DejaVuSans-*.ttf \
               dejavu-fonts-ttf-2.37/ttf/DejaVuSansCondensed*.ttf \
               dejavu-fonts-ttf-2.37/ttf/DejaVuSerif*.ttf \
               dejavu-fonts-ttf-2.37/ttf/DejaVuSansMono*.ttf \
    %{buildroot}/usr/share/fonts/dejavu/
install -pm644 dejavu-fonts-ttf-2.37/fontconfig/*.conf %{buildroot}/usr/share/fontconfig/conf.avail/
install -pm644 dejavu-fonts-ttf-2.37/LICENSE %{buildroot}/usr/share/licenses/fonts-dejavu-core/LICENSE

%files
/usr/share/fonts/dejavu/*.ttf
/usr/share/fontconfig/conf.avail/*.conf
/usr/share/licenses/fonts-dejavu-core/LICENSE

%changelog
* Sat Dec 05 2026 Meja <meja@example.invalid> - 2.37-100
- Package the core DejaVu TTF fonts with the upstream fontconfig files and license.