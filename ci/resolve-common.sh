#!/usr/bin/env bash
# Resolve the Common layer for a build. Prints the image ref to use on stdout.
# usage: resolve-common.sh
#
# Common comes from the Common repo's own published, signed layer and nowhere
# else. This script never builds Common here and never substitutes another tag
# or channel:
#   1. Read the pin from images/Containerfile: ARG COMMON_IMAGE (digest-pinned,
#      :testing) and the "# common-commit:" comment.
#   2. The digest must be pullable, and cosign must verify it against the Common
#      publish workflow identity, and the signing commit must equal
#      common-commit. Any failure exits 1.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO=${COMMON_REPO:-omasuites/Common}
FILE=images/Containerfile

ref=$(sed -n 's/^ARG COMMON_IMAGE=//p' "$FILE")
commit=$(sed -n 's/^# common-commit: //p' "$FILE")

[[ $ref =~ ^ghcr\.io/omasuites/common:testing@sha256:[0-9a-f]{64}$ ]] \
    || { echo "error: COMMON_IMAGE must be ghcr.io/omasuites/common:testing@sha256:<digest>, got '$ref'" >&2; exit 1; }
[[ $commit =~ ^[0-9a-f]{40}$ ]] || { echo "error: '# common-commit:' must be a 40-char sha, got '$commit'" >&2; exit 1; }

# skopeo rejects tag@digest references; the digest alone identifies the layer.
plain=${ref/:testing@/@}

identity="https://github.com/${REPO}/.github/workflows/publish.yml@refs/heads/main"
issuer=https://token.actions.githubusercontent.com

if ! skopeo inspect --raw "docker://$plain" >/dev/null 2>&1; then
    echo "::error title=Common::$plain is not pullable. Common is only ever taken from its published layer (is the package public, and did Common publish this digest?)" >&2
    echo "error: $plain is not pullable" >&2
    exit 1
fi

echo "Verifying $plain" >&2
out=$(cosign verify "$plain" --certificate-oidc-issuer "$issuer" --certificate-identity "$identity") \
    || { echo "error: cosign verification of $plain failed" >&2; exit 1; }
signed=$(jq -r '.[0].optional.githubWorkflowSha // empty' <<<"$out")
[[ $signed == "$commit" ]] \
    || { echo "error: $plain was signed at '$signed' but common-commit is '$commit'" >&2; exit 1; }

echo "$plain"
