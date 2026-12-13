#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
export LC_ALL=C

if [[ $# -ne 2 ]]; then
    printf 'Usage: %s /path/to/arm64-static-busybox output.cpio.gz\n' "$0" >&2
    exit 2
fi

project_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
busybox=$1
archive=$2
machine=$(readelf -hW "$busybox" | awk -F: '/Machine:/ { sub(/^[[:space:]]+/, "", $2); print $2 }')
program_headers=$(readelf -lW "$busybox")
if [[ $machine != AArch64 || $program_headers == *INTERP* || $program_headers == *DYNAMIC* ]]; then
    printf 'BusyBox must be a static ARM64 ELF executable.\n' >&2
    exit 2
fi

mkdir -p -- "$(dirname -- "$archive")"
work=$(mktemp -d "$(dirname -- "$archive")/.j81-initramfs.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
root="$work/root"
mkdir -p "$root"/{bin,dev,newroot,proc,sys}
install -m 0755 "$busybox" "$root/bin/busybox"
install -m 0755 "$project_root/initramfs/init" "$root/init"
for applet in cat cttyhack findfs ip mount setsid sh sleep switch_root tr umount uname; do
    ln -s busybox "$root/bin/$applet"
done

fakeroot bash -euo pipefail -c '
    cd -- "$1"
    mknod -m 0600 dev/console c 5 1
    mknod -m 0666 dev/null c 1 3
    find . -exec touch -h -d "@0" -- {} +
    find . -print0 | sort -z | cpio --null --create --format=newc --owner=0:0 --reproducible --quiet
' bash "$root" | gzip -n > "$work/initramfs.cpio.gz"
mv -- "$work/initramfs.cpio.gz" "$archive"
printf 'Wrote %s\n' "$archive"
