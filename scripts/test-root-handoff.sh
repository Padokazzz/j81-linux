#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail

if [[ $# -ne 1 ]]; then
    printf 'Usage: %s /path/to/arm64/Image\n' "$0" >&2
    exit 2
fi

project_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
busybox=$(command -v busybox)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
"$project_root/scripts/build-initramfs.sh" "$busybox" "$work/initramfs.cpio.gz"
mkdir -p "$work/root"/{bin,dev,proc,sbin,sys}
install -m 0755 "$busybox" "$work/root/bin/busybox"
ln -s busybox "$work/root/bin/sh"
cat > "$work/root/sbin/init" <<'INIT'
#!/bin/sh
printf 'J81_ROOTFS_BOOT_OK\n'
/bin/busybox poweroff -f
INIT
chmod 0755 "$work/root/sbin/init"
truncate -s 32M "$work/root.ext4"
mkfs.ext4 -q -F -d "$work/root" "$work/root.ext4"

if ! timeout 120 qemu-system-aarch64 \
    -machine virt -cpu cortex-a57 -m 512 -nographic -no-reboot \
    -kernel "$1" -initrd "$work/initramfs.cpio.gz" \
    -append 'console=ttyAMA0 j81.root=/dev/vda panic=1' \
    -drive "if=none,file=$work/root.ext4,format=raw,id=root" \
    -device virtio-blk-device,drive=root >"$work/serial.log" 2>&1; then
    cat "$work/serial.log"
    exit 1
fi

for marker in 'J81_SWITCH_ROOT /dev/vda' J81_ROOTFS_BOOT_OK; do
    if ! grep -Fx "$marker" "$work/serial.log" && ! tr -d '\r' < "$work/serial.log" | grep -Fx "$marker"; then
        cat "$work/serial.log"
        exit 1
    fi
done
