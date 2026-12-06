#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../current
: "${USER_ENCRYPTED_PASSWORD:?set it in scripts/options}"
: "${ROOT_ENCRYPTED_PASSWORD:?set it in scripts/options}"

echo "root:$ROOT_ENCRYPTED_PASSWORD" | chpasswd --encrypted

pacman -S --noconfirm zsh
useradd --create-home --user-group --comment "$NORMAL_USER_REAL_NAME" --shell /usr/bin/zsh "$NORMAL_USER"
gpasswd -a "$NORMAL_USER" users
gpasswd -a "$NORMAL_USER" games
# is shit
#homectl create "$NORMAL_USER" --real-name "$NORMAL_USER_REAL_NAME" --storage=subvolume --shell /usr/bin/zsh
# Never leave the temporary rule behind, even when the setup below fails
trap 'rm -f /etc/sudoers.d/nopasswduser' EXIT
echo "$NORMAL_USER ALL=(root) NOPASSWD: ALL" > /etc/sudoers.d/nopasswduser
echo "$NORMAL_USER:$USER_ENCRYPTED_PASSWORD" | chpasswd --encrypted

fpr=D47AF080A89B17BA083053B68DFE60B7327D52D6

# Clones the dotfiles for the user $1 and sets them up. $2 is run in the
# checkout before the setup, when the options are those of the template.
setup_dotfiles() {
  script=$(mktemp)
  cat > "$script" <<EOF
set -eux
gpg --batch --no-tty --import < /opt/installation/gpgpubkey
printf '5\ny\n' | gpg --command-fd 0 --batch --no-tty --edit-key $fpr trust

git clone https://github.com/routakone/dotfiles.git
cd dotfiles
git verify-commit -v HEAD
cp options.template options
$2
# Clones vimfiles into the checkout and sets up both. A failure here, like a
# plugin that does not build, can be fixed on the installed system by running
# updatedots again, and is no reason to leave the rest of the installation undone.
dot_files/bin/updatedots || echo "WARNING: updatedots failed for $1, run it again after the installation" >&2
EOF
  chown "$1": "$script"
  sudo -iu "$1" env "BATCH=${BATCH:-}" sh "$script"
  rm "$script"
}

# The mail of root goes to the admin, see below. The dotfiles of the user show
# a notification of what the admin tells of it.
setup_dotfiles "$NORMAL_USER" "
(cd pacman/myhome && yay --build -i --answerclean=None --answerdiff=None --noconfirm .)
sed -i 's/^mail_admin_user=.*/mail_admin_user=$ADMIN_USER/' options
"

rm -f /etc/sudoers.d/nopasswduser
cat > /etc/sudoers.d/10sudoers <<EOF
User_Alias SUDOERS = $NORMAL_USER
SUDOERS ALL=(ALL:ALL) ALL
EOF


useradd --create-home --user-group --comment "$ADMIN_USER" --shell /usr/bin/zsh "$ADMIN_USER"
gpasswd -a "$ADMIN_USER" users
# Use sudo
passwd -l "$ADMIN_USER"

# Receive sensitive mail to a protected account
sed -ri "s/^#?root:.*/root: $ADMIN_USER/g" /etc/postfix/aliases
postalias /etc/postfix/aliases

# The dotfiles of the admin tell the user that root got mail, and not what the
# mail says.
setup_dotfiles "$ADMIN_USER" "
sed -i -e 's/^mail_admin_user=.*/mail_admin_user=$ADMIN_USER/' \
  -e 's/^#mail_listeners=.*/mail_listeners=\"$NORMAL_USER\"/' options
"
