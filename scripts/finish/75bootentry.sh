#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options

[ -z "${NO_SETUP_HARDWARE:-}" ] || exit 0

# The boot loader into the boot list of the firmware, as the first of it.
# Without the entry the firmware finds the loader only as
# EFI/BOOT/BOOTX64.EFI, after whatever else is in its list.
#
# From the medium and not in 55bootloader.sh: arch-chroot gives the scripts a
# PID namespace of their own, which bootctl takes for a container. In one it
# leaves the EFI variables alone, and when told to write them all the same, it
# has not looked at the partition of the ESP and the entry is of no drive.
# The loader it copies is still that of the new root, the signed one.
bootctl --root="$ROOT" --variables=yes install
