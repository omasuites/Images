#!/usr/bin/env bash
# dracut initramfs with the bootc module, next to the kernel.
# Method from bootcrew/mono (Apache-2.0, tulilirockz).
set -euo pipefail

mkdir -p /var/tmp /usr/lib/dracut/dracut.conf.d
printf 'systemdsystemconfdir=/etc/systemd/system\nsystemdsystemunitdir=/usr/lib/systemd/system\n' \
    >/usr/lib/dracut/dracut.conf.d/30-bootcrew-fix-bootc-module.conf
printf 'reproducible=yes\nhostonly=no\ncompress=zstd\nadd_dracutmodules+=" bootc "\n' \
    >/usr/lib/dracut/dracut.conf.d/30-bootcrew-bootc-container-build.conf

kver=$(basename "$(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)")
dracut --force "/usr/lib/modules/$kver/initramfs.img" "$kver"
