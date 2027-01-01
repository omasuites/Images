#!/usr/bin/env bash
# Relocate pacman state from /var to /usr/lib/sysimage so it survives the
# readonly composefs sysroot and behaves the same under `bootc usroverlay`.
# Method from bootcrew/mono (Apache-2.0, tulilirockz).
set -euo pipefail

grep "= */var" /etc/pacman.conf | sed "/= *\/var/s/.*=// ; s/ //" \
    | xargs -n1 sh -c 'mkdir -p "/usr/lib/sysimage/$(dirname "$(echo "$1" | sed "s@/var/@@")")" && mv -v "$1" "/usr/lib/sysimage/$(echo "$1" | sed "s@/var/@@")"' ''
sed -i -e "/= *\/var/ s/^#//" -e "s@= */var@= /usr/lib/sysimage@g" -e "/DownloadUser/d" /etc/pacman.conf
