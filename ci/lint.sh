#!/usr/bin/env bash
# Lint (non-blocking in CI): shellcheck, shfmt, workflow/config parse.
# Prints findings; exits 1 when there are any. The workflow turns that into a
# warning plus a deduplicated issue, never a red build.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1

rc=0
mapfile -t scripts < <(git ls-files '*.sh')
if command -v shellcheck >/dev/null; then
    shellcheck -S warning "${scripts[@]}" || rc=1
fi
if command -v shfmt >/dev/null; then
    shfmt -d -i 4 -ci "${scripts[@]}" || rc=1
fi
for f in $(git ls-files '*.json'); do jq -e . "$f" >/dev/null || { echo "invalid JSON: $f"; rc=1; }; done
exit "$rc"
