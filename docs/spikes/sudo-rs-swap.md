# sudo-rs swap: design spike

Status: spike, closed as a coexistence decision on 2026-12-07. The swap is not pursued. Meja follows Utah and ships GNU `sudo` plus the utah-packages `sudo-rs` coexistence package. The tests and the decision are in `docs/buildlog.md` section 36. This note changes no package and no image. It does not modify packages/meja.toml, does not change the meja:test image, and does not install anything into the main image. The raw evidence is in build/logs/image-build-sudors.log, build/logs/u6-swap-only-resolve.log, build/logs/u6-sudors-package-facts.log, build/logs/u6-sudors-functional.log, build/logs/u6-sudors-pam-services.log, build/logs/u6-sudors-broken-sudoers.log, build/logs/u6-sudors-failclosed3.log, and the matching GNU sudo logs. The buildlog entry with the exact commands and results is section 23 of docs/buildlog.md.

## Bottom line

Do not swap into the main manifest now. Stay on GNU sudo. The utah-packages sudo-rs 0.2.15-1.hum1.bfin RPM is a coexistence package, not a drop-in replacement. It requires the GNU sudo package, does not ship /usr/bin/sudo, and cannot be installed in the same transaction that removes sudo. The stock [swap] logic also only removes the old package and never installs the replacement. A manifest-only entry would leave the image with no sudo command or with an unresolvable transaction. The correct path is a replacement package plus a script fix, then a test after U8 sets the login stack.

The risk I would accept for the main image is none. The risk of swapping with the stock package is a missing sudo command, a transaction that cannot resolve, and a potential lockout. The risk of staying on GNU sudo is that the sudo-rs parity row stays open and the image keeps a larger, more featureful sudo. That is acceptable for this spike and for the current image.

## What the packages actually are

### utah-packages sudo-rs 0.2.15-1.hum1.bfin

The RPM is 689542 bytes, built 2026-11-30, license Apache-2.0 OR MIT. Its file list is:

/usr/bin/su-rs
/usr/bin/sudo-rs
/usr/bin/visudo-rs
/usr/share/doc/sudo-rs/CHANGELOG.md
/usr/share/doc/sudo-rs/CODE_OF_CONDUCT.md
/usr/share/doc/sudo-rs/CONTRIBUTING.md
/usr/share/doc/sudo-rs/README.md
/usr/share/doc/sudo-rs/SECURITY.md
/usr/share/licenses/sudo-rs/COPYRIGHT
/usr/share/licenses/sudo-rs/LICENSE-APACHE
/usr/share/licenses/sudo-rs/LICENSE-MIT
/usr/share/licenses/sudo-rs/LICENSE.dependencies

It does not ship /usr/bin/sudo, /usr/bin/sudoedit, /usr/bin/visudo, any /etc/pam.d file, or /etc/sudoers.d. Its only provides are sudo-rs and sudo-rs(x86-64). Its requires include libc, libgcc_s, libpam, and the package name sudo. The sudo requirement is the blocker: a transaction that removes sudo cannot satisfy it. The full package facts are in build/logs/u6-sudors-package-facts.log.

### Base image GNU sudo

The image has sudo-1.9.17-16.p2.3.hum1.x86_64. It ships /usr/bin/sudo (setuid), /usr/bin/sudoedit (symlink to sudo), /usr/bin/visudo, the sudoers plugin and helpers under /usr/libexec/sudo, and the PAM configs /etc/pam.d/sudo and /etc/pam.d/sudo-i. The base image marks sudo as a DNF5 protected package:

/usr/share/dnf5/libdnf.conf.d/protect-sudo.conf:
[main]
protected_packages = sudo

/etc/dnf/protected.d/sudo.conf:
sudo

DNF5 refuses a transaction that removes sudo. The build must remove or override these files, or pass a supported override, or the swap cannot be installed even if the package dependency were fixed.

### The stock [swap] logic

The install script's contract() and the verifier's contract() remove the old key from the package list but never add the new value. A manifest with only [swap] sudo = "sudo-rs" produces a resolve that shows:

Removing:
 sudo ...
Transaction Summary:
 Removing: 1 package
install 0 B

It does not install sudo-rs. The swap build added sudo-rs to the package list to get past this, and the build still failed on the RPM's Requires: sudo. The spike recommends fixing the swap helper to add the replacement, or documenting that the replacement must be an explicit package entry.

## The build attempt

### Swap build with the stock package

The test build context was /tmp/sudors. The copy of meja.toml had the [swap] entry sudo = "sudo-rs" and a test-only sudo-rs entry in the package list, because the stock [swap] logic does not add the replacement. The test Containerfile removed the two protect-sudo configs before the install. Those changes were test-only and were not made in the repo. The build failed at the install step with:

