#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../current

[ -z "${NO_SETUP_HARDWARE:-}" ] || exit 0

pacman -S --noconfirm sbctl
sbctl create-keys
sbctl sign -s /usr/lib/systemd/boot/efi/systemd-bootx64.efi

# The files of the ESP. The entry in the boot list of the firmware is made by
# finish/75bootentry.sh.
bootctl install
systemctl enable systemd-boot-update.service

# btrfs-progs: the btrfs of BINARIES below. Without the package mkinitcpio
# leaves the binary out of the images, with only an error among its output.
pacman -S --noconfirm mkinitcpio btrfs-progs
#echo 'HOOKS=(base systemd autodetect modconf kms keyboard block sd-encrypt filesystems fsck)' > /etc/mkinitcpio.conf.d/encrypted.conf
# Cannot access console on emergency with systemd
# microcode: the unified kernel image has no initrd lines to load it with
# lockshell, rootidentity: of bootloader-mkconfig.sh, see there
# keymap: that of KEYMAP in /etc/vconsole.conf. Nothing sets one, so the
# password of the disk is typed on the US layout, as on the installation
# medium.
# No consolefont: without a FONT in /etc/vconsole.conf the hook only warns
echo 'HOOKS=(base udev lockshell autodetect microcode modconf kms keyboard keymap block encrypt rootidentity filesystems fsck)' > /etc/mkinitcpio.conf.d/encrypted.conf
echo 'BINARIES=(btrfs)' >> /etc/mkinitcpio.conf.d/encrypted.conf
# Loaded by the image itself, so that /boot can be mounted when the modules of
# its kernel are not on the disk: under the known good image after an update
# of the kernel, or with a root from a snapshot of before one. Without /boot
# the boot ends in the emergency mode, where no image can be built either.
echo 'MODULES=(vfat)' >> /etc/mkinitcpio.conf.d/encrypted.conf

# Before the kernel: installing it builds and signs the unified kernel images
# from the preset this writes. /boot/vmlinuz-linux is not signed, see there.
UUID=$UUID "$curdir"/../tools/bootloader-mkconfig.sh
# A second kernel in the boot menu, for when an update of the first one does
# not boot. It is another package with its own modules, updated at its own
# pace. The previous version of linux would not do: its modules are gone from
# the disk once the package is updated.
UUID=$UUID KERNEL_SUFFIX=-lts SPARE=1 "$curdir"/../tools/bootloader-mkconfig.sh

pacman -S --noconfirm mokutil efibootmgr linux linux-lts linux-firmware amd-ucode intel-ucode

# TODO update systemd-boot hook

# The installation is not to end with a system that does not boot. sbctl
# verify succeeds for an unsigned file too, so go by what it prints.
for image in arch-linux.efi arch-linux-fallback.efi arch-linux-lts.efi; do
  SYSTEMD_ESP_PATH=/boot sbctl verify "/boot/EFI/Linux/$image" | grep 'is signed$'
done

# No EFI shell on the ESP: systemd-boot would offer it in the menu, and signed
# it would start under Secure Boot with the memory, the EFI variables and the
# ESP for anyone at the keyboard to change.

echo After the reboot, with the firmware in setup mode:
echo sbctl enroll-keys
echo or, when it refuses because of option ROMs:
echo sbctl enroll-keys --tpm-eventlog
echo See README.md before adding the keys of Microsoft with --microsoft

sbctl status
# Lsblk does not work in our chroot... TODO
SYSTEMD_ESP_PATH=/boot sbctl verify
efibootmgr
#mokutil --list-enrolled
