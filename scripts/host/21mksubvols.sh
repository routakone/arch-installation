#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../lib.sh

mkdir -vp "$BTRFSROOT"
# Whatever is there already stays, so that the script can be run again
mount_once "$ROOTMAPPER" "$BTRFSROOT" \
  mount -vo subvolid=0,"$MOUNTOPTS" "$ROOTMAPPER" "$BTRFSROOT"

# TODO broken (tested around 2019?), fills too early
#btrfs quota enable root
#btrfs qgroup create 1/100 "$BTRFSROOT"
#btrfs qgroup limit 90G 1/100 "$BTRFSROOT"

[ -d "$BTRFSROOT"/root ] || btrfs subvolume create "$BTRFSROOT"/root

# For more frequent snapshots
[ -d "$BTRFSROOT"/home ] || btrfs subvolume create "$BTRFSROOT"/home

[ -d "$BTRFSROOT"/var_log ] || btrfs subvolume create "$BTRFSROOT"/var_log