Problem: package sudo-rs-0.2.15-1.hum1.bfin.x86_64 from utah-packages requires sudo, but none of the providers can be installed
  - conflicting requests

The transaction was installing the full package set plus sudo-rs and removing sudo. The dnf5 resolver rejected the combination because sudo-rs requires sudo. No tagged image was produced by this attempt. The exact log is in build/logs/image-build-sudors.log.

### Coexistence image for binary-level tests

Because the stock package cannot be swapped, the second build used a temp context /tmp/sudors-coexist with the original Containerfile and a copy of meja.toml that added sudo-rs to the [desk] list but did not use the swap entry. That image installed sudo-rs beside GNU sudo and verified 223 contract packages. It is tagged localhost/meja:sudo-rs-test with ID 5f8958fab9d1a9ec9ed481982d3290aa918c96bebff4c0e76379107dd610679b. It is not a swap image. It is a test image that lets the sudo-rs binary run beside GNU sudo.

For the functional tests, the test script moved /usr/bin/sudo to /usr/bin/sudo.gnu and created a test-only symlink /usr/bin/sudo -> sudo-rs. The symlink exists only inside the throwaway container. The image itself still has GNU sudo at /usr/bin/sudo and does not ship a sudo-rs-provided /usr/bin/sudo. The tests therefore measure the sudo-rs 0.2.15 binary, its PAM service selection, and its sudoers parsing, not the package transaction.

## Feature comparison

| Area | GNU sudo 1.9.17p2 | sudo-rs 0.2.15 | Image impact |
| --- | --- | --- | --- |
| /usr/bin/sudo | Ships setuid GNU sudo | Does not ship; only /usr/bin/sudo-rs | A swap leaves no sudo command unless a wrapper or replacement package is added |
| /usr/bin/sudoedit | Ships symlink to sudo | Does not ship; the binary supports -e and an argv0 starting with sudoedit, but no command | Any sudoedit invocation breaks; the image has no explicit use, but desktop tooling may |
| /usr/bin/visudo | Ships GNU visudo | Ships /usr/bin/visudo-rs only | The visudo command is missing; use visudo-rs or a wrapper |
| su | util-linux su is not part of the sudo RPM | Ships /usr/bin/su-rs only; does not replace /usr/bin/su | Not a swap issue; su-rs is optional |
| Includes | #include, #includedir, @include, @includedir, remote @socket with a build feature | #include, #includedir, @include, @includedir; remote @socket only with unstable-remote-sudoers | The image uses the active #includedir /etc/sudoers.d; supported |
| sudoers.d | Included through #includedir | Supported; #includedir and @includedir | The image's /etc/sudoers has the active #includedir; the drop-in test passed |
| Command tags | NOPASSWD, PASSWD, NOEXEC, EXEC, SETENV, NOSETENV, LOG_INPUT, LOG_OUTPUT, NOLOG_INPUT, NOLOG_OUTPUT, MAIL, NOMAIL, INTERCEPT, CWD, RUNAS, and more | NOPASSWD, PASSWD, NOEXEC, EXEC, SETENV, NOSETENV, CWD, APPARMOR_PROFILE, NOFOLLOW, NOINTERCEPT; LOG_INPUT, NOLOG_INPUT, LOG_OUTPUT, NOLOG_OUTPUT, MAIL, NOMAIL, and FOLLOW are parsed but ignored; INTERCEPT, CHROOT, TIMEOUT, NOTBEFORE, NOTAFTER, ROLE, and TYPE are parse errors | The image uses none of the unsupported tags; the supported tags cover the common cases |
| Runas defaults | runas_default, runas_groups, targetpw, rootpw, and related defaults | targetpw and rootpw are supported; runas_default and runas_groups are not in the source defaults list | The image's sudoers does not use runas_default or runas_groups; latent gap if they are added later |
| env_keep and env_reset | env_reset, env_keep, env_check, and env_delete | env_reset is always enabled; env_keep and env_check are supported; env_delete is not wired into the policy in the source | The image sets env_reset and a long env_keep list; sudo-rs matches the effective behavior. env_delete is unused |
| secure_path | Supported | Supported | The image sets the standard secure_path; sudo-rs honors it |
| lecture | Supported | Parsed but ignored in 0.2.15; the 0.2.13 changelog says the lecture setting is correctly ignored | The image does not set lecture; no impact |
| Timestamping | timestamp_timeout, timestamp_type with more modes, tty_tickets, and related defaults | timestamp_timeout is supported; timestamp_type is limited to tty and ppid; ppid was added in 0.2.15 | The image does not set these; the defaults are close |
| I/O logging | log_input, log_output, sudoreplay, iolog_dir, iolog_file, and related options | Not supported; LOG_INPUT and LOG_OUTPUT are parsed but ignored | The image has no I/O logging configured; latent gap |
| sudo -E | Supported | Not supported; explicitly out of scope | The image has no sudo -E uses; scripts should not rely on it |
| LDAP and SSSD sudoers | sudoers.ldap, SSSD, and related plugins | Not supported | The image does not use LDAP or SSSD sudoers; a future org policy would block sudo-rs |
| cvtsudoers | Supported | Not supported | Admin tool only; not a runtime dependency |
| PAM | PAM service sudo and sudo-i; many PAM-related sudoers options | Always PAM; service sudo by default and sudo-i with the pam-login build feature; no PAM-related sudoers options | The image's /etc/pam.d/sudo and /etc/pam.d/sudo-i are reusable; the Hummingbird package enables pam-login, so the mapping matches GNU sudo |
| Package command | Provides /usr/bin/sudo and /usr/bin/sudoedit | Provides /usr/bin/sudo-rs, /usr/bin/visudo-rs, and /usr/bin/su-rs only | The swap needs a wrapper or replacement package for the command names |
| DNF removal | Normal package | Protected by the base image and requires sudo | The swap needs a build-time override and a package fix |

