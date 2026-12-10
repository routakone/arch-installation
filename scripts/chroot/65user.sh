#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../current
# The password of the admin account is locked below, and with one name for
# both that would be the password of the user
if [ "$NORMAL_USER" = "$ADMIN_USER" ]; then
  echo "NORMAL_USER and ADMIN_USER of scripts/options are to be two accounts" >&2
  exit 1
fi
# Without xtrace wherever a password hash is expanded: they are not for the
# log of the installation
set +x
: "${USER_ENCRYPTED_PASSWORD:?set it in scripts/options}"
: "${ROOT_ENCRYPTED_PASSWORD:?set it in scripts/options}"
echo "root:$ROOT_ENCRYPTED_PASSWORD" | chpasswd --encrypted
set -x

pacman -S --noconfirm zsh
getent passwd "$NORMAL_USER" > /dev/null ||
  useradd --create-home --user-group --comment "$NORMAL_USER_REAL_NAME" --shell /usr/bin/zsh "$NORMAL_USER"
gpasswd -a "$NORMAL_USER" users
gpasswd -a "$NORMAL_USER" games
# Sees the processes of every user, which proc-hidepid.service hides from the
# rest. With sudo the user gets to see them anyway.
gpasswd -a "$NORMAL_USER" proc
# is shit
#homectl create "$NORMAL_USER" --real-name "$NORMAL_USER_REAL_NAME" --storage=subvolume --shell /usr/bin/zsh
set +x
echo "$NORMAL_USER:$USER_ENCRYPTED_PASSWORD" | chpasswd --encrypted
set -x

fpr=D47AF080A89B17BA083053B68DFE60B7327D52D6

# myhome of the dotfiles depends on rustup, and on packages of the AUR that
# build with cargo. Without rustup there to provide it, yay installs rust for
# the builds, and then fails on the conflict of the two.
# --ask 4: replaces the rust that a run that failed so has left
pacman -S --noconfirm --ask 4 rustup

# Runs the script given in the standard input as the user
as_user() {
  script=$(mktemp)
  cat > "$script"
  chown "$NORMAL_USER": "$script"
  sudo -iu "$NORMAL_USER" env "BATCH=${BATCH:-}" sh "$script"
  rm "$script"
}

# yay installs the package it builds, which takes root. Never leave the
# temporary rule behind, even when the build fails
trap 'rm -f /etc/sudoers.d/nopasswduser' EXIT
echo "$NORMAL_USER ALL=(root) NOPASSWD: ALL" > /etc/sudoers.d/nopasswduser
as_user <<EOF
set -eux
gpg --batch --no-tty --import < /opt/installation/gpgpubkey
printf '5\ny\n' | gpg --command-fd 0 --batch --no-tty --edit-key $fpr trust

# A checkout that is there stays: in the home of the user it may not be ours
# to remove
[ -d dotfiles ] || git clone https://github.com/routakone/dotfiles.git
cd dotfiles
git verify-commit -v HEAD
cd pacman/myhome
yay --build -i --answerclean=None --answerdiff=None --noconfirm .
EOF
# Gone before updatedots, which needs no root and builds and runs code from
# many more sources: the plugins of the editor and what their builds download
rm -f /etc/sudoers.d/nopasswduser

# Of myhome: gives pipewire its realtime priority. Needs to be started before
# gdm to avoid warnings
systemctl enable rtkit-daemon.service

as_user <<EOF
set -eux
cd dotfiles
# Not over the options of a checkout that was there
[ -e options ] || cp options.template options
# Clones vimfiles into the checkout and sets up both. A failure here, like a
# plugin that does not build, can be fixed on the installed system by running
# updatedots again, and is no reason to leave the rest of the installation undone.
dot_files/bin/updatedots || echo "WARNING: updatedots failed, run it again after the installation" >&2
EOF

cat > /etc/sudoers.d/10sudoers <<EOF
User_Alias SUDOERS = $NORMAL_USER
SUDOERS ALL=(ALL:ALL) ALL
EOF


getent passwd "$ADMIN_USER" > /dev/null ||
  useradd --create-home --user-group --comment "$ADMIN_USER" --shell /usr/bin/zsh "$ADMIN_USER"
gpasswd -a "$ADMIN_USER" users
# Use sudo
passwd -l "$ADMIN_USER"

# Receive sensitive mail to a protected account
sed -ri "s/^#?root:.*/root: $ADMIN_USER/g" /etc/postfix/aliases
postalias /etc/postfix/aliases
