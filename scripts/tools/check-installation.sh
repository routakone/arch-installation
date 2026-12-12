#!/bin/sh
set -eu

# Tells whether the running system is what the installation is to leave. The
# scripts end when everything is installed, and whether the result boots and
# does what README.md says of it shows only in the booted system. Run this as
# root after the first boot, again after enrolling the Secure Boot keys, and
# after anything that builds the images again by hand.
#
# Each line is something that is to hold: ok when it does, FAIL when it does
# not, TODO when it is left for the user to do. Exits with 1 after a FAIL.

: "${FOLDER:=/boot}"

if [ "$(id -u)" != 0 ]; then
  echo "Run as root: the ESP and the keys are not for others to read" >&2
  exit 2
fi

# A shell in the network jail of network-hardening has a network of its own,
# with no firewall and nothing that listens. The checks are of the network of
# the machine.
if [ "$(readlink /proc/self/ns/net)" != "$(readlink /proc/1/ns/net)" ]; then
  exec nsenter --net=/proc/1/ns/net -- sh "$0" "$@"
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

failed=0
# The line, then the command that tells whether it holds. What the command
# has to say when it fails is shown: it may be the command that did not work.
check() {
  _line=$1
  shift
  if "$@" > "$tmp"/output 2>&1; then
    echo "ok    $_line"
  else
    echo "FAIL  $_line"
    head -n 5 "$tmp"/output | sed 's/^/        /'
    failed=1
  fi
}
# Whether the string matches the shell pattern
# shellcheck disable=SC2329
matches() {
  # shellcheck disable=SC2254
  case $1 in
    $2) return 0 ;;
  esac
  return 1
}

# The last byte of an EFI variable, after its four bytes of attributes
efi_flag() {
  tail -c 1 /sys/firmware/efi/efivars/"$1"-8be4df61-93ca-11d2-aa0d-00e098032b8c 2> /dev/null | od -An -tu1 | tr -d ' '
}
# sbctl verify succeeds for an unsigned file too, so go by what it prints
is_signed() {
  sbctl verify "$1" 2> /dev/null < /dev/null | grep -q 'is signed$'
}
# Prints the section of the unified kernel image
section() {
  objcopy -O binary --only-section="$1" "$2" "$tmp"/section
  tr -d '\0' < "$tmp"/section
}
# The words of a command line, however they are spaced
words() {
  tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//'
}

echo "Boot:"
# Set by the stub of the booted image: its path on the ESP, in UTF-16 after
# four bytes of attributes
booted=$(tail -c +5 /sys/firmware/efi/efivars/StubImageIdentifier-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f 2> /dev/null | tr -d '\0' | tr '\134' /)
check "booted from a unified kernel image of EFI/Linux: ${booted:-none}" \
  matches "$booted" '/EFI/Linux/arch-*.efi'

# The entry that bootctl install makes. Without it the firmware finds the boot
# loader only as EFI/BOOT/BOOTX64.EFI, after whatever else is in its list. An
# update of the firmware or its settings put back to the defaults can empty
# the list, and a drive moved to another machine is not in the list of that
# one.
esp=$(findmnt -no PARTUUID "$FOLDER" 2> /dev/null || true)
if [ -n "$esp" ] && efibootmgr 2> /dev/null | grep -i "$esp" | grep -qi 'systemd-bootx64\.efi'; then
  echo "ok    the firmware has the boot loader of the ESP in its list"
else
  echo "TODO  the firmware does not have the boot loader of the ESP in its list: bootctl install"
fi

if [ "$(efi_flag SecureBoot)" != 1 ] && [ "$(efi_flag SetupMode)" = 1 ]; then
  echo "TODO  Secure Boot has no keys yet: enroll them, see Post setup of README.md"
else
  # Off with the keys enrolled: someone turned it off in the firmware setup
  check "Secure Boot is on" [ "$(efi_flag SecureBoot)" = 1 ]
fi

# Signed is what the firmware is to start, and nothing else. A kernel that is
# signed by itself boots with any initramfs and command line. Next to the boot
# loader bootctl update keeps the one of before, as systemd-boot-fallbackx64.efi.
others=''
find "$FOLDER" -type f > "$tmp"/files
while read -r file; do
  case $file in
    "$FOLDER"/EFI/Linux/arch-*.efi | "$FOLDER"/EFI/systemd/systemd-boot*x64.efi | "$FOLDER"/EFI/BOOT/BOOTX64.EFI)
      check "$file is signed" is_signed "$file"
      ;;
    *)
      ! is_signed "$file" || others="$others $file"
      ;;
  esac
done < "$tmp"/files
check "nothing else on the ESP is signed${others:+:$others}" [ -z "$others" ]

# An image that could not be built, for one because the ESP was full, is left
# as it was. It then has the kernel of before an update, whose modules are
# gone, or the command line of before an edit.
for dir in /usr/lib/modules/*/; do
  [ -f "$dir"pkgbase ] || continue
  pkgbase=$(cat "$dir"pkgbase)
  version=$(basename "$dir")
  [ -f /etc/mkinitcpio.d/"$pkgbase".preset ] || continue
  check "$pkgbase has its image arch-$pkgbase.efi" [ -f "$FOLDER"/EFI/Linux/arch-"$pkgbase".efi ]
  for image in "$FOLDER"/EFI/Linux/arch-"$pkgbase".efi "$FOLDER"/EFI/Linux/arch-"$pkgbase"-fallback.efi; do
    [ -f "$image" ] || continue
    name=${image##*/}
    check "$name has the installed kernel, $version" [ "$(section .uname "$image")" = "$version" ]
    check "$name has the command line of /etc/kernel/cmdline-$pkgbase" \
      [ "$(section .cmdline "$image" | words)" = "$(grep '^[^#]' /etc/kernel/cmdline-"$pkgbase" | words)" ]
    # Without these a signed image gives a root shell to whoever is at the
    # keyboard, or starts the root file system of someone else
    lsinitcpio "$image" > "$tmp"/initramfs 2> /dev/null || true
    check "$name has the lockshell and rootidentity hooks" \
      [ "$(grep -cx -e hooks/lockshell -e hooks/rootidentity "$tmp"/initramfs)" = 2 ]
  done
