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
