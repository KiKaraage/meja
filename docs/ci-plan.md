# GitHub Actions plan for Meja packages and image

Status: 2026-12-07. Plan only. No workflows, build-container Containerfile, or CI changes are committed yet. This is the handoff for the next session.

## Goals

- Build the Meja RPMs from source in a reproducible build container.
- Publish the Meja packages OCI separately to `ghcr.io/kikaraage/meja-pkg`.
- Build the published image by consuming that packages OCI by digest.
- Publish the image to `ghcr.io/kikaraage/meja`.
- Validate the package build, image build, contract, and headless suite on pull requests.
- Add signing and cosign later. This plan is unsigned.

The user's decisions:

- Registry names: `ghcr.io/kikaraage/meja-pkg` and `ghcr.io/kikaraage/meja`. GitHub lowercases image paths; the owner is KiKaraage.
- Publish the packages OCI separately. The image job consumes it by digest.
- Build-time consumption is enough. The runtime image does not need the packages OCI. It has the installed packages and the local repo files at `/etc/pki/meja/repo`, which are disabled after install. This matches Utah.
- Signing and cosign are later. The CI is unsigned.

## Current state

- The repo has no `.github` directory and no workflows.
- The repo has no build-container Containerfile. The build container `meja-build-net` is a local image with network and devel packages; the plain `meja-build` lacks them. The CI needs a reproducible build-container definition.
- The current build path is `packaging/build.sh` -> `repo/` -> `packaging/meja-packages.Containerfile` -> `meja-packages` OCI -> root `Containerfile` -> published image.
- The root `Containerfile` already consumes `MEJA_PACKAGES_IMAGE` and copies `/repository` to `/etc/pki/meja/repo`. It disables the build-time repos after install.
- Utah publishes a packages OCI (`ghcr.io/projectbluefin/utah-packages`) and a runtime image (`ghcr.io/projectbluefin/utah:testing@sha256:...`) that consumes it by digest. The root `Containerfile` pattern matches this with `PACKAGE_IMAGE`, `PACKAGE_IMAGE_SHA`, `FROM packages`, and `COPY --from=packages /repository /etc/utah-packages`.
- Current image: `21ade72b6093`. Contract: 250 packages, 0 unavailable. Headless: 93 checks (70 active, 22 optional), 15 stubs, one recorded skip `portal-screencast-interface` (GL/DRM host). Parity: 444 rows, 382 runtime, 141 gaps.

## Proposed workflows

### `ci.yml` (pull_request)

- Checkout.
- Set up Podman and Buildx.
- Build the build container from `packaging/meja-build.Containerfile`.
- Run `packaging/build.sh` inside the build container with the repo mounted at `/work/meja`.
- Build the Meja packages OCI with `packaging/meja-packages.Containerfile`.
- Run the contract checks: `verify-rpm-contract.py --check` and `install-packages.py --check`. Expect 250/0.
- Run a clean-install smoke test: install the Meja packages into a clean Hummingbird container with `--network=none` and the packages OCI or repo.
- Build the image with `--build-arg MEJA_PACKAGES_IMAGE=<packages OCI reference>`.
- Run the image verifier and the full headless suite. Expect the one recorded portal skip.
- No pushes. No RPMs or `repo/repodata` committed.

Decision needed: full PR build or manifest/headless only. Recommendation: full build with caching for the build container and package RPMs. If the PR time is too long, run the full build on main and the manifest/headless checks on PRs.

### `release.yml` (push to main or tags, plus `workflow_dispatch`)

Jobs:

1. `packages`
   - Build the build container.
   - Run `packaging/build.sh` and refresh `repo/`.
   - Build the packages OCI.
   - Run the contract checks and the clean-install smoke test.
   - Push `ghcr.io/kikaraage/meja-pkg:sha-<short>` and `:main`. Output the digest.
   - Do not commit RPMs or `repo/repodata`. The OCI is the artifact. Optionally upload `repo/` as a CI artifact for debugging.
2. `image` (needs `packages`)
   - Pull the packages OCI by digest.
   - Build the image with `--build-arg MEJA_PACKAGES_IMAGE=ghcr.io/kikaraage/meja-pkg@sha256:<digest>`.
   - Run the image verifier and the full headless suite.
   - Push `ghcr.io/kikaraage/meja:sha-<short>`, `:main`, and `:latest`.
   - The root `Containerfile` label `org.meja.meja-packages` records the packages OCI reference.
- Use `GITHUB_TOKEN`, `permissions: contents: read` and `packages: write`, pinned actions, and a release environment with required reviewers for the push jobs.
- Use Buildx cache for the image and the build container. Clean up disk before the image build if needed.
- The first run can be `workflow_dispatch` on main. Then enable PR workflows.

## Build container

- Add `packaging/meja-build.Containerfile` based on the pinned Hummingbird `os-minimal` image.
- Install the build-time devel packages and the tools the specs need: `rpmbuild`, `createrepo_c`, `curl`, `git`, and the devel packages from the specs and the buildlog. The `meja-build-net` image has network and devel packages; the plain `meja-build` does not. The CI needs the net variant.
- The workflow builds this image once and reuses it. The build script runs inside it with the repo at `/work/meja`.
- Do not commit RPMs or `repo/repodata`. The packages OCI and image are the artifacts.

## Tests and limits

- CI proves the package build, the packages OCI, the clean install, the image build, the contract, and the headless suite under pixman.
- CI does not prove a GL/DRM host, ScreenCast, a graphical login, a real seat, a spare-disk boot, or a bootc deployment. Those stay manual or hardware-gated.
- The headless suite has one recorded skip: `portal-screencast-interface` (GL/DRM host). The CI should treat that skip as expected and fail only on FAILs.
- Signing and cosign are later. The unsigned release is fine for now. A later release job can sign the RPMs and metadata per `docs/rpm-signing.md` and optionally cosign the OCI.

## First run

1. Add the build-container Containerfile and the two workflows.
2. Validate the YAML and the build commands locally.
3. Commit and push.
4. Enable Actions in the repository settings.
5. Run `release.yml` manually on main. The packages job publishes `meja-pkg`; the image job consumes the digest and publishes `meja`.
6. Verify the published packages OCI, the image, the labels, the contract, and the headless results. Confirm the image label records the packages OCI digest.
7. Enable PR workflows and run `ci.yml` on a small PR.

## Feasibility

- Another Linux x86_64 machine with Podman, about 40-60 GB free disk, network, and the repo: feasible. Build the build container from the new Containerfile. No GPU or display is needed for the package build, the image build, or the pixman headless suite. macOS and Windows need a Linux VM or Podman machine.
- GitHub Actions right away: not yet, because the repo has no workflows and no build-container Containerfile. After those are added and Actions is enabled, a GitHub-hosted Ubuntu runner can run the build. It has Podman and network. The main constraints are disk cleanup, build time, and the build-container definition. The first run can be manual. The CI cannot do the GL/DRM or spare-disk tests.
