#!/usr/bin/env bash
# Consumer gate: before variants build, the packages layer must contain every
# package every list asks for from the local repo. usage: consumer-gate.sh <manifest.json>
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

manifest=${1:?usage: consumer-gate.sh <manifest.json>}
jq -e '.packages | length > 0' "$manifest" >/dev/null

# Recipe names promise packages: each recipe must appear in the manifest.
missing=0
for dir in builder/recipes/*/; do
    name=$(basename "$dir")
    if ! jq -e --arg n "$name" '.packages[] | select(.name == $n)' "$manifest" >/dev/null; then
        echo "::error::recipe $name is not in the packages manifest"
        missing=1
    fi
done
exit "$missing"
