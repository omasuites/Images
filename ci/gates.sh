#!/usr/bin/env bash
# Blocking repo gates. Any failure exits 1.
#   1. scripts have the exec bit in git (snapshot pushes strip 100755)
#   2. variants.json passes the matrix guards
#   3. JSON files parse
#   4. every recipe PKGBUILD has a license and credits its origin
#   5. no SKIP checksum except detached-signature sources
#   6. no continue-on-error in workflows (green must mean built)
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

fail=0
err() { echo "::error::$*"; fail=1; }

# 1. exec bits
while read -r mode _ _ path; do
    [[ $mode == 100755 ]] || err "$path is not executable in git (mode $mode)"
done < <(git ls-files -s -- 'ci/*.sh' 'builder/*.sh' 'build_files/scripts/*.sh' 'build_files/*.sh' 'images/*.sh')

# 2. matrix
images/matrix.sh --check || err "images/variants.json guard failed"

# 2b. Common consumption contract
ci/common-contract.sh || err "Common consumption contract failed"

# 3. JSON
while read -r f; do
    jq -e . "$f" >/dev/null || err "$f is not valid JSON"
done < <(git ls-files '*.json')

# 4. recipes
for pkgbuild in builder/recipes/*/PKGBUILD; do
    grep -q '^license=' "$pkgbuild" || err "$pkgbuild has no license="
    grep -qiE '^# (Maintainer|Recipe adopted|Adapted)' "$pkgbuild" || err "$pkgbuild has no origin/maintainer credit"
done

# 5. SKIP checksums (one-line and multi-line arrays), signature sources excepted
for pkgbuild in builder/recipes/*/PKGBUILD; do
    if awk '
        /(sha|b2|md5)[0-9]*sums[a-z0-9_]*=\(/ { inarr = 1 }
        inarr && /SKIP/ { print; bad = 1 }
        inarr && /\)/ { inarr = 0 }
        END { exit bad ? 0 : 1 }' "$pkgbuild" >/dev/null; then
        # SKIP present: only allowed if every source is a .asc/.sig alongside a real checksum
        if ! grep -qE '\.(asc|sig)(::|")' "$pkgbuild"; then
            err "$pkgbuild has SKIP checksums without a detached-signature source"
        fi
    fi
done

# 6. continue-on-error
if grep -rnE '^\s*continue-on-error:\s*true' .github/workflows 2>/dev/null; then
    err "continue-on-error: true found in workflows"
fi

exit "$fail"
