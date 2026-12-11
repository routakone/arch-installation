#!/bin/sh
set -eu

# Fails unless the head of the checkout in the current directory is signed
# with our key, the one of gpgpubkey. Installed for the accounts that build
# our packages.
#
# git verify-commit alone is content with a signature of any key of the
# keyring, and yay adds there the keys that the packages of the AUR name. The
# trust that gpg has in the key does not tell ours apart either: gpg gives none
# to a signature that names a user ID the key no longer has, as those from
# before the account was renamed do.

fpr=$(gpg --show-keys --with-colons /opt/installation/gpgpubkey | awk -F: '$1 == "fpr" { print $10; exit }')

git verify-commit -v HEAD
# The line ends with the fingerprint of the primary key
if ! git verify-commit --raw HEAD 2>&1 | grep -q "^\[GNUPG:\] VALIDSIG .* $fpr\$"; then
  echo "The head of $PWD is signed, but not with our key $fpr" >&2
  exit 1
fi
