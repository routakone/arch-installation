#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../lib.sh

#NOTE uuid not known if not yet partitioned
drive=$DISK

lsblk -o NAME,SIZE,MODEL,SERIAL,FSTYPE,LABEL,MOUNTPOINTS "$drive"
sgdisk -p "$drive"
echo "Everything on $drive will be erased"
ask_continue

# What an earlier run left mounted and open is in the way
close_installation
# Nothing else of the drive is to be in use either. sgdisk would wipe the
# partition table of a drive that is, before blkdiscard refuses it.
if lsblk -nro TYPE,MOUNTPOINTS "$drive" | awk '($1 != "disk" && $1 != "part") || NF > 1 { busy = 1 } END { exit !busy }'; then
  lsblk "$drive" >&2
  echo "$drive is in use, not touching it" >&2
  exit 1
fi

sgdisk --zap-all "$drive"

blkdiscard -v "$drive"

sgdisk -og "$drive"
sgdisk -n 1:0:+1G -c 0:"EFI System" -t 0:ef00 "$drive"
# don't use 8200 unless wanting to activate it without encryption
sgdisk -n 2:0:+"$SWAPSIZE" -c 0:"Swap" -t 0:8e00 "$drive"
# luks requires the size of the partition be a multiple of the used sector size (4k)
end_position=$(sgdisk -E "$drive")
sgdisk -n 3:0:"$(( end_position - (end_position + 1) % 2048))" -c 0:"Linux filesystem" -t 0:8300 "$drive"

# Wait for the partition device nodes
udevadm settle
for number in 1 2 3; do
  partition=$(disk_partition "$number")
  wipefs --all "$partition"
done

echo DONE:
sgdisk -p "$drive"

#TODO
# ensure alignment with blockdev --getalignoff
