Scripts for installing arch linux.

# Pre setup

* Configure `scripts/options`.
* Check nvme preferred sector size with `nvme` util.
* A password used to access the machine during installation can be created with
  `mkpasswd -m yescrypt` command of the `whois` package.

# Install

* Run the scripts in order in `scripts/host` folder.
* Then in `scripts/chroot` folder.
* Reboot.

See `packer/create_chroot.sh` for an example.

# Post setup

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

* Used `edac-util --vv` and see if EDAC registers modules in dmesg to verify ECC
  is enabled.

* Check ecc is enabled by grepping edac in dmesg

* Use `bootctl` to verify secureboot status

# Kernel command line

The command line is in the signed unified kernel images, the default one and
the fallback one, which has every module in its initramfs. With Secure Boot on
it cannot be changed in the boot menu. To boot once with another one, turn
Secure Boot off in the firmware setup: the editor of the boot menu then
works, and the image takes the command line it gives. Turn Secure Boot back
on afterwards.

For a lasting change edit `/etc/kernel/cmdline-linux` and build the images
again with `mkinitcpio -p linux`.

# TODO

* gpg pubring.db.lock is held

# Dependencies

* edk2-ovmf
* packer
* qemu
* libvirt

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

For faster chroot only script testing, use docker:
```
make dockerimage
```

# Debug

Debug packer with
```
export PACKER_LOG=1
```
