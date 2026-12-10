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
export BATCH=1

# https://bbs.archlinux.org/viewtopic.php?id=283207
# https://bugs.archlinux.org/task/76580
mkdir -m 0755 /root/gnupg
mount --bind /root/gnupg /etc/pacman.d/gnupg
pacman-key --init
pacman-key --populate
# At least keyring need to be kept up to date
pacman -Sy --noconfirm archlinux-keyring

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

umount -vR "$ROOT"

# Buge, lots of boot errors anyways
#machinename=arch-installation
#machinepath=/var/lib/machines/$machinename
#mkdir -p "$machinepath"
#mount -vo rbind "$BTRFSROOT"/root "$machinepath"
## For programs needing a working init
#mkdir -p /etc/systemd/nspawn
#cat >> /etc/systemd/nspawn/$machinename.nspawn <<EOF
#[Exec]
#NotifyReady=yes
#
#[Network]
#VirtualEthernet=no
#EOF
#machinectl start "$machinename"
#journalctl -M "$machinename" -b -p3
#for script in "$machinepath"/root/installation/nspawn/*; do
#  systemd-run --pty --pipe --wait --collect --service-type=exec -M "$machinename" "${script#"$machinepath"}"
#done
#machinectl poweroff "$machinename"
#umount -vR "$machinepath"

#mkdir -m 700 "$ROOT"/.ssh
#cp /root/.ssh/authorized_keys "$ROOT"/.ssh/

close_installation
echo "Arch OS installation done"
#shutdown -r "+1"
