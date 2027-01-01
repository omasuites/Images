#!/usr/bin/env bash
# Install kernel + package lists. usage: 30-install-packages.sh <kernel> <list>...
# Lists are build_files/packages/*.packages names without the suffix.
# Kernel is installed in the same transaction so dracut is the initramfs
# provider (no mkinitcpio) and module builds target the right kernel.
set -euo pipefail

kernel=${1:?usage: 30-install-packages.sh <kernel> <list>...}
shift
dir=$(dirname "$0")/../packages

packages=("$kernel" "${kernel}-headers")
# The CachyOS headers need a newer pahole than Arch ships.
[[ $kernel == linux-cachyos ]] && packages=("cachyos/$kernel" "cachyos/${kernel}-headers" cachyos/pahole)
for list in "$@"; do
    while IFS= read -r pkg; do packages+=("$pkg"); done < <(grep -Ev '^\s*(#|$)' "$dir/$list.packages")
done

pacman -Syu --noconfirm --needed "${packages[@]}"
