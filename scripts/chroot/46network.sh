#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options
. "$curdir"/../lib.sh

#ssh-keygen -A
#systemctl enable sshd.service
systemctl enable systemd-timesyncd.service

pacman -S --noconfirm networkmanager

# A system profile, so the network comes up at boot before anyone logs in.
# INET_IFACE may be a glob, which only match.interface-name accepts. The
# profile is ignored unless only root can read it.
(
  umask 077
  nmcli --offline connection add type ethernet con-name wired \
    match.interface-name "$INET_IFACE" \
    > /etc/NetworkManager/system-connections/wired.nmconnection
)

pacman -S --noconfirm --ask 4 iptables-nft
allow_devops_sudo
sudo -iu devops sh <<EOF
set -eu
rm -rf network-hardening
git clone https://github.com/routakone/network-hardening.git
cd network-hardening
/opt/installation/verify-head
yay --build -i --answerclean=None --answerdiff=None --noconfirm .
EOF

# Don't start the internet if the firewall fails. No in hardening package
#mkdir /usr/lib/systemd/system/systemd-networkd.service.requires
#ln -s /usr/lib/systemd/system/nftables.service /usr/lib/systemd/system/systemd-networkd.service.requires/

systemctl enable NetworkManager.service
systemctl enable systemd-resolved.service

# enable the default firewall rules
systemctl enable nftables.service
# They let ssh in. Nothing here listens to it, and what is installed later is
# not to be open before someone opens it.
sed -i '/tcp dport ssh accept/d' /etc/nftables.conf
if grep -n 'dport' /etc/nftables.conf; then
  echo "The rules of /etc/nftables.conf open the ports above. They are not" >&2
  echo "the ones this script knows: see what they let in, and change it." >&2
  exit 1
fi

#inet_iface=$(ip addr show | awk '/inet.*brd/{print $NF; exit}')
# Twice in the file, the define would keep the rules from loading
add_line /etc/nftables.conf "define inet_iface = \"$INET_IFACE\""
add_line /etc/nftables.conf 'include "/etc/nftables/*"'
