#!/bin/sh
set -eux

curdir=$(cd "$(dirname "$0")" && pwd)
. "$curdir"/../options

# TODO not all configurations succeed
pacstrap -K "$ROOT" base
# Written whole: appended, a second run would have every line twice. The file
# of the filesystem package has only comments.
genfstab -U -p "$ROOT" > "$ROOT"/etc/fstab
ln -sf ../run/systemd/resolve/stub-resolv.conf "$ROOT"/etc/resolv.conf
