#!/usr/bin/env bash
# Remove build-time-only repos from the shipped pacman.conf ([fristad] is a
# bind-mounted local repo, [cachyos] only supplies the kernel) and drop their
# synced databases. Keeps [multilib].
set -euo pipefail

for repo in fristad cachyos; do
    awk -v r="[$repo]" '
        $0 == r { skip = 1; next }
        /^\[/ { skip = 0 }
        !skip { print }' /etc/pacman.conf >/etc/pacman.conf.new
    mv /etc/pacman.conf.new /etc/pacman.conf
    rm -f "/usr/lib/sysimage/sync/$repo.db"
done
! grep -Eq '^\[(fristad|cachyos)\]' /etc/pacman.conf
