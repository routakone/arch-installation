#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../current

pacman -S --noconfirm gnome
systemctl enable gdm.service
systemctl enable bluetooth.service
# For sleep
#systemctl enable systemd-homed
