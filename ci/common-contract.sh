#!/usr/bin/env bash
# Contract test for Common consumption (#4). Blocking. Pins the shape:
#   - COMMON_IMAGE is digest-pinned, channel :testing, with a common-commit
#   - shared/ then fristad/ subtrees are copied from the common stage, after
#     package install and before the bootc layout scripts
#   - no other COPY/FROM pulls an external image without a digest
set -euo pipefail
cd "$(dirname "$0")/.."

f=images/Containerfile
fail=0
err() { echo "::error::$*"; fail=1; }

grep -qE '^ARG COMMON_IMAGE=ghcr\.io/omasuites/common:testing@sha256:[0-9a-f]{64}$' "$f" || err "COMMON_IMAGE is not a digest-pinned :testing ref"
grep -qE '^# common-commit: [0-9a-f]{40}$' "$f" || err "missing '# common-commit: <sha>'"
grep -q '^FROM ${COMMON_IMAGE} AS common$' "$f" || err "common stage must be FROM \${COMMON_IMAGE}"

shared=$(grep -n '^COPY --from=common /system_files/shared/ /$' "$f" | cut -d: -f1 || true)
desktop=$(grep -n '^COPY --from=common /system_files/fristad/ /$' "$f" | cut -d: -f1 || true)
install=$(grep -n 'scripts/30-install-packages.sh' "$f" | head -1 | cut -d: -f1 || true)
layout=$(grep -n 'scripts/99-bootc-layout.sh' "$f" | head -1 | cut -d: -f1 || true)
[[ -n $shared && -n $desktop ]] || err "missing Common COPY lines"
if [[ -n $shared && -n $desktop ]]; then
    ((shared < desktop)) || err "shared/ must be copied before fristad/"
    ((install < shared)) || err "Common must be copied after package install"
    ((desktop < layout)) || err "Common must be copied before the bootc layout"
fi

# Any other external image must carry a digest (common and packages come from ARGs).
while read -r line; do
    img=${line#* }
    [[ $img == '${'* || $img == scratch || $img == base* ]] && continue
    [[ $img == *@sha256:* ]] || err "external image without digest: $line"
done < <(grep -E '^(FROM|COPY --from=[a-z0-9.:/@-]+\.[a-z]+)' "$f" | sed -E 's/^FROM ([^ ]+).*/FROM \1/' | grep '^FROM ')

exit "$fail"
