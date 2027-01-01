#!/usr/bin/env bash
# Build every recipe in /recipes into the local repo at /repository.
# Blocking: any makepkg or namcap failure exits non-zero. No SKIP checksums.
set -euo pipefail

RECIPES=${RECIPES:-/recipes}
REPO=${REPO:-/repository}
REPO_NAME=${REPO_NAME:-fristad}

shopt -s nullglob
recipes=("$RECIPES"/*/PKGBUILD)
if ((${#recipes[@]} == 0)); then
    echo "error: no recipes found in $RECIPES" >&2
    exit 1
fi

for pkgbuild in "${recipes[@]}"; do
    dir=$(dirname "$pkgbuild")
    name=$(basename "$dir")
    echo "::group::build $name"

    if grep -Eq "(sha256|sha512|b2|md5|sha1)sums(_[a-z0-9_]+)?=.*SKIP" "$pkgbuild"; then
        echo "error: $name uses SKIP checksums" >&2
        exit 1
    fi

    (
        cd "$dir"
        makepkg --syncdeps --noconfirm --clean --cleanbuild --force \
            --skippgpcheck --nocheck PKGDEST="$REPO"
    )
    echo "::endgroup::"
done

# namcap -m on every PKGBUILD and built package; findings must be in
# namcap-allowlist.txt (see namcap-check.sh).
findings=$(mktemp)
for pkgbuild in "${recipes[@]}"; do
    namcap -m "$pkgbuild" >>"$findings" 2>&1
done
for pkg in "$REPO"/*.pkg.tar.zst; do
    namcap -m "$pkg" >>"$findings" 2>&1
done
namcap-check "$findings" "${NAMCAP_ALLOWLIST:-/usr/local/share/fristad/namcap-allowlist.txt}"

repo-add --new "$REPO/$REPO_NAME.db.tar.zst" "$REPO"/*.pkg.tar.zst

# manifest.json: what is in this layer, with hashes.
for pkg in "$REPO"/*.pkg.tar.zst; do
    jq -n --arg file "$(basename "$pkg")" \
          --arg sha256 "$(sha256sum "$pkg" | cut -d' ' -f1)" \
          --arg info "$(pacman -Qip "$pkg" | awk -F' *: ' '$1=="Name"{n=$2} $1=="Version"{v=$2} END{print n" "v}')" \
        '{file:$file, sha256:$sha256, name:($info|split(" ")[0]), version:($info|split(" ")[1])}'
done | jq -s --arg stamp "${FACTORY_STAMP:-unstamped}" \
    '{factory_stamp:$stamp, packages:.}' > "$REPO/manifest.json"
