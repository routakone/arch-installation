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

# The IOMMU of AMD is on without an option, that of Intel is not
kernel_hardenings="oops=panic lockdown=integrity edac_core.edac_mc_panic_on_ue=1 audit=1 audit_backlog_limit=8192 apparmor=1 intel_iommu=on vsyscall=none slab_nomerge pti=on kvm-intel.vmentry_l1d_flush=always lsm=landlock,lockdown,yama,safesetid,apparmor,bpf page_alloc.shuffle=1 init_on_alloc=1 init_on_free=1 iommu.passthrough=0 iommu.strict=1 randomize_kstack_offset=on random.trust_cpu=0 efi=disable_early_pci_dma hardened_usercopy=1 vdso32=0 mitigations=auto"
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
new_cmdline="$root_options $kernel_hardenings"
# The file is also where the command line is edited by hand, see README.md
if [ -f "$cmdline" ] && [ "$(cat "$cmdline")" != "$new_cmdline" ]; then
  echo "Replacing the command line of $cmdline, which was:" >&2
  cat "$cmdline" >&2
fi
echo "$new_cmdline" > "$cmdline"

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

# Whatever fails in the initramfs ends in a shell: as root, without a
# password, and in a signed image, so with Secure Boot on too. A disk that is
# not found is enough to get there. Whoever is at the keyboard can then have
# that shell ask for the disk password the way the real prompt does, and leave
# the machine waiting for its user. So with Secure Boot on there is no shell.
# It is for mending a system that does not boot, and for that Secure Boot is
# turned off in the firmware setup, as for another command line.
mkdir -p /etc/initcpio/install /etc/initcpio/hooks
cat <<'EOF' > /etc/initcpio/install/lockshell
#!/bin/bash
# Written by bootloader-mkconfig.sh of arch-installation

build() {
    add_runscript
}

help() {
    cat <<HELPEOF
Powers the machine off where the initramfs would start its emergency shell,
when Secure Boot is on. The shell runs as root without a password, and in a
signed image it would do so for anyone at the keyboard.
HELPEOF
}
EOF
cat <<'EOF' > /etc/initcpio/hooks/lockshell
#!/usr/bin/ash
# Written by bootloader-mkconfig.sh of arch-installation

run_emergencyhook() {
    local state
    # Four bytes of attributes, then 1 when Secure Boot is on
    state=$(tail -c 1 /sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c 2>/dev/null | xxd -p)
    [ "$state" = 01 ] || return 0

    {
        echo
        echo "Secure Boot is on, so there is no emergency shell: it would be a root shell"
        echo "in a signed image, for anyone at the keyboard. To get it, turn Secure Boot"
        echo "off in the firmware setup."
        echo "Press enter to power off."
        # Without a console to read from, leave the time to read the above
        read -r _ || sleep 30
    } 0</dev/console 1>/dev/console 2>/dev/console
    poweroff -f
}
EOF

# A signed image opens the LUKS volume that has the UUID of its command line
# and starts what is inside. The UUID is no secret, and that of the real
# volume can be changed without its password. So a volume of someone else, on
# a USB stick say, can take its place: opened with a password of their own it
# starts their system, under Secure Boot, and that one asks the user for the
# real password. So the root file system holds a secret, and the images the
# checksum of it, to tell the root they were built for. Nobody gets to the
# secret without the password of the disk, and the checksum does not give it
# away.
if ! [ -s /etc/root-identity ]; then
  (
    umask 077
    head -c 32 /dev/urandom | base64 > /etc/root-identity
  )
fi
cat <<'EOF' > /etc/initcpio/install/rootidentity
#!/bin/bash
# Written by bootloader-mkconfig.sh of arch-installation

build() {
    local identity=/etc/root-identity sum

    add_runscript
    if ! [ -s "$identity" ]; then
        error "%s is missing: with Secure Boot on the image will not boot. bootloader-mkconfig.sh of arch-installation creates the file." "$identity"
        return 1
    fi
    sum=$(sha256sum < "$identity")
    echo "${sum%% *}" > "$BUILDROOT/etc/root-identity.sha256"
}

help() {
    cat <<HELPEOF
Starts the root file system only when its /etc/root-identity is the one this
image was built with. The image has the checksum of the file. Goes with the
lockshell hook: what does not match ends in the emergency shell.
HELPEOF
}
EOF
cat <<'EOF' > /etc/initcpio/hooks/rootidentity
#!/usr/bin/ash
# Written by bootloader-mkconfig.sh of arch-installation

