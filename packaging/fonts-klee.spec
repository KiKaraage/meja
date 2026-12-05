Name:           fonts-klee
Version:        1.0003
Release:        100%{?dist}
Summary:        Klee One handwriting fonts
License:        OFL
URL:            https://fonts.google.com/specimen/Klee+One
Source0:        https://github.com/google/fonts/raw/main/ofl/kleeone/KleeOne-Regular.ttf
Source1:        https://github.com/google/fonts/raw/main/ofl/kleeone/KleeOne-SemiBold.ttf
Source2:        https://github.com/google/fonts/raw/main/ofl/kleeone/OFL.txt
BuildArch:      noarch

# DEsk uses Klee One for its handwriting faces.  The font files are the
# upstream Google Fonts release; the OFL is installed with them.
%description
Klee One is a handwriting font used by DEsk for its notes and memo pad.
This package installs the upstream Regular and SemiBold TTF files and the
SIL Open Font License.

%prep
mkdir -p src
cp %{SOURCE0} %{SOURCE1} %{SOURCE2} src/

%build
# Font-only package.

%install
rm -rf %{buildroot}
install -d %{buildroot}/usr/share/fonts/google-klee \
         %{buildroot}/usr/share/licenses/fonts-klee
install -pm644 src/KleeOne-Regular.ttf src/KleeOne-SemiBold.ttf \
    %{buildroot}/usr/share/fonts/google-klee/
install -pm644 src/OFL.txt %{buildroot}/usr/share/licenses/fonts-klee/OFL.txt

%files
/usr/share/fonts/google-klee/KleeOne-Regular.ttf
/usr/share/fonts/google-klee/KleeOne-SemiBold.ttf
/usr/share/licenses/fonts-klee/OFL.txt

%changelog
* Sat Dec 05 2026 Meja <meja@example.invalid> - 1.0003-100
- Package Klee One from the upstream Google Fonts TTFs with the OFL.