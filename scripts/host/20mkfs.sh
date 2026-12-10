#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../lib.sh

efi_partition=$(disk_partition 1)

# TODO should use raid1 instead?
# -f: a run that failed later may have left a file system there
mkfs.btrfs -f -L root "$ROOTMAPPER"
mkfs.fat -F32 -n ESP "$efi_partition"
