Name:           pam_oo7
# Same upstream commit as the pinned Utah oo7 packages. Meja rebuilds only the
# PAM module, so the daemon, CLI, and portal stay exactly as the factory built
# them. The rebuild carries the upstream e55a1b1 fix, which keeps the login
# helper alive after a text-console login. See the patch and docs/decisions.md.
Version:        0.7.0~beta^1.e91b98a
Release:        100%{?dist}
Summary:        PAM module that delivers the login password to oo7

License:        MIT AND (Apache-2.0 OR MIT) AND Unicode-3.0
URL:            https://github.com/linux-credentials/oo7

%global commit e91b98a7235a4971c6cbb7f0533034afc8a8f618
%global shortcommit %{sub %{commit} 1 7}
# The GitHub commit archive. build.sh verifies the SHA-256 before rpmbuild.
Source0:        oo7-%{shortcommit}.tar.gz
# sha256 e74d00748676ae1ac31bc5154370717b4feafefcfca228305877cf841e7c8484
Patch0:         pam_oo7-detach-login-helper.patch

BuildRequires:  cargo
BuildRequires:  rust
BuildRequires:  gcc

# Do not add Obsoletes for gnome-keyring-pam. The pinned factory pam_oo7 that
# this package replaces carries none on Hummingbird, and base.toml [excluded]
# already removes gnome-keyring and gnome-keyring-pam. Matching the factory here
# keeps the install transaction identical, apart from the module payload.
# The module talks to the factory daemon over the oo7 PAM socket protocol.
# Do not pin the version: only the module is rebuilt here.
Requires:       oo7-daemon

%global debug_package %{nil}

%description
pam_oo7 captures the login password in the auth stack and starts the oo7
login helper in the session stack, so oo7-daemon can unlock the login
keyring. This is a rebuild of the PAM module from the same upstream commit
as the pinned oo7 packages, with the upstream fix that detaches the helper
from the login terminal.

%prep
%autosetup -n oo7-%{commit} -p1

# The source archive has no vendor tree. Vendor the workspace lock so the
# build is offline after this step, as the greetd spec does.
mkdir -p .cargo
cargo vendor --locked vendor > .cargo/config.toml

%build
cargo build --release --locked --offline -p oo7-pam

%install
install -D -m755 target/release/libpam_oo7.so \
    %{buildroot}%{_libdir}/security/pam_oo7.so

%files
%license LICENSE
%{_libdir}/security/pam_oo7.so

%changelog
* Sun Dec 06 2026 Meja <meja@localhost> - 0.7.0~beta^1.e91b98a-100
- Rebuild the PAM module from the pinned oo7 commit with the upstream
  login-helper detach fix (e55a1b1).
