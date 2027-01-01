#!/usr/bin/env bash
# Build every recipe in /recipes into the local repo at /repository.
# Blocking: any makepkg or namcap failure exits non-zero. No SKIP checksums
# (except detached signature sources: .asc/.sig).
set -euo pipefail

RECIPES=${RECIPES:-/recipes}
REPO=${REPO:-/repository}
REPO_NAME=${REPO_NAME:-fristad}
SHARE=${SHARE:-/usr/local/share/fristad}

shopt -s nullglob

# Build order: build-order.txt entries first, then the rest alphabetically.
names=()
declare -A seen=()
if [[ -f $SHARE/build-order.txt ]]; then
    while read -r n; do
        [[ -z $n || $n == "#"* ]] && continue
        [[ -f $RECIPES/$n/PKGBUILD ]] || { echo "error: build-order lists unknown recipe $n" >&2; exit 1; }
        names+=("$n"); seen[$n]=1
    done <"$SHARE/build-order.txt"
fi
for pkgbuild in "$RECIPES"/*/PKGBUILD; do
    n=$(basename "$(dirname "$pkgbuild")")
    [[ -n ${seen[$n]:-} ]] || names+=("$n")
done
if ((${#names[@]} == 0)); then
    echo "error: no recipes found in $RECIPES" >&2
    exit 1
fi

# Fail if any non-signature source has a SKIP checksum.
check_no_skip() {
    local dir=$1
    (cd "$dir" && makepkg --printsrcinfo) | awk '
        /^\t?source(_[a-z0-9_]+)? = /  { sub(/^[^=]*= /, ""); src[++ns] = $0 }
        /^\t?[a-z0-9]+sums(_[a-z0-9_]+)? = / {
            key = $1; if (first == "") first = key
            if (key != first) next
            sub(/^[^=]*= /, ""); sum[++nc] = $0
        }
        END {
            bad = 0
            for (i = 1; i <= nc; i++)
                if (sum[i] == "SKIP" && src[i] !~ /\.(asc|sig|sign)(::|$)/) {
                    print "SKIP checksum for source: " src[i] > "/dev/stderr"; bad = 1
                }
            exit bad
        }'
}

findings=$(mktemp)
for name in "${names[@]}"; do
    dir=$RECIPES/$name
    echo "::group::build $name"
    check_no_skip "$dir" || { echo "error: $name uses SKIP checksums" >&2; exit 1; }

    # Install already-built local deps first with --overwrite: e.g.
    # fristad-settings owns files (/etc/nsswitch.conf) that filesystem also
    # ships, which plain pacman -S would refuse.
    mapfile -t local_pkgs < <(pacman -Sl "$REPO_NAME" | awk '{print $2}')
    mapfile -t wanted < <(cd "$dir" && makepkg --printsrcinfo | awk -F' = ' '/^\t?(make)?depends = /{sub(/[<>=].*/, "", $2); print $2}')
    for dep in "${wanted[@]}"; do
        if printf '%s\n' "${local_pkgs[@]}" | grep -qx -- "$dep"; then
            sudo pacman -S --noconfirm --needed --overwrite '*' "$REPO_NAME/$dep"
        fi
    done

    (
        cd "$dir"
        makepkg --syncdeps --noconfirm --clean --cleanbuild --force \
            --skippgpcheck --nocheck PKGDEST="$REPO"
    )
    # -debug split packages are not shipped.
    rm -f "$REPO"/*-debug-*.pkg.tar.zst

    namcap -m "$dir/PKGBUILD" >>"$findings" 2>&1
    built=$(cd "$dir" && PKGDEST="$REPO" makepkg --packagelist | grep -v -- '-debug-' || true)
    for pkg in $built; do
        [[ -f $pkg ]] || { echo "error: expected package $pkg not built" >&2; exit 1; }
        namcap -m "$pkg" >>"$findings" 2>&1
    done

    # Make it visible to later recipes that depend on it.
    repo-add --new "$REPO/$REPO_NAME.db.tar.zst" $built
    sudo pacman -Sy --noconfirm
    echo "::endgroup::"
done

namcap-check "$findings" "${NAMCAP_ALLOWLIST:-$SHARE/namcap-allowlist.txt}"

# manifest.json: what is in this layer, with hashes.
for pkg in "$REPO"/*.pkg.tar.zst; do
    jq -n --arg file "$(basename "$pkg")" \
          --arg sha256 "$(sha256sum "$pkg" | cut -d' ' -f1)" \
          --arg info "$(pacman -Qip "$pkg" | awk -F' *: ' '$1=="Name"{n=$2} $1=="Version"{v=$2} END{print n" "v}')" \
        '{file:$file, sha256:$sha256, name:($info|split(" ")[0]), version:($info|split(" ")[1])}'
done | jq -s --arg stamp "${FACTORY_STAMP:-unstamped}" \
    '{factory_stamp:$stamp, packages:.}' > "$REPO/manifest.json"
