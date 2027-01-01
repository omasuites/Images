#!/usr/bin/env bash
# Emit the build matrix derived from variants.json.
#   matrix.sh            {"base":[...], "final":[...]} as JSON
#   matrix.sh --check    validate only
# Guards: every variant names an existing base, the base/variant gaming flags
# agree, and gaming bases use the CachyOS kernel (stock linux elsewhere).
set -euo pipefail

file=$(dirname "$0")/variants.json

jq -e '
  . as $d
  | ([.bases[] | select(.gaming != (.kernel == "linux-cachyos"))] | length == 0)
  and ([.variants[] | . as $v
        | ($d.bases[] | select(.name == $v.base)) as $b
        | select($b.gaming != $v.gaming)] | length == 0)
  and ([.variants[] | select(.base as $n | $d.bases | map(.name) | index($n) | not)] | length == 0)
  and ([.bases[].name, .variants[].name] | (unique | length) == length)
' "$file" >/dev/null || { echo "error: variants.json violates the base/variant guards" >&2; exit 1; }

[[ ${1:-} == "--check" ]] && exit 0

jq -c --arg channels "$(jq -c .channels "$file")" '
  . as $d
  | {
      registry: .registry,
      channels: .channels,
      base: [.bases[] | {name, kernel, gaming, image: ($d.registry + "/" + .name)}],
      final: [.variants[] | . as $v
              | ($d.bases[] | select(.name == $v.base)) as $b
              | {name, base, nvidia, gaming, kernel: $b.kernel, image: ($d.registry + "/" + .name)}]
    }' "$file"
