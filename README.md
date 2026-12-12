Scripts for installing arch linux.

# Pre setup

* Configure `scripts/options`.
* Check nvme preferred sector size with `nvme` util.
* A password used to access the machine during installation can be created with
  `mkpasswd -m yescrypt` command of the `whois` package.

# Install

* Run the scripts in order in `scripts/host` folder.
* Then in `scripts/chroot` folder.
* Then in `scripts/finish` folder, from the medium again.
* Reboot.

See `packer/create_chroot.sh` for an example.

When a script fails, run it again and go on from there: each of them can be
run a second time. Or start over from `scripts/host/12partition.sh`, which
first unmounts and closes what the earlier run left.

# Post setup

* Run `scripts/tools/check-installation.sh` as root. It tells whether the
  system that came up is what the installation is to leave: what it booted
  from and what on the ESP is signed, the encryption and the mounts, the units,
  what is open to the network and what the installation was to remove. Run it
  again once the keys below are enrolled, and after building the images by
  hand.

* Enroll the Secure Boot keys, with the firmware in setup mode. Take the first
  of these that works:
  * `sbctl enroll-keys` enrolls your own keys only. sbctl refuses when the
    machine has option ROMs, like that of a graphics card: they would no
    longer load.
  * `sbctl enroll-keys --tpm-eventlog` adds the checksums of the option ROMs
    of this machine. sbctl calls it experimental. Enroll again after changing
    such a device or updating its firmware. Before trying, make sure there is
    a way to see the firmware setup without the option ROMs, like a display on
    the graphics of the processor.
  * `sbctl enroll-keys --microsoft` adds the keys of Microsoft, and with them
    everything Microsoft has signed. That includes the boot loaders of other
    distributions, whose kernels boot with any initramfs. So whoever gets to
    the disk can again have the machine ask for the disk password with their
    own code, as before the kernel image was signed as a whole.

* Set a password for the firmware setup. Secure Boot is turned off there, and
  with it off the machine asks for the disk password with anyone's code again.
  On many desktop boards clearing the CMOS removes the password, so it stops
  someone at the keyboard, not someone who opens the case.

* The disk password is asked with the US keyboard layout, and so are the
  passwords of the console: nothing sets a `KEYMAP` in `/etc/vconsole.conf`.
  The desktop may have another layout. Change the disk password with the US
  one on, or the new one may not be what the keys give at the next boot.

