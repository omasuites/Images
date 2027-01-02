#!/usr/bin/env bash
# Turn the installed rootfs into a bootc/composefs rootfs.
# Method from bootcrew/mono (Apache-2.0, tulilirockz).
set -euo pipefail

# Deliberate: this runs inside the image build, never on a host.
# shellcheck disable=SC2114
rm -rf /boot /home /root /usr/local /srv /opt /mnt /var /usr/lib/sysimage/log /usr/lib/sysimage/cache/pacman/pkg

mkdir -p /sysroot /boot /usr/lib/ostree /var
ln -sfT sysroot/ostree /ostree
ln -sfT var/roothome /root
ln -sfT var/srv /srv
ln -sfT var/opt /opt
ln -sfT var/mnt /mnt
ln -sfT var/home /home
ln -sfT ../var/usrlocal /usr/local

{
    for dir in opt home srv mnt usrlocal; do echo "d /var/$dir 0755 root root -"; done
    echo "d /var/roothome 0700 root root -"
    echo "d /run/media 0755 root root -"
} >/usr/lib/tmpfiles.d/bootc-base-dirs.conf

printf '[composefs]\nenabled = yes\n[sysroot]\nreadonly = true\n' >/usr/lib/ostree/prepare-root.conf
