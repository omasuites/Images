#!/usr/bin/env bash
# NVIDIA userspace + prebuilt open kernel modules that match the kernel:
#   linux         -> nvidia-open            (Arch)
#   linux-cachyos -> linux-cachyos-nvidia-open (CachyOS repo)
# No DKMS, no runtime module builds.
set -euo pipefail

kernel=${1:?usage: 35-install-nvidia.sh <kernel>}
dir=$(dirname "$0")/../packages

case $kernel in
    linux) module=nvidia-open ;;
    linux-cachyos) module=cachyos/linux-cachyos-nvidia-open ;;
    *) echo "error: no NVIDIA module package for kernel $kernel" >&2; exit 1 ;;
esac

mapfile -t userspace < <(grep -Ev '^\s*(#|$)' "$dir/nvidia.packages")
pacman -Syu --noconfirm --needed "$module" "${userspace[@]}"

# KMS for Wayland compositors.
install -Dm644 /dev/stdin /usr/lib/bootc/kargs.d/10-nvidia.toml <<'TOML'
kargs = ["nvidia-drm.modeset=1", "nvidia-drm.fbdev=1"]
TOML
