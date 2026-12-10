#!/bin/sh
set -eu

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../lib.sh

efi_partition=$(disk_partition 1)

# Whatever is there already stays, so that the script can be run again
mkdir -vp "$ROOT"
mount_once "${ROOTMAPPER}[/root]" "$ROOT" \
  mount -vo rbind "$BTRFSROOT"/root "$ROOT"

mkdir -vpm 755 "$ROOT"/home "$ROOT"/var/ "$ROOT"/var/log "$ROOT"/var/cache "$ROOT"/var/cache/pacman
# Nothing here is to give privileges or be a device. genfstab carries the
# options over to the fstab.
mount_once "${ROOTMAPPER}[/home]" "$ROOT"/home \
  mount -vo rbind,nosuid,nodev "$BTRFSROOT"/home "$ROOT"/home
mount_once "${ROOTMAPPER}[/var_log]" "$ROOT"/var/log \
  mount -vo rbind,nosuid,nodev "$BTRFSROOT"/var_log "$ROOT"/var/log
# Nested, so that the snapshots of root leave the package cache out. A root
# made from such a snapshot has a directory in its place that cannot be
# written to. rmdir takes that away, as it does an empty subvolume.
pkg_cache="$ROOT"/var/cache/pacman/pkg
[ ! -d "$pkg_cache" ] || rmdir "$pkg_cache" 2> /dev/null || true
[ -d "$pkg_cache" ] || btrfs subvolume create "$pkg_cache"
#mount -vo subvol=$PACMANSUBVOL "$PACMANBTRFSDEV" "$ROOT"/var/cache/pacman

mkdir -p "$ROOT"/boot
# genfstab carries the umask over to the fstab
mount_once "$efi_partition" "$ROOT"/boot \
  mount -o umask=0077 "$efi_partition" "$ROOT"/boot
