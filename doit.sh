#!/bin/sh
set -eux

# TODO configure basic iptables rules for the duration of the installation

. scripts/options
# Without xtrace: the password hashes are not for the log
set +x
: "${USER_ENCRYPTED_PASSWORD:?set it in scripts/options}"
: "${ROOT_ENCRYPTED_PASSWORD:?set it in scripts/options}"
set -x

for script in scripts/host/*; do
  "$script"
done

cp -r scripts "$ROOT"/root/installation
for script in "$ROOT"/root/installation/chroot/*; do
  arch-chroot "$ROOT" "${script#"$ROOT"}"
done
# The copy includes the options, which may hold the disk password
rm -r "$ROOT"/root/installation

umount -vR "$ROOT"
umount "$BTRFSROOT"
cryptsetup close "$ROOTMAPPER"
echo "Arch OS installation done"
