# RPM signing

This doc explains how to sign Meja RPMs and the Meja local repository. It is a release runbook. Development builds stay unsigned. Sign when the image is ready for daily driving. See `docs/decisions.md` D18.

## Scope

- Sign Meja-built RPMs. Vendor RPMs from Hummingbird and Utah are already signed by their suppliers.
- Sign the Meja repository metadata so the repo cannot be silently swapped.
- Do not sign vendor RPMs in the Meja repo. Re-signing vendor packages adds risk without adding trust.
- This doc does not sign OCI images. OCI image signing is a separate step, usually with cosign or sigstore.

## Key setup and custody

- Use a dedicated release key. Do not use a personal key.
- Keep the private key offline, in a hardware security module, or in a CI secret with release approval.
- Do not commit the private key. Do not copy it into the image.
- Record the key ID and fingerprint in the release notes.
- Set an expiration and a rotation plan.
- Keep a revocation certificate somewhere safe.
- If the key is compromised, revoke it, rebuild the affected artifacts, and re-publish the repo.

Create a test or release key with GnuPG:

```sh
gpg --quick-generate-key "Meja Release Signing <release@example.com>" rsa4096 sign 0
gpg --armor --export "Meja Release Signing" > meja-release.asc
```

`meja-release.asc` is the public key. The private key stays with the signer.

## Sign and publish order

1. Build the Meja RPMs with `packaging/build.sh`.
2. Install the `rpm-sign` package in the build container if it is not already present. It provides `rpmsign`.
3. Sign the Meja-built RPMs. If `repo/` contains only Meja-built RPMs, use this command:

```sh
rpmsign --define "_gpg_name 'Meja Release Signing'" --addsign repo/*.rpm
```

Use `--addsign`, not `--add-sign`. Do not sign vendor RPMs.

4. Import the public key and verify the Meja RPMs:

```sh
rpm --import meja-release.asc
rpm -K repo/*.rpm
```

A successful check prints `digests signatures OK` for each signed RPM. If the repo also contains vendor RPMs, check only the Meja-built files.

5. Regenerate the repository metadata after signing:

```sh
createrepo_c --checksum=sha256 repo
```

6. Sign the repository metadata:

```sh
gpg --batch --yes --armor --detach-sign repo/repodata/repomd.xml
```

This creates `repo/repodata/repomd.xml.asc`.

7. Build the Meja packages OCI from `repo/`. The signature files are included automatically because the current `meja-packages.Containerfile` copies `repo/`.
8. Build the runtime image from the signed Meja packages OCI.

Order matters. Sign the RPMs first, then regenerate metadata, then sign `repomd.xml`. If you change any RPM after signing, repeat steps 3 through 6.

## Repository and image configuration

Update `packages/meja.repo`:

```ini
[meja-local]
name=Meja local RPMs
baseurl=file:///etc/pki/meja/repo
enabled=1
priority=0
gpgcheck=1
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/MEJA-GPG-KEY
```

Remove the `gpgcheck=0` line and the comment that says the repo is unsigned. DNF uses `gpgkey` for both RPM and repository metadata checks. `repo_gpgkey` is not a valid DNF option.

In `Containerfile`, copy the public key and import it before the install transaction:

```dockerfile
COPY packages/MEJA-GPG-KEY.asc /etc/pki/rpm-gpg/MEJA-GPG-KEY
RUN rpm --import /etc/pki/rpm-gpg/MEJA-GPG-KEY
```

Keep the current behavior of disabling the Meja and Utah repos after the install transaction. The public key can stay in the image.

## Verification

After importing the public key:

```sh
rpm --import meja-release.asc
rpm -K repo/*.rpm
gpg --verify repo/repodata/repomd.xml.asc repo/repodata/repomd.xml
```

Then test in a clean container with a cleared DNF cache:

```sh
dnf --setopt=meja-local.gpgcheck=1 \
    --setopt=meja-local.repo_gpgcheck=1 \
    --setopt=meja-local.gpgkey=file:///etc/pki/rpm-gpg/MEJA-GPG-KEY \
    repolist
```

Also run a normal install or upgrade and confirm it uses the signed repo.

Test negative cases:

- A tampered RPM should be rejected.
- A missing `repomd.xml.asc` should be rejected on the real serving path.
- A bad `repomd.xml.asc` should be rejected.

One caveat: a local `file://` test did not fail when I removed `repomd.xml.asc` with this DNF5 setup. Do not assume the local repo path proves metadata verification. Test the same repo over the actual path used for daily drive, such as an HTTP or OCI-mounted path, before relying on it.

Test the full image build from a clean cache and the daily-drive image. Signing should not change package versions or file layout.

## CI and release integration

- Keep the normal build path unsigned.
- Add a separate release job or an optional `MEJA_SIGN=1` step.
- Pass the private key through a CI secret or HSM. Do not write it into the workspace or the image.
- Run the release step after the build and before the Meja packages OCI build.
- Record the signed NEVRAs, key ID, and fingerprint in the release notes.
- Rebuild the image from the signed OCI and verify the install.
- If you add a `packaging/sign-repo.sh` script, keep it optional by default so local iteration stays fast.

## Daily-drive checklist

- The release key is available and authorized.
- All Meja-built RPMs are signed. `rpm -K` passes.
- `repomd.xml` is signed. `gpg --verify` passes.
- `packages/meja.repo` uses `gpgcheck=1`, `repo_gpgcheck=1`, and the correct `gpgkey`.
- The public key is in the image and imported.
- A clean image build and a clean install test pass.
- Tamper tests reject a bad RPM and a bad metadata signature on the real serving path.
- Release notes record the key ID, fingerprint, and signed NEVRAs.
- The decision on OCI image signing is recorded separately.

## Relation to migration

Signing does not make a Utah-to-Meja migration seamless. Treat package compatibility, file ownership, service behavior, fonts, portal config, and migration steps as first-class quality gates during iteration. See `docs/decisions.md` D23. Keep iterating unsigned until the image is ready for daily driving.