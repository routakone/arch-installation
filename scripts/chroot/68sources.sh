#!/bin/sh
set -eu

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options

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

# The heads of our repositories had to be signed with our key, but an old
# commit has as good a signature as the last one, and nothing here can tell
# the two apart. So the commits are listed for the one who made them:
# check-installation.sh shows the list again.
head_of() {
  if [ -d "$1"/.git ]; then
    # The checkout is of another account, which git takes from root only when told
    git -c safe.directory="$1" -C "$1" log -1 --format='%cs %h %s'
  else
    echo "no checkout"
  fi
}
user_home=$(getent passwd "$NORMAL_USER" | cut -d: -f6)
list=/opt/installation/sources
# Without the build account 70cleanup.sh has been run, and the checkouts went
# with it: the list of the earlier run stays
if build_home=$(getent passwd devops | cut -d: -f6) && [ -n "$build_home" ]; then
  {
    for repo in shlib arch-setup btrfs-setup network-hardening; do
      printf '%-17s %s\n' "$repo" "$(head_of "$build_home/$repo")"
    done
    printf '%-17s %s\n' dotfiles "$(head_of "$user_home"/dotfiles)"
    # Cloned by updatedots of the dotfiles
    printf '%-17s %s\n' vimfiles "$(head_of "$user_home"/dotfiles/vim)"
  } > "$list"
fi
echo "Built from these commits. See that each is the last one of its repository:"
cat "$list"
