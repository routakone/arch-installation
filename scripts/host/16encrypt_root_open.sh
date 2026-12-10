#!/bin/sh
set -eu

curdir=$(cd "$(dirname "$0")" && pwd)
if [ -f "$curdir"/../current ]; then
  . "$curdir"/../current
fi
. "$curdir"/../options
. "$curdir"/../lib.sh
partition=${1:-$(disk_partition 3)}

if [ -b "$ROOTMAPPER" ]; then
  check_rootmapper "$partition"
  echo "$ROOTMAPPER is open already"
  exit 0
fi

if [ "${BATCH:-}" = 1 ]; then
  printf '%s' "$CRYPT_PASSWORD" | cryptsetup luksOpen --key-file=- "$partition" "${ROOTMAPPER##*/}"
else
  cryptsetup luksOpen "$partition" "${ROOTMAPPER##*/}"
fi
echo "$partition open in $ROOTMAPPER"
