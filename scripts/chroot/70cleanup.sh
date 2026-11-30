#!/bin/sh
set -eux

# The build account is only needed during the installation. Don't leave its
# passwordless sudo behind.
rm /etc/sudoers.d/devops
sudo -iu devops gpgconf --kill all || true
userdel -r devops || echo "WARNING: could not remove the devops user" >&2
