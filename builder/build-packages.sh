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
            --skippgpcheck PKGDEST="$REPO"
    )
    echo "::endgroup::"
done

# namcap: lint PKGBUILDs and built packages; any message fails unless a
# line of the recipe's namcap-ignore (one regex per line, # comments) matches.
namcap_check() {
    local target=$1 ignore=$2 out
    out=$(namcap "$target" 2>&1 || true)
    if [[ -f $ignore ]]; then
        out=$(grep -Evf <(grep -Ev '^(#|$)' "$ignore") <<<"$out" || true)
    fi
    if [[ -n $out ]]; then
        echo "$out" >&2
        echo "error: namcap reported problems in $target" >&2
        exit 1
    fi
}

for pkgbuild in "${recipes[@]}"; do
    ignore=$(dirname "$pkgbuild")/namcap-ignore
    namcap_check "$pkgbuild" "$ignore"
    pkgname=$(basename "$(dirname "$pkgbuild")")
    for pkg in "$REPO/$pkgname"-[0-9]*.pkg.tar.zst; do
        namcap_check "$pkg" "$ignore"
    done
done

repo-add --new "$REPO/$REPO_NAME.db.tar.zst" "$REPO"/*.pkg.tar.zst

# manifest.json: what is in this layer, with hashes.
for pkg in "$REPO"/*.pkg.tar.zst; do
    jq -n --arg file "$(basename "$pkg")" \
          --arg sha256 "$(sha256sum "$pkg" | cut -d' ' -f1)" \
          --arg info "$(pacman -Qip "$pkg" | awk -F' *: ' '$1=="Name"{n=$2} $1=="Version"{v=$2} END{print n" "v}')" \
        '{file:$file, sha256:$sha256, name:($info|split(" ")[0]), version:($info|split(" ")[1])}'
done | jq -s --arg stamp "${FACTORY_STAMP:-unstamped}" \
    '{factory_stamp:$stamp, packages:.}' > "$REPO/manifest.json"
