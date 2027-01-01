#!/usr/bin/env bash
# Resolve the Common layer for a build. Prints the image ref to use on stdout
# (status goes to stderr). usage: resolve-common.sh
#
#   1. Read the pin from images/Containerfile: ARG COMMON_IMAGE (digest-pinned,
#      :testing) and the "# common-commit:" comment.
#   2. If the digest is pullable: cosign-verify it against the Common publish
#      workflow identity and require the signing commit to equal common-commit.
#      A failed verification is fatal. It never falls back.
#   3. If the digest is NOT pullable: build Common locally at common-commit,
#      with a loud warning. Never substitute another tag or channel.
#
# Env: ENGINE (podman, default; may be 'sudo podman' so the image lands in root storage), COMMON_REPO (default omasuites/Common),
#      FALLBACK_TAG (default localhost/common-fallback),
#      FORCE_FALLBACK=1 (test the fallback path).
set -euo pipefail
cd "$(dirname "$0")/.."

ENGINE=${ENGINE:-podman}
REPO=${COMMON_REPO:-omasuites/Common}
FALLBACK_TAG=${FALLBACK_TAG:-localhost/common-fallback}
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

if [[ ${FORCE_FALLBACK:-0} != 1 ]] && skopeo inspect --raw "docker://$plain" >/dev/null 2>&1; then
    echo "Common digest is pullable; verifying signature" >&2
    out=$(cosign verify "$plain" --certificate-oidc-issuer "$issuer" --certificate-identity "$identity") \
        || { echo "error: cosign verification of $ref failed; refusing to use it" >&2; exit 1; }
    signed=$(jq -r '.[0].optional.githubWorkflowSha // empty' <<<"$out")
    [[ $signed == "$commit" ]] \
        || { echo "error: $ref was signed at '$signed' but common-commit is '$commit'" >&2; exit 1; }
    echo "$plain"
    exit 0
fi

msg="Common digest $ref is not pullable. Building Common locally at pinned commit $commit. The layer is UNSIGNED and not the published digest."
echo "::warning title=Common fallback::$msg" >&2
echo "WARNING: $msg" >&2
[[ -n ${GITHUB_STEP_SUMMARY:-} ]] && echo "### :warning: Common built locally (fallback)"$'\n'"$msg" >>"$GITHUB_STEP_SUMMARY"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git init -q "$work/common"
git -C "$work/common" fetch -q --depth 1 "https://github.com/${REPO}.git" "$commit"
git -C "$work/common" checkout -q FETCH_HEAD
$ENGINE build -q -t "$FALLBACK_TAG" -f "$work/common/Containerfile" "$work/common" >&2
echo "$FALLBACK_TAG"
