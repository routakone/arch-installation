#!/bin/sh
set -eu

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options

mkdir -vp "$ROOT"
mount -vo rbind "$BTRFSROOT"/root "$ROOT"

mkdir -vm 755 "$ROOT"/home "$ROOT"/var/ "$ROOT"/var/log "$ROOT"/var/cache "$ROOT"/var/cache/pacman
# Nothing here is to give privileges or be a device. genfstab carries the
# options over to the fstab.
mount -vo rbind,nosuid,nodev "$BTRFSROOT"/home "$ROOT"/home
mount -vo rbind,nosuid,nodev "$BTRFSROOT"/var_log "$ROOT"/var/log
# Nested, so that the snapshots of root leave the package cache out
btrfs subvolume create "$ROOT"/var/cache/pacman/pkg
#mount -vo subvol=$PACMANSUBVOL "$PACMANBTRFSDEV" "$ROOT"/var/cache/pacman

mkdir "$ROOT"/boot
# genfstab carries the umask over to the fstab
mount -o umask=0077 "$EFI_PARTITION" "$ROOT"/boot
