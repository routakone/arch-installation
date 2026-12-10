#!/bin/sh
set -eux

# The build account is only needed during the installation. The scripts that
# gave it or the user passwordless sudo took that away themselves, unless one
# was killed.
rm -f /etc/sudoers.d/devops /etc/sudoers.d/nopasswduser
if getent passwd devops > /dev/null; then
  sudo -iu devops gpgconf --kill all || true
  userdel -r devops || echo "WARNING: could not remove the devops user" >&2
fi
