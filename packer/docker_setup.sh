#!/bin/sh
set -eux

cd /root
export NO_SETUP_HARDWARE=1
export BATCH=1
echo "UUID=hello" > scripts/current
pacman -Syu --noconfirm base-devel

. scripts/options
# Without xtrace: the password hashes are not for the log
set +x
: "${USER_ENCRYPTED_PASSWORD:?set it in scripts/options}"
: "${ROOT_ENCRYPTED_PASSWORD:?set it in scripts/options}"
set -x

for script in scripts/chroot/*.sh; do
  "$script"
done

echo "Arch OS installation done"
#shutdown -r "+1"