The image's /etc/sudoers uses these relevant lines:

Defaults   !visiblepw
Defaults    always_set_home
Defaults    match_group_by_gid
Defaults    always_query_group_plugin
Defaults    env_reset
Defaults    env_keep = ...
Defaults    secure_path = ...
root        ALL=(ALL)  ALL
%wheel      ALL=(ALL)  ALL
#includedir /etc/sudoers.d

Sudo-rs accepts all of these. The ignored defaults (always_set_home, match_group_by_gid, always_query_group_plugin, env_reset) do not change the image's effective policy. The image does not use I/O logging, LDAP, sudo -E, sudoedit, visudo, or runas defaults. The repo has no sudo invocations. The image has no boot unit or firstboot script that invokes sudo. The gaps are latent, not currently exercised.

## PAM

Both implementations use PAM. Sudo-rs ships no PAM configuration. It uses the sudo service by default and the sudo-i service when built with the pam-login feature. The Hummingbird package enables pam-login, so sudo -i uses /etc/pam.d/sudo-i and sudo -v and sudo -u use /etc/pam.d/sudo. The pam_exec marker test confirmed this:

- sudo -v: LOG_sudo=yes, LOG_sudo_i=no
- sudo -i id: LOG_sudo=no, LOG_sudo_i=yes
- sudo -u nobody id: LOG_sudo=yes, LOG_sudo_i=no

That is the same mapping GNU sudo uses in this image. The image's /etc/pam.d/sudo includes system-auth for auth, account, and password, and pam_keyinit, pam_limits, and system-auth for session. /etc/pam.d/sudo-i includes /etc/pam.d/sudo for all four management groups. Sudo-rs always uses PAM, so a broken or missing PAM stack is a hard failure; it has no non-PAM fallback. The image's stacks are the normal ones and the functional tests passed with a right password and a clean wrong-password error. The wrong-password text was:

sudo: Authentication failed, try again.
sudo: Authentication required but not attempted

Sudo-rs summarizes the PAM result and does not print the underlying PAM module message. That is a minor usability difference. The image has no LDAP, SSSD, or PAM-based sudoers configuration, so the PAM gap is limited to the service mapping and the always-PAM requirement.

## Boot and first-user

A search of /usr/lib/systemd, /etc/systemd, /usr/libexec, /usr/local, and /etc found no boot unit or firstboot script that invokes sudo. The only matches were comments in systemd's 10-timeout-abort.conf and the sudo and PAM files. A repo-wide search for sudo invocations found only the base manifest's sudo package entry and documentation; no Meja package, script, or config invokes sudo. The image's systemd-firstboot.service is masked. The systemd-homed-firstboot.service is for homed and does not use sudo. The image has no regular users; the wheel group is empty; root is locked (root:!unprovisioned, passwd -S root returns L).

Therefore a sudo-rs failure would not block boot or user creation in the current image. The login stack is the risk surface, not boot. GDM is the current login manager; U8 will replace it with greetd. The swap is login-manager agnostic at the PAM level, but the real first-user setup, login, and seat tests must wait for U8. A future firstboot or onboarding script that calls sudo would need its own test. The container can test useradd, wheel membership, and sudo as a non-root user, but not a real firstboot or a real seat.

## Test results

The swap build failed with the exact RPM dependency conflict. The stock [swap] resolve removed sudo and installed nothing. The coexistence image built successfully and was used for the binary-level tests. The exact commands and outputs are in build/logs/u6-sudors-functional.log, build/logs/u6-sudors-pam-services.log, build/logs/u6-sudors-broken-sudoers.log, build/logs/u6-sudors-failclosed3.log, and the GNU sudo counterparts.

Key results:

