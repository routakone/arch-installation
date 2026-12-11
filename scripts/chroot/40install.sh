#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../lib.sh

pacman -S --noconfirm etckeeper
git config --global user.email root@local
git config --global user.name root
etckeeper init


pacman -S --noconfirm \
  etckeeper vi neovim \
  wget postfix \
  base-devel \
  apparmor

# For local delivery only. postconf sets each in place, so a second run does
# not leave them twice.
postconf -e \
  'inet_interfaces = loopback-only' \
  'mynetworks_style = host' \
  'relay_transport = error' \
  'relay_domains =' \
  'default_transport = error' \
  'notify_classes = resource, software, bounce, 2bounce, delay, policy, protocol' \
  'default_destination_rate_delay = 1s'
systemctl enable postfix

# Fetch and build our packages. The home of the build account is ours alone:
# what an earlier run left there is removed and built again.
getent passwd devops > /dev/null || useradd --create-home --system --user-group --comment devops --shell /bin/sh devops
passwd -l devops
allow_devops_sudo

fpr=D47AF080A89B17BA083053B68DFE60B7327D52D6
mkdir -p -m 755 /opt/installation
install -m 644 "$curdir"/../gpgpubkey /opt/installation/gpgpubkey
# For the build account and the user: they check the heads of our repositories
install -m 755 "$curdir"/../verify-head.sh /opt/installation/verify-head

sudo -iu devops sh <<EOF
set -eu
rm -rf yay yay.tar.gz
wget https://aur.archlinux.org/cgit/aur.git/snapshot/yay.tar.gz
tar -xaf yay.tar.gz
cd yay
makepkg --syncdeps --noconfirm --install
EOF

sudo -iu devops sh <<EOF
set -eu
gpg --batch --no-tty --import < /opt/installation/gpgpubkey
printf '5\ny\n' | gpg --command-fd 0 --batch --no-tty --edit-key $fpr trust

rm -rf shlib
git clone https://github.com/routakone/shlib.git
cd shlib
/opt/installation/verify-head
yay --build -i --answerclean=None --answerdiff=None --noconfirm .
EOF

sudo -iu devops sh <<EOF
set -eu
rm -rf arch-setup
git clone https://github.com/routakone/arch-setup.git
cd arch-setup
/opt/installation/verify-head
yay --build -i --answerclean=None --answerdiff=None --noconfirm .
EOF
systemctl enable sensord-rrd.service mylighttpd.service
systemctl enable myreflector.timer aur.timer paccache.timer
systemctl enable sec-journal.service sec-journal-warn.service sec-audit.service
# the notifications of what sec finds, for every user
systemctl --global enable syswatch.service
systemctl enable smartd.service auditd.service
# Not ras-mc-ctl.service: it names the memory slots as the mainboard has them
# printed, from a list of boards that it comes with, and fails at every boot on
# a board that is not there. rasdaemon logs the errors without the names.
systemctl enable rasdaemon.service
# The users see only their own processes, the proc group all of them
systemctl enable proc-hidepid.service

# To nvim of the same directory, which is the one of arch-setup: it runs the
# editor and its plugins without the network
ln -sf nvim /usr/local/bin/vim
systemctl enable apparmor.service

# default 3 is annoying
echo 'deny = 30' > /etc/security/faillock.conf

sudo -iu devops sh <<EOF
set -eu
rm -rf btrfs-setup
git clone https://github.com/routakone/btrfs-setup.git
cd btrfs-setup
/opt/installation/verify-head
makepkg --syncdeps --noconfirm --install
EOF
systemctl enable btrfs-balance@-.timer btrfs-scrub-resume@-.service btrfs-scrub@-.timer