* Make a copy of the LUKS header, and see to the rest of what
  [Recovery](#recovery) lists to have.

* Start other services provided by
  [arch-setup](https://github.com/routakone/arch-setup).

* Configure sensors with `sensors-detect`.

* Install linux-my-hardened. Run `scripts/tools/bootloader-mkconfig.sh` for it
  first, with the UUID of the LUKS partition:
  ```
  UUID=... KERNEL_SUFFIX=-my-hardened scripts/tools/bootloader-mkconfig.sh
  ```
  It makes the kernel the default and has it built into a signed unified
  kernel image. A kernel installed without that stays unsigned and does not
  boot under Secure Boot.

* Gnome settings, keyboard...

* Calibrate display and use its icc profile.

* Configure `/etc/btrbk/btrbk.conf` and enable `backup-btrbk@daily.timer` and
  `backup-btrbk@hourly.timer`.

* Update nvme firmware with nvme-cli

* Create/import ssh and gpg key

* Configure firefox

* Configure -j $cpucount-2 to makepkg.conf

* X11 device config

* Wayland disable mouse acceleration

* Check device passes fwupd security checks

* With ECC memory, check that it is in use: `ras-mc-ctl dimm --status` says
  that the drivers are loaded, and `ras-mc-ctl dimm --error-count` lists the
  modules. If `ras-mc-ctl dimm --print-labels` knows the mainboard, enable
  `ras-mc-ctl.service` to have the errors name the slots. On other boards that
  service fails.

# Kernels

The installation leaves three signed unified kernel images in the boot menu:

* `linux`, the default.
* `linux` with every module in its initramfs, marked fallback. Pick it after
  a change of hardware, or when the default image lacks something.
* `linux-lts`, a spare. Pick it when an update of `linux` does not boot.

An update of what the images share, like mkinitcpio, systemd or cryptsetup,
builds all of them again, and can break all of them. So
`known-good-image.service` copies the image of each successful boot to
`arch-known-good.efi`, a fourth line in the menu that such an update leaves
alone. The menu shows it with its file name while its version is that of
another image, and with only its older version after that. Once its kernel
package has been updated, the modules of its kernel are gone from the disk and
it comes up with the drivers of its initramfs alone: the console, the drives
and `/boot`, but no network. Bring the old packages back from
`/var/cache/pacman/pkg` with `pacman -U` and run `mkinitcpio -P`.

To add another spare kernel, here linux-zen:
```
UUID=... KERNEL_SUFFIX=-zen SPARE=1 scripts/tools/bootloader-mkconfig.sh
pacman -S linux-zen
```
Without `SPARE=1` the kernel becomes the default and gets a fallback image
too. The two images of a kernel take about 320 MB of the ESP, a spare one
about 70 MB. An image that the ESP has no room for is left out: mkinitcpio
ends with `No space left on device`, and the other images stay as they are.

# Kernel command line

The command line is in the images. With Secure Boot on it cannot be changed
in the boot menu. To boot once with another one, turn Secure Boot off in the
firmware setup: the editor of the boot menu then works, and the image takes
the command line it gives. Turn Secure Boot back on afterwards.

For a lasting change edit the file of the kernel package, like
`/etc/kernel/cmdline-linux`, and build its images again with
`mkinitcpio -p linux`.

# Emergency shell

With Secure Boot on the initramfs has no emergency shell. Where it would start
one, like when the disk is not found, it says so and powers off. The shell is
a root shell without a password, and in a signed image it would be there for
anyone at the keyboard, to have it ask for the disk password the way the real
prompt does. To get the shell turn Secure Boot off in the firmware setup.

# Root file system

An image starts only the root file system it was built on. `/etc/root-identity`
there is a secret, and the images have its checksum. Without that a LUKS
volume of someone else with the UUID of the real one, on a USB stick say,
would be opened with their password and its system started under Secure Boot,
to ask for the real password. With a root that does not match, the image says
so and goes to the emergency shell, so with Secure Boot on it powers off.

A root restored from a backup has another `/etc/root-identity` than the
images of a new installation. Build the images from the restored root before
booting it, as in [Onto a new drive](#onto-a-new-drive). Whoever has the file
can make a root that the images start, so it is not for sharing.

# What the system is built from

Nothing is pinned to a version: an installation takes what is newest that
day. What there is to tell the real thing by depends on the source:

* The packages of Arch have the signatures that pacman checks. `pacstrap -K`
  gives the new system a keyring of its own.
* Our repositories at GitHub: shlib, arch-setup, btrfs-setup,
  network-hardening, dotfiles and vimfiles. The head of each has to be signed
  with the key of `scripts/gpgpubkey`. An older commit has as good a
  signature, so whoever serves the repositories can hand out any state that
  one of them has been in. The installation lists the commits it took, and
  `scripts/tools/check-installation.sh` shows the list again: see that each
  is the last one of its repository.
* The AUR has nothing to check a package against. From there come yay, which
  is built first, and what our packages depend on: sec, rasdaemon,
  vim-language-server, voikko-fi with the foma it is built with,
  voikko-libreoffice and xaskpass. They are built as they are that day,
  unseen, by an account that has root while it builds. Later `aurmatic` of
  arch-setup shows what has changed before it updates one. Any other package
  from outside the repositories of Arch stops the installation, see
  `scripts/chroot/68sources.sh`.
* `updatedots` of the dotfiles fetches the plugins of the editor, and their
  builds download more. That runs as the user, without root.

# What the machine offers to the network

Nothing. What listens does so on the loopback interface alone: postfix for the
mail of the machine itself, lighttpd for the graphs of the sensors, and the
resolver. sshd is installed, as a dependency, and not enabled.

The firewall is the stock `/etc/nftables.conf` of Arch without its rule that
lets ssh in, and with the rules of
[network-hardening](https://github.com/routakone/network-hardening) after it.
What comes in unasked is dropped, but for ICMP and the replies of DHCPv6. To
open a port, add a rule to the input chain of `/etc/nftables.conf`: enabling a
service is not enough. `scripts/tools/check-installation.sh` reports both a
port that the firewall lets in and a service that listens to more than the
loopback interface.

Bluetooth is on where there is an adapter.

# Accounts

`NORMAL_USER` of `scripts/options` is the administrator of the machine: sudo
lets the account run anything as anyone, with its own password. It is in the
`proc` group, which sees the processes of every account. From the others
`proc-hidepid.service` of arch-setup hides all but their own. As a member of
`users` it runs `hidepid` of arch-setup and `nj` and `an` of network-hardening
without a password. The mail to root, like what smartd has to tell, goes to
this account.

root has a password of its own, for the console, `su` and the rescue shell.
polkit asks for it too, when a program of the desktop wants to do something as
the administrator: the `wheel` group, whose members it would ask for their
own, is empty. It is no stronger a lock than the password of the user, which
gives root with sudo.

A home is closed to the other accounts. So what is to be kept from the
programs that the user runs, like a diary, can have an account of its own:
```
useradd --create-home --user-group --shell /usr/bin/zsh NAME
passwd -l NAME
```
It has no password to log in with, and is used with `sudo -iu NAME`, or
`sux NAME` of arch-setup for a program with a window. sudo remembers the
password for five minutes in the terminal that it was typed in, and for that
time a program started there gets in as well.

# Recovery

Have these while the machine still works:

* A copy of the LUKS header, kept somewhere else than on the drive:
  ```
  cryptsetup luksHeaderBackup /dev/nvme0n1p3 --header-backup-file luks-header.img
  ```
  The header is the first 16 MiB of the partition. Once something has written
  over it the password opens nothing, and `cryptsetup luksHeaderRestore` with
  the copy is the only way back. The copy opens the drive with the password of
  the day it was made, also after the password of the drive has been changed:
  make a new copy then and destroy the old one.
* Backups that open without this drive: with a password you know, and not
  only with a key file that is on the root file system.
* The backups encrypted. That of `root` has the Secure Boot keys of
  `/var/lib/sbctl` and `/etc/root-identity` in it.
* The password of the firmware setup. What is done from the installation
  medium below needs Secure Boot off.

## From the installation medium

Turn Secure Boot off in the firmware setup: the medium is not signed with the
keys of the machine. Then open the system and go in:
```
cryptsetup open /dev/nvme0n1p3 root
mount -o subvol=root /dev/mapper/root /mnt
arch-chroot /mnt
mount -a
```
`mount -a` is given inside. It mounts `/home`, `/var/log` and `/boot` as the
system does, and complains of the lines of `/etc/fstab` for drives that are not
open, like that of the backups. When done, `exit`, `umount -R /mnt` and
`cryptsetup close root`.

## The ESP

Nothing on the ESP is needed to make it again: all of it comes from the root
file system. In the running system, or in the chroot above:
```
bootctl install
for dir in /usr/lib/modules/*/; do
  install -m 644 "$dir"vmlinuz /boot/vmlinuz-"$(cat "$dir"pkgbase)"
done
mkinitcpio -P
```
The loop copies the kernels to where the images are built from, as installing
a kernel package does. While the copies there are those of the installed
packages, `mkinitcpio -P` alone builds the images again.

In the chroot `bootctl` leaves the boot list of the firmware as it is. A new
drive is not in the list, and is started only as `EFI/BOOT/BOOTX64.EFI`. After
`exit`, with the system still mounted, write the entry from the medium:
```
bootctl --root=/mnt --variables=yes install
```
In the running system `bootctl install` writes it. Run that as well when
`scripts/tools/check-installation.sh` tells that the entry is missing, like
after an update of the firmware that emptied the list.

When the file system of the ESP is beyond `fsck.fat`, make a new one first:
```
mkfs.fat -F32 -n ESP /dev/nvme0n1p1
blkid -s UUID -o value /dev/nvme0n1p1
```
Give the UUID to the line of `/boot` in `/etc/fstab` and `mount /boot`. After
`bootctl install` write `/boot/loader/loader.conf` again, with the image of
the default kernel:
```
default  arch-linux.efi
timeout  4
console-mode max
editor   yes
```

## Root from a snapshot

The snapshots of btrbk are in `_btrbk_snap` at the top level of the file
system, which is mounted on `/media/btrfs_root`. From the installation medium
`mount -o subvolid=5 /dev/mapper/root /mnt` gets there. In that directory:
```
mv root root.old
btrfs subvolume snapshot _btrbk_snap/root.<time> root
rmdir root/var/cache/pacman/pkg
mv root.old/var/cache/pacman/pkg root/var/cache/pacman/pkg
```
The package cache is a subvolume inside the root, and a snapshot leaves it
out. What the snapshot has in its place is a directory that cannot be written
to, and pacman fails on it. So the cache is moved over, and so are the other
subvolumes that were made inside the root, like `/var/cache/aurup/yay`.

The next boot starts the snapshot, with the images of the old root: the ESP
is in no snapshot. Where the kernel was updated in between, the snapshot does
not have the modules of the kernel in the images, and the system comes up
with the drivers of the initramfs alone. Make the images again as in
[The ESP](#the-esp), with the loop, and boot once more. After that
`btrfs subvolume delete -R root.old` removes the old root.

An `/etc/fstab` of an older genfstab has `subvolid=` next to `subvol=` in its
lines. Remove it there: a subvolume made from a snapshot has another number,
and a `/home` or `/var/log` replaced this way would not be mounted.

## Onto a new drive

With `scripts/options` as for an installation, run the scripts of
`scripts/host` up to `21mksubvols.sh`. They leave the new file system mounted
on `$BTRFSROOT`, with empty subvolumes. Put the backups in their place:
```
cd /mnt/btrfs
btrfs subvolume delete root home var_log
mkdir _btrbk_snap
for name in root home var_log; do
  btrfs send /media/remote_backup/_btrbk/$name/$name.<time> | btrfs receive _btrbk_snap
  btrfs subvolume snapshot _btrbk_snap/$name.<time> $name
done
```
Then run `scripts/host/22mountfs.sh` and go in with `arch-chroot /mnt/root`.
The files that came from the backup name the old drive. Give them what these
print for the new one:

* `blkid -s UUID -o value /dev/mapper/crypt_root`: the UUID of the lines of
  the btrfs in `/etc/fstab`. Remove `subvolid=` from them as well, see above.
* `blkid -s UUID -o value /dev/nvme0n1p1`: the UUID of the line of `/boot`
  in `/etc/fstab`.
* `blkid -s PARTUUID -o value /dev/nvme0n1p2`: the PARTUUID of swap in
  `/etc/crypttab`.
* `cryptsetup luksUUID /dev/nvme0n1p3`: the UUID after `cryptdevice=` in the
  files `/etc/kernel/cmdline-*`.

Then make the ESP as in [The ESP](#the-esp), `loader.conf` included, with
`--root=/mnt/root` for the entry of the firmware. The images are signed with
the keys that came with the root. On the machine they were enrolled on, Secure
Boot can be turned back on as it is. On another one enroll them as after an
installation.

# TODO

* gpg pubring.db.lock is held

# Dependencies

* edk2-ovmf
* packer
* qemu
* libvirt
* docker, for the test of the chroot scripts alone

# Testing

Configure `packer/config.auto.pkrvars.hcl` if necessary.
Create virtual machine image
```
cd packer
make ssh_key
make qemuimage
```

Start the image
```
rm OVMF_VARS.fd
./qemu.sh
```

The machine has the checkout over 9p. In it, as root:
```
mount -t 9p -o trans=virtio,ro repo /mnt
/mnt/scripts/tools/check-installation.sh
```
A new `OVMF_VARS.fd` does not have the boot loader in its list: the check
tells to run `bootctl install`. Its firmware is in setup mode. QEMU has no TPM
for sbctl to look for option ROMs with, so there the keys are enrolled with
```
sbctl enroll-keys --yes-this-might-brick-my-machine
```
and the next `./qemu.sh` boots with Secure Boot on. Run the check again then.

For faster chroot only script testing, use docker. It needs `scripts/options`
and the `ssh_key` of above too:
```
make dockerimage
```
The image is `arch-test-image`. It has no kernel and no boot loader.

# Debug

Debug packer with
```
export PACKER_LOG=1
```
