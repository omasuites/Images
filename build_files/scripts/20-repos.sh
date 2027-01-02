#!/usr/bin/env bash
# Configure pacman repos for the install step. usage: 20-repos.sh <kernel>
#   [multilib]  always
#   [fristad]   local file repo, bind-mounted at /var/cache/fristad-repo for the RUN
#               (skipped when SKIP_LOCAL_REPO=1)
#   [cachyos]   only when the kernel is linux-cachyos; placed last so Arch wins
# 99-finalize-repos.sh removes [fristad] and [cachyos] again.
set -euo pipefail

kernel=${1:?usage: 20-repos.sh <kernel>}
here=$(dirname "$0")

"$here/../enable-multilib.sh"

if [[ ${SKIP_LOCAL_REPO:-0} != 1 ]]; then
    printf '\n[fristad]\nSigLevel = Optional TrustAll\nServer = file:///var/cache/fristad-repo\n' >>/etc/pacman.conf
fi

if [[ $kernel == linux-cachyos ]]; then
    mirror=https://mirror.cachyos.org/repo/x86_64/cachyos
    fingerprint=882DCFE48E2051D48E2562ABF3B607488DB35A47
    declare -A sums=(
        [cachyos-keyring-20240331-1-any.pkg.tar.zst]=a0df7a06ddd0f315b46ca9353886f786922083d0a4a4502e440473005a20d6a4
        [cachyos-mirrorlist-27-1-any.pkg.tar.zst]=69c6a033d45ecc105f632dcdc41528d0a2c84c927df0e2728bee2a8bd22d2015
    )
    tmp=$(mktemp -d)
    for f in "${!sums[@]}"; do
        curl -fsSL --retry 3 -o "$tmp/$f" "$mirror/$f"
        echo "${sums[$f]}  $tmp/$f" | sha256sum -c -
    done
    pacman-key --init
    pacman-key --populate archlinux
    pacman-key --recv-keys "${fingerprint: -16}" --keyserver keyserver.ubuntu.com
    shown=$(pacman-key --finger "$fingerprint" | tr -d ' ')
    [[ $shown == *"$fingerprint"* ]] || { echo "error: CachyOS key fingerprint mismatch" >&2; exit 1; }
    pacman-key --lsign-key "$fingerprint"
    pacman -U --noconfirm "$tmp"/*.pkg.tar.zst
    rm -rf "$tmp"
    printf '\n[cachyos]\nInclude = /etc/pacman.d/cachyos-mirrorlist\n' >>/etc/pacman.conf
fi
