#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../lib.sh

echo "$HOSTNAME" > /etc/hostname

# A link to a zone that does not exist would leave the clock in UTC without
# a word
if ! [ -f /usr/share/zoneinfo/"$TIMEZONE" ]; then
  echo "TIMEZONE of scripts/options: no $TIMEZONE in /usr/share/zoneinfo" >&2
  exit 1
fi
ln -sf ../usr/share/zoneinfo/"$TIMEZONE" /etc/localtime

sed -ri 's/#.*(en_US.UTF-8 UTF-8)/\1/' /etc/locale.gen
locale-gen
echo LANG=en_US.UTF-8 > /etc/locale.conf
export LANG=en_US.UTF-8


# Generate /etc/adjtime
[ -n "${NO_SETUP_HARDWARE:-}" ] || hwclock --systohc

# See man 1 hostname for recommended approach for configuring domain name.
add_line /etc/hosts "127.0.1.1   $HOSTNAME.$DOMAIN   $HOSTNAME"

# Setup swap. It gets a new key at every boot, which formats the partition
# named here. Name it by its own identifier: the label Swap would match a
# partition of that name on any other disk too, and format that one.
if [ -z "${NO_SETUP_HARDWARE:-}" ]; then
  # The second partition, see 12partition.sh. partx reads the table from the
  # disk itself, so it works in the chroot, where lsblk does not.
  swap_partuuid=$(partx -g -o UUID --nr 2 "$DISK")
  [ -n "$swap_partuuid" ]
  [ "$(partx -g -o NAME --nr 2 "$DISK")" = Swap ]
  # size: of the two keys of XTS together, so AES-256 as the root has it
  add_line /etc/crypttab "swap	PARTUUID=$swap_partuuid	/dev/urandom	swap,cipher=aes-xts-plain64,size=512"
  add_line /etc/fstab "/dev/mapper/swap	swap	swap	defaults	0	0"
fi