done

default=$(sed -n 's/^default  *//p' "$FOLDER"/loader/loader.conf)
check "the default of the boot menu is there: $default" [ -f "$FOLDER"/EFI/Linux/"$default" ]
# Made by known-good-image.service at a boot from another image
check "the known good image is there" [ -f "$FOLDER"/EFI/Linux/arch-known-good.efi ]

echo "Disks:"
check "the root file system is on the LUKS2 volume /dev/mapper/root" \
  sh -c 'findmnt -no SOURCE / | grep -q "^/dev/mapper/root\[" && cryptsetup status root | grep -q "type: *LUKS2"'
swaps=$(swapon --noheadings --show=NAME)
check "swap is in use" [ -n "$swaps" ]
for swap in $swaps; do
  check "swap $swap is encrypted" [ "$(lsblk -ndo TYPE "$swap")" = crypt ]
  # The two keys of XTS together: AES-256, as the root has it
  check "swap $swap has a key of 512 bits" \
    sh -c 'cryptsetup status "$(lsblk -ndo NAME "$1")" | grep -q "keysize: *512 "' sh "$swap"
done
for dir in /home /var/log; do
  check "$dir is mounted nosuid and nodev" \
    sh -c 'findmnt -no OPTIONS "$1" | tr , "\n" | grep -cx -e nosuid -e nodev | grep -qx 2' sh "$dir"
done
check "$FOLDER is for root only" sh -c 'findmnt -no OPTIONS "$1" | grep -q "fmask=0077.*dmask=0077"' sh "$FOLDER"
# The first inode of a subvolume is 256
check "/var/cache/pacman/pkg is a subvolume, so not in the snapshots of root" \
  [ "$(stat -c %i /var/cache/pacman/pkg)" = 256 ]

echo "System:"
state=$(systemctl is-system-running --wait || true)
check "every unit that was started is running: the system is $state" [ "$state" = running ]
systemctl --failed --no-legend --plain | sed 's/^/        /'
check "the kernel is locked down" grep -q '\[integrity\]' /sys/kernel/security/lockdown
check "AppArmor is on" aa-enabled --quiet
check "the audit log is on" sh -c 'auditctl -s | grep -qx "enabled [12]"'
check "the firewall drops what comes in unasked" \
  sh -c 'nft list chain inet filter input | grep -q "policy drop"'
# Port 546: network-hardening lets the replies in, conntrack does not know them
check "the firewall lets in no port but that of the DHCPv6 replies" \
  sh -c 'rules=$(nft list chain inet filter input) && ! echo "$rules" | grep dport | grep -v "udp dport 546 "'
# The mail and the graphs of the sensors are for this machine alone
check "nothing listens to the network" \
  sh -c 'sockets=$(ss -Hltn) && ! echo "$sockets" | awk "\$4 !~ /^(127\\.|\\[::1\\]:)/" | grep .'

echo "Left by the installation:"
check "no copy of the scripts and their options in /root/installation" [ ! -e /root/installation ]
check "no build account devops" sh -c '! getent passwd devops'
for rule in devops nopasswduser; do
  check "no passwordless sudo in /etc/sudoers.d/$rule" [ ! -e /etc/sudoers.d/"$rule" ]
done

echo "Accounts:"
# With the file named visudo checks only what sudo does: the rules, and not
# that the files have the mode it would give them
check "the sudoers files are valid" visudo --check --file=/etc/sudoers
nopass=$(passwd --status --all | awk '$2 == "NP" { print $1 }' | xargs)
check "no account has an empty password${nopass:+: $nopass}" [ -z "$nopass" ]
roots=$(awk -F: '$3 == 0 && $1 != "root" { print $1 }' /etc/passwd | xargs)
check "no account but root has the user id 0${roots:+: $roots}" [ -z "$roots" ]
# HOME_MODE of /etc/login.defs: what one account keeps is not for the
# programs of another to read
open=$(awk -F: '$3 >= 1000 && $3 < 60000 { print $6 }' /etc/passwd |
  while read -r home; do
    if [ -d "$home" ]; then find "$home" -maxdepth 0 -perm /077; fi
  done | xargs)
check "the home of a user is closed to the others${open:+: $open}" [ -z "$open" ]
# proc-hidepid.service of arch-setup. The proc group sees them all.
check "an account sees only its own processes" \
  sh -c 'findmnt -no OPTIONS /proc | grep -q "hidepid=invisible"'
# smartd and the like write to root, and nobody reads the mailbox of root
mailto=$(postalias -q root /etc/postfix/aliases 2> /dev/null || true)
check "the mail to root goes to a user: ${mailto:-no alias}" \
  sh -c '[ -n "$1" ] && uid=$(id -u "$1") && [ "$uid" -ge 1000 ]' sh "$mailto"

# Nothing to check here: the signature of an old commit is as good as that of
# the last one, so it takes the one who made the commits to see that these
# were the last ones
if [ -r /opt/installation/sources ]; then
  echo "Built from these commits. See that each was the last one of its repository:"
  sed 's/^/      /' /opt/installation/sources
fi

exit "$failed"
