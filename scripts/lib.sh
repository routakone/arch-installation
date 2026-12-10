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
