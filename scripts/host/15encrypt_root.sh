#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../lib.sh
partition=$(disk_partition 3)
# Batch mode needs the password in the child even when it is set in the options
[ -z "${CRYPT_PASSWORD+x}" ] || export CRYPT_PASSWORD

fdisk -l "$partition"
BATCH=${BATCH:-} SECTOR_SIZE=$SECTOR_SIZE sh "$curdir"/../tools/encrypt_new.sh "$partition"
cryptsetup luksDump "$partition"
lsblk -f "$partition"
blkid -o export "$partition" > "$curdir"/../current
