#!/usr/bin/env bash
# Enable the services a booted desktop needs. Common (#4) layers its own
# presets on top; these make the base image boot to greetd on its own.
set -euo pipefail

systemctl enable NetworkManager.service greetd.service bluetooth.service \
    systemd-timesyncd.service systemd-resolved.service sshd.service cups.service
systemctl set-default graphical.target
systemctl mask systemd-firstboot.service

echo "uninitialized" >/etc/machine-id
ln -sf /usr/share/zoneinfo/UTC /etc/localtime
sed -i 's|^HOME=.*|HOME=/var/home|' /etc/default/useradd
