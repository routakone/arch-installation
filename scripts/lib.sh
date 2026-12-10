#!/bin/sh
: "${BATCH:=0}"

ask_continue() {
  if [ "${BATCH:-}" != 1 ]; then
    printf '%s' "continue? [y/N] "
    read -r ans
    if [ "$ans" != y ]; then
      echo "backing off"
      exit 2
    fi
  fi
}

# The partition of $DISK with the number, by the name the kernel has for it.
# So the partitions are always those of the drive that was partitioned, and
# $DISK can be any name of the drive, like a link of /dev/disk/by-id.
disk_partition() {
  _part=$(lsblk -nrpo NAME,PARTN "$DISK" | awk -v n="$1" '$2 == n { print $1 }')
  if ! [ -b "$_part" ]; then
    echo "$DISK has no partition $1" >&2
    return 1
  fi
  echo "$_part"
}

# Exits unless the mapping $ROOTMAPPER is of the partition. One of that name
# that was open before could be of any drive, and is not for us to format.
check_rootmapper() {
  _backing=$(lsblk -nsro KNAME "$ROOTMAPPER" | sed -n 2p)
  if [ "$_backing" != "$(lsblk -ndo KNAME "$1")" ]; then
    echo "$ROOTMAPPER is open on /dev/$_backing and not on $1." >&2
    echo "Close it, or set another ROOTMAPPER in scripts/options." >&2
    exit 1
  fi
}

# Runs the mount command that follows the mount point, unless something is
# mounted there: then the script is being run again. Either way it has to be
# the source, as findmnt names it, that is there afterwards. The installation
# is not to go on into something else that was mounted there.
mount_once() {
  _source=$1
  _target=$2
  shift 2
  mountpoint -q "$_target" || "$@"
  if [ "$(findmnt -no SOURCE --mountpoint "$_target")" != "$_source" ]; then
    findmnt --mountpoint "$_target" >&2 || true
    echo "$_target is not a mount of $_source, not going on" >&2
    exit 1
  fi
}

# Unmounts and closes what the host scripts mount and open, as far as it is
# there. So it also clears the way after a run that failed.
close_installation() {
  if mountpoint -q "$ROOT"; then
    umount -vR "$ROOT"
  fi
  if mountpoint -q "$BTRFSROOT"; then
    umount -v "$BTRFSROOT"
  fi
  if [ -b "$ROOTMAPPER" ]; then
    cryptsetup close "$ROOTMAPPER"
  fi
}

# Appends the line to the file unless it is there, so that a script can be
# run again
add_line() {
  grep -qxF -- "$2" "$1" 2>/dev/null || printf '%s\n' "$2" >> "$1"
}

# The build account installs the packages it builds, which takes root. The
# rule lasts for the calling script only, so it is not left behind when that
# fails. To be called once and not in a subshell: it sets the EXIT trap.
allow_devops_sudo() {
  trap 'rm -f /etc/sudoers.d/devops' EXIT
  echo 'devops ALL=(root) NOPASSWD: ALL' > /etc/sudoers.d/devops
}
