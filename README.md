# Images
The Bootc image factory of Fristad

## Layout

- `builder/`: pinned Arch builder image (`Containerfile`), `build-packages.sh`, and package recipes in `builder/recipes/<name>/PKGBUILD`.
- `packages/Containerfile`: builds all recipes into a scratch image (layer 1: repo db + `manifest.json`, layer 2: package files).

Build locally:

```sh
podman build -t localhost/fristad-builder -f builder/Containerfile .
podman build -t localhost/fristad-packages -f packages/Containerfile .
```

Consume by bind mount, then drop the repo from `pacman.conf`:

```Dockerfile
RUN --mount=type=bind,from=packages,source=/repository,target=/var/cache/fristad-repo \
    printf '[fristad]\nSigLevel = Optional TrustAll\nServer = file:///var/cache/fristad-repo\n' >> /etc/pacman.conf \
    && pacman -Sy --noconfirm <pkgs> \
    && sed -i '/^\[fristad\]/,$d' /etc/pacman.conf
```

Recipes are adopted from [HuntedRaven7/Gems](https://github.com/HuntedRaven7/Gems) (Apache-2.0) where they exist there. Renovate (`renovate.json5`) bumps each `pkgver` line carrying a `# renovate:` annotation, and the weekly builder image digest. A bump PR needs the maintainer to update `sha256sums`.

Recipes fail the build on SKIP checksums (detached `.asc`/`.sig` sources excepted) and on any namcap message, unless listed in `builder/namcap-allowlist.txt`.

`builder/build-order.txt` lists recipes that others depend on. Each built package is added to a local `[fristad]` repo inside the builder so later recipes can resolve it. The builder has `[multilib]` enabled for `lib32-*` recipes, so image assembly must enable multilib too when installing them. `-debug` packages are not shipped.

## Images

`images/variants.json` is the matrix authority; `images/matrix.sh` emits the base and final jobs and enforces the base/variant pairing (gaming bases use the CachyOS kernel, everything else stock `linux`).

```sh
podman build -f images/Containerfile --target base --build-arg KERNEL=linux -t localhost/fristad-base .
podman build -f images/Containerfile --target base --build-arg KERNEL=linux-cachyos --build-arg GAMING=true -t localhost/fristad-base-gaming .
podman build -f images/Containerfile --target final --build-arg BASE_REF=localhost/fristad-base [--build-arg NVIDIA=true] -t localhost/fristad .
```

NVIDIA modules are prebuilt packages, not DKMS: `nvidia-open` (Arch) on stock `linux`, `linux-cachyos-nvidia-open` (CachyOS repo) on the gaming kernel. `[fristad]` and `[cachyos]` are removed from the shipped `pacman.conf`.

## Common layer

Config content comes from [omasuites/Common](https://github.com/omasuites/Common), a scratch layer consumed digest-pinned (`ARG COMMON_IMAGE` in `images/Containerfile`, plus a `# common-commit:` line). `shared/` then `fristad/` are copied after package install and before the bootc layout; local `system_files/` goes on top. `ci/resolve-common.sh` cosign-verifies the digest and requires the signing commit to match `common-commit`. If the digest is unpullable it builds Common at that commit with a loud warning and never substitutes another tag. `.github/workflows/common-bump.yml` moves digest and commit together. `ci/common-contract.sh` pins the consumption shape.
