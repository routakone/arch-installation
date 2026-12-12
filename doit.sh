#!/bin/sh
set -eux

# TODO configure basic iptables rules for the duration of the installation

. scripts/options
. scripts/lib.sh
# Without xtrace: the password hashes are not for the log
set +x
: "${USER_ENCRYPTED_PASSWORD:?set it in scripts/options}"
: "${ROOT_ENCRYPTED_PASSWORD:?set it in scripts/options}"
set -x

# Only the scripts: not what an editor left next to them, like a backup of
# an earlier version
for script in scripts/host/*.sh; do
  "$script"
done

# The copy includes the options, which may hold the disk password. It is not
# to stay in the new system when a script fails either, and what an earlier
# run left there is not to be run.
trap 'rm -rf "$ROOT"/root/installation' EXIT
rm -rf "$ROOT"/root/installation
cp -r scripts "$ROOT"/root/installation
for script in "$ROOT"/root/installation/chroot/*.sh; do
  arch-chroot "$ROOT" "${script#"$ROOT"}"
done
rm -r "$ROOT"/root/installation
trap - EXIT

# From the medium again: what cannot be done in the chroot
for script in scripts/finish/*.sh; do
  "$script"
done

close_installation
echo "Arch OS installation done"