run_latehook() {
    local identity=/sysroot/etc/root-identity want have

    want=$(cat /etc/root-identity.sha256 2>/dev/null)
    # Not a link: it would lead to a file of the initramfs
    if [ -f "$identity" ] && ! [ -L "$identity" ]; then
        have=$(sha256sum < "$identity")
        have=${have%% *}
    fi
    if [ -n "$want" ] && [ "$want" = "$have" ]; then
        return 0
    fi

    err "This is not the root file system that this image was built for:"
    echo "its /etc/root-identity does not match. Nothing of it has been started."
    echo "Unless the root was just restored from a backup, it is not yours: look"
    echo "for a disk that does not belong in the machine."
    # What the init does itself before its emergency shell. With Secure Boot
    # on the lockshell hook ends it here.
    # shellcheck disable=SC2086
    run_hookfunctions 'run_emergencyhook' 'emergency hook' $EMERGENCYHOOKS
    echo "Type 'exit' to boot it anyway"
    launch_interactive_shell
}
EOF

# The images of every kernel are built again in the same pacman transaction
# when something they share is updated: mkinitcpio, systemd, cryptsetup, the
# firmware. A bad update of one of those takes them all. So a copy is kept of
# the image that the machine last booted from, as one more line in the boot
# menu. It is a copy of a signed image with the command line inside. After an
# update of its kernel package the modules of that kernel are gone from the
# disk: the copy then still starts the system, with the drivers that its
# initramfs has, which is enough to bring the old packages back from
# /var/cache/pacman/pkg.
cat <<'EOF' > /usr/local/sbin/keep-known-good-image
#!/bin/sh
# Written by bootloader-mkconfig.sh of arch-installation. Run at each boot by
# known-good-image.service: copies the unified kernel image that this boot
# started from to arch-known-good.efi, as it is now known to boot.
set -eu

esp=${1:-/boot}
good=$esp/EFI/Linux/arch-known-good.efi

# Set by the stub of the booted image: its path on the ESP, like
# \EFI\Linux\arch-linux.efi, in UTF-16 after four bytes of attributes
var=/sys/firmware/efi/efivars/StubImageIdentifier-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f
name=$(tail -c +5 "$var" | tr -d '\0' | tr '\\' /)
name=${name##*/}
image=$esp/EFI/Linux/$name

case $name in
  arch-known-good.efi)
    echo "Booted from the known good image, it stays as it is"
    exit 0
    ;;
  arch-*-fallback.efi)
    # Three times the size, and booted when the default one already failed
    echo "Booted from a fallback image, the known good image stays as it is"
    exit 0
    ;;
  arch-*.efi) ;;
  *)
    echo "Booted from '$name', which is not an image of bootloader-mkconfig.sh"
    exit 0
    ;;
esac

if ! [ -f "$image" ]; then
  echo "$image is gone, the known good image stays as it is"
  exit 0
fi

# Built again after the boot, the file is not what was booted
if [ -n "$(find "$image" -newermt "$(uptime -s)")" ]; then
  echo "$image has changed since the boot, the known good image stays as it is"
  exit 0
fi

if [ -f "$good" ] && [ "$(sha256sum < "$image")" = "$(sha256sum < "$good")" ]; then
  exit 0
fi

# systemd-boot lists only *.efi, so it never sees a half written copy
trap 'rm -f "$good.new"' EXIT
cp "$image" "$good.new"
mv "$good.new" "$good"
echo "Kept $image as $good"
EOF
chmod 755 /usr/local/sbin/keep-known-good-image

cat <<EOF > /etc/systemd/system/known-good-image.service
# Written by bootloader-mkconfig.sh of arch-installation
[Unit]
Description=Keep a copy of the kernel image that this boot started from
# After whatever is set up to tell whether the boot succeeded
Requires=boot-complete.target
After=boot-complete.target
RequiresMountsFor=$FOLDER

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/keep-known-good-image $FOLDER

# Root, to write to the ESP, but with none of the privileges of root and
# nothing else to write to
CapabilityBoundingSet=
NoNewPrivileges=yes
ProtectSystem=strict
ReadWritePaths=$FOLDER
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
PrivateNetwork=yes
RestrictAddressFamilies=AF_UNIX

KeyringMode=private
LockPersonality=yes
MemoryDenyWriteExecute=yes
ProtectClock=yes
ProtectControlGroups=yes
ProtectHostname=yes
ProtectKernelLogs=yes
ProtectKernelModules=yes
ProtectKernelTunables=yes
RestrictNamespaces=yes
RestrictRealtime=yes
RestrictSUIDSGID=yes
SystemCallArchitectures=native
SystemCallFilter=@system-service
SystemCallErrorNumber=EPERM

[Install]
WantedBy=multi-user.target
EOF
systemctl enable known-good-image.service
