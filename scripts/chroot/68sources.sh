#!/bin/sh
set -eu

# What the new system was built from besides the repositories of Arch. Before
# 70cleanup.sh, which removes the checkouts of the build account.

# The packages that are in no repository of pacman: ours, and those of the AUR
# that ours depend on. yay takes from the AUR whatever dependency the
# repositories do not have, by its name alone, and builds it unseen with root
# at hand. Anyone can publish a package there under a name that is free. So a
# name that is not expected stops the installation: it may be a dependency
# that was mistyped, or a package that the repositories have dropped.
ours="shlib arch-setup btrfs-setup network-hardening myhome"
aur="yay sec rasdaemon vim-language-server voikko-fi voikko-libreoffice xaskpass"
# What those are built with
aur="$aur foma"
unexpected=
for package in $(pacman -Qmq); do
  # makepkg puts the debug symbols into a package of their own
  case " $ours $aur " in
    *" ${package%-debug} "*) ;;
    *) unexpected="$unexpected $package" ;;
  esac
done
if [ -n "$unexpected" ]; then
  echo "Not from the repositories of Arch, and not expected:$unexpected" >&2
  echo "Whoever published it has run code as root in the new system. If it is" >&2
  echo "a new dependency of ours, add it to scripts/chroot/68sources.sh. If" >&2
  echo "not, find out where it came from, and install again." >&2
  exit 1
fi
