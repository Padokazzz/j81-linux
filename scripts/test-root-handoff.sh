#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
    printf 'Usage: %s /path/to/arm64/Image [alpine-ci.ext4]\n' "$0" >&2
    exit 2
fi

project_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
busybox=$(command -v busybox)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
"$project_root/scripts/build-initramfs.sh" "$busybox" "$work/initramfs.cpio.gz"
disk="$work/root.ext4"
marker=J81_ROOTFS_BOOT_OK
if [[ $# -eq 2 ]]; then
    disk=$2
    marker=J81_ALPINE_BOOT_OK
else
    mkdir -p "$work/root"/{bin,dev,proc,sbin,sys}
    install -m 0755 "$busybox" "$work/root/bin/busybox"
    ln -s busybox "$work/root/bin/sh"
    cat > "$work/root/sbin/init" <<'INIT'
#!/bin/sh
printf 'J81_ROOTFS_BOOT_OK\n'
/bin/busybox poweroff -f
INIT
    chmod 0755 "$work/root/sbin/init"
    truncate -s 32M "$disk"
    mkfs.ext4 -q -F -d "$work/root" "$disk"
fi

root_uuid=$(blkid -p -s UUID -o value "$disk")
test -n "$root_uuid"
# Put another valid ext4 volume first so selecting the first disk cannot pass.
truncate -s 16M "$work/decoy.ext4"
mkfs.ext4 -q -F "$work/decoy.ext4"

if ! timeout 180 qemu-system-aarch64 \
    -machine virt -cpu cortex-a57 -m 768 -nographic -no-reboot -snapshot \
    -kernel "$1" -initrd "$work/initramfs.cpio.gz" \
    -append "console=ttyAMA0 j81.root=UUID=$root_uuid panic=1" \
    -drive "if=none,file=$work/decoy.ext4,format=raw,id=decoy" \
    -device virtio-blk-pci,drive=decoy,addr=0x4 \
    -drive "if=none,file=$disk,format=raw,id=root" \
    -device virtio-blk-pci,drive=root,addr=0x5 -device virtio-rng-device >"$work/serial.log" 2>&1; then
    cat "$work/serial.log"
    exit 1
fi

for signature in 'J81_SWITCH_ROOT /dev/vdb' "$marker"; do
    if ! tr -d '\r' < "$work/serial.log" | grep -Fx "$signature"; then
        cat "$work/serial.log"
        exit 1
    fi
done
