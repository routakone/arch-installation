#!/bin/sh
set -eu

# Sets the kernel package linux$KERNEL_SUFFIX up to boot as a unified kernel
# image: the kernel, the initramfs, the microcode and the command line in one
# file. It is signed as a whole, so Secure Boot covers all of it. Signing the
# kernel alone would leave the initramfs and the command line, which are on
# the unencrypted ESP, to whoever gets to the disk.
#
# A second image, the fallback, differs only in its initramfs, which has every
# module and not just the ones this hardware was seen to need. It is the one to
# pick in the boot menu after a change of hardware, or when a new default image
# lacks something. It does not help when the kernel itself is the problem.
#
# For that there is SPARE=1, for a second kernel package to pick in the boot
# menu when the default one does not boot. The default of the menu is left as
# it is, and the kernel gets no fallback image: the two images of a kernel
# take about 320 MB, and the ESP does not hold them for every kernel.
#
# Run this before installing the kernel package: installing it builds the
# image. For a kernel that is already installed build it afterwards with
# mkinitcpio -p linux$KERNEL_SUFFIX.

: "${FOLDER:=/boot}"
: "${UUID:?the UUID of the LUKS partition, see scripts/current}"
pkgbase=linux${KERNEL_SUFFIX:-}
cmdline=/etc/kernel/cmdline-$pkgbase

kernel_hardenings="oops=panic lockdown=integrity edac_core.edac_mc_panic_on_ue=1 audit=1 audit_backlog_limit=8192 apparmor=1 amd_iommu=on intel_iommu=on vsyscall=none slab_nomerge mce=0 pti=on kvm-intel.vmentry_l1d_flush=always lsm=landlock,lockdown,yama,safesetid,apparmor,bpf page_alloc.shuffle=1 init_on_alloc=1 init_on_free=1 iommu.passthrough=0 iommu.strict=1 randomize_kstack_offset=on random.trust_cpu=0 efi=disable_early_pci_dma hardened_usercopy=1 vdso32=0 mitigations=auto"
root_options="root=/dev/mapper/root cryptdevice=UUID=$UUID:root:allow-discards rw rootflags=subvol=root ${BOOTLOADER_OPTS:-}"

# systemd-boot finds the images of EFI/Linux by itself, they need no entry
if [ -z "${SPARE:-}" ]; then
  cat <<EOF > "$FOLDER/loader/loader.conf"
default  arch-$pkgbase.efi
timeout  4
console-mode max
editor   yes
EOF
fi

# Goes into the image. With Secure Boot on, the image ignores a command line
# given by the boot loader, and the editor of the boot menu refuses the entry.
# With it off both work, so no second image is needed for another command
# line. One without a command line would have to stay unsigned: signed, it
# would boot with any root= or rdinit=.
mkdir -p /etc/kernel
echo "$root_options $kernel_hardenings" > "$cmdline"

# Without default_image and fallback_image the initramfs is only built into
# the image and never left on the ESP by itself.
mkdir -p /etc/mkinitcpio.d
cat <<EOF > /etc/mkinitcpio.d/"$pkgbase".preset
# mkinitcpio preset file for the '$pkgbase' package
# Written by bootloader-mkconfig.sh of arch-installation

# Stays unsigned: only the unified kernel image is to boot
ALL_kver="$FOLDER/vmlinuz-$pkgbase"
ALL_cmdline="$cmdline"

default_uki="$FOLDER/EFI/Linux/arch-$pkgbase.efi"

EOF
if [ -n "${SPARE:-}" ]; then
  echo "PRESETS=('default')" >> /etc/mkinitcpio.d/"$pkgbase".preset
else
  cat <<EOF >> /etc/mkinitcpio.d/"$pkgbase".preset
PRESETS=('default' 'fallback')

fallback_uki="$FOLDER/EFI/Linux/arch-$pkgbase-fallback.efi"
fallback_options="-S autodetect"
EOF
fi

# The hook of sbctl signs the kernel when a preset builds no unified kernel
# image, as the preset that mkinitcpio makes for a new kernel package does. A
# signed kernel boots with any initramfs and command line. A hook here takes
# the place of the one with the same name in /usr/lib/initcpio/post.
mkdir -p /etc/initcpio/post
cat <<'EOF' > /etc/initcpio/post/sbctl
#!/bin/sh
# Written by bootloader-mkconfig.sh of arch-installation in place of the hook
# of sbctl, which signs the kernel when there is no unified kernel image. A
# signed kernel boots with any initramfs and command line, so only a whole
# image is signed here.
set -eu

uki=${3:-}
if [ -z "$uki" ]; then
  echo "No unified kernel image was built, not signing the kernel alone"
  exit 0
fi

if ! sbctl setup --print-state --json | grep -q '"installed": *true'; then
  echo "Secure Boot keys do not exist, not signing"
  exit 0
fi

echo "Signing $uki"
# -s: sbctl verify and the pacman hook of sbctl know of the image too
sbctl sign -s "$uki"
EOF
chmod 755 /etc/initcpio/post/sbctl