- The stock image has GNU sudo at /usr/bin/sudo and sudo-rs at /usr/bin/sudo-rs. The stock sudo-rs RPM does not provide /usr/bin/sudo. The test symlink /usr/bin/sudo -> sudo-rs was test-only.
- sudo --version with the test symlink prints sudo-rs 0.2.15. The original GNU binary at /usr/bin/sudo.gnu still prints Sudo version 1.9.17p2.
- A new testuser was not in wheel. sudo -u nobody id printed "sudo: I'm sorry testuser. I'm afraid I can't do that" and exited 1. After usermod -aG wheel testuser, sudo -u nobody id printed uid=65534(nobody) and exited 0. sudo -i id printed uid=0(root) and exited 0.
- sudo -l listed the expected rule: "User testuser may run the following commands on <host>:" followed by "(ALL) ALL". It did not list the Defaults lines.
- sudo -k then sudo -v with a wrong password printed two password prompts, then "sudo: Authentication failed, try again." and "sudo: Authentication required but not attempted", and exited 1. With the right password it exited 0 with no output.
- The /etc/sudoers.d test added /etc/sudoers.d/90-u6-test with "dropinuser ALL=(root) NOPASSWD: /usr/bin/echo U6_SUDOERS_D_OK". The command printed U6_SUDOERS_D_OK and exited 0. After removing the file, the same command printed "sudo: I'm sorry dropinuser. I'm afraid I can't do that" and exited 1.
- The deliberately broken /etc/sudoers test appended or prepended "this is not valid sudoers syntax !!!". Both GNU sudo and sudo-rs printed the parse error and still ran the wheel user's command with rc=0. visudo -c reported rc=1. The corrupt wheel rule variant denied the command. A separate drop-in control that commented out the includedir denied the command, confirming the include path was the difference. This is a significant finding for both implementations, not only sudo-rs.
- The PAM wrong-password test with sudo -u printed the same two lines and exited 1. The right password ran the command and exited 0.
- The pam_exec marker test showed sudo -i uses /etc/pam.d/sudo-i, while sudo -v and sudo -u use /etc/pam.d/sudo. This matches GNU sudo and confirms the Hummingbird sudo-rs package enables pam-login.

The exact outputs are in the logs. The container can prove the binary behavior, the sudoers parsing, the include behavior, the wheel policy, the PAM service mapping, the wrong-password handling, and the broken-file behavior. It cannot prove boot with the swap, a real login through GDM or greetd, first-user setup, a real seat, console root recovery, or the package transaction and rollback.

## Rollback

The swap removes GNU sudo and installs sudo-rs. The old package is not kept. To return to GNU sudo:

1. If sudo still works, run dnf reinstall sudo, then optionally dnf remove sudo-rs. Verify /usr/bin/sudo is GNU sudo with sudo --version.
2. If sudo is missing or broken, use a root console or a rescue shell. Restore /etc/sudoers from a backup or run dnf reinstall sudo to restore the package default. Then remove or keep sudo-rs as desired. Do not use sudo to recover from a sudo failure.
3. If /etc/sudoers is rejected, fix the file or restore the package default. The image's root account is locked, so a real console root login is not available by default. Use the rescue ISO, the boot loader's emergency or debug shell with a root password, or the previous image. The container can restore the file because it runs as root, but that does not prove console authentication.
4. Keep a known-good image tag or deployment and the previous package transaction. The known-good image for this spike is localhost/meja:test with ID 9bb79e15355c. The swap image was a test tag and is removed after the spike.

## Recommendation and follow-up

Do not add sudo = "sudo-rs" to packages/meja.toml now. The stock package is not a drop-in. The swap should wait for U8 and for a replacement package that:

- removes the Requires: sudo dependency so it can be installed in a transaction that removes GNU sudo;
- provides /usr/bin/sudo, and decide whether it also provides /usr/bin/sudoedit and /usr/bin/visudo or clear wrappers for them;
- is built or obtained with the pam-login feature enabled, or documents the default service mapping;
- is tested with the real login stack after U8, including first-user setup, GDM or greetd, a real seat, and a rollback.

The build and manifest side also need fixes:

- The [swap] helper must add the replacement to the contract. The current contract() removes the old key and leaves the new key out.
- The build must handle the DNF5 protected sudo package. The base image marks sudo protected, so the swap needs a build-time override or a package-manager change.
- The spike should add a visudo -c check to the image build or firstboot if sudo is kept or replaced. Both sudo binaries printed a syntax error and still ran a valid command in this test. visudo -c was the only check that reported the broken file.

The risk I would accept after those fixes and a real login-stack test is a behavioral regression in sudoers features the image does not use, plus a PAM or session edge case. The risk I would not accept is shipping the stock coexistence package or a manifest-only swap. The latter can leave the image without sudo or with an unresolvable transaction.