#!/usr/bin/env bash
# Enable [multilib] in pacman.conf. Needed in every image that installs lib32-*
# packages (lib32-vkbasalt, Steam). Idempotent; fails if the section is missing.
set -euo pipefail

conf=${1:-/etc/pacman.conf}

if grep -q '^\[multilib\]' "$conf"; then
    exit 0
fi
if ! grep -q '^#\[multilib\]' "$conf"; then
    printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' >>"$conf"
    exit 0
fi
sed -i '/^#\[multilib\]/,/^#Include/s/^#//' "$conf"
grep -q '^\[multilib\]' "$conf"
