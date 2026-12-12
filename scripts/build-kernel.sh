#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail

project_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if [[ $# -ne 1 ]]; then
    printf 'Usage: %s /path/to/linux-source\n' "$0" >&2
    exit 2
fi
if [[ $(uname -s) != Linux ]]; then
    printf 'Run this build on Linux or via GitHub Actions.\n' >&2
    exit 2
fi

kernel_source=$(cd -- "$1" && pwd)
output="$project_root/build/j81"
board_dts=arch/arm64/boot/dts/apple/t7001-j81.dts
if [[ ! -f "$kernel_source/$board_dts" ]]; then
    printf 'Missing J81 device tree: %s\n' "$board_dts" >&2
    exit 2
fi

cross_prefix=${CROSS_COMPILE-aarch64-linux-gnu-}
command -v "${cross_prefix}gcc" >/dev/null
mkdir -p "$output"
make_args=(-C "$kernel_source" "O=$output" ARCH=arm64 "CROSS_COMPILE=$cross_prefix")
make "${make_args[@]}" defconfig
"$kernel_source/scripts/kconfig/merge_config.sh" -m -O "$output" \
    "$output/.config" "$project_root/configs/j81.fragment"
make "${make_args[@]}" olddefconfig

while IFS= read -r setting; do
    if ! grep -Fxq "$setting" "$output/.config"; then
        printf 'Required kernel setting is missing: %s\n' "$setting" >&2
        exit 1
    fi
done < "$project_root/configs/j81.fragment"

make "${make_args[@]}" -j"${JOBS:-$(nproc)}" Image apple/t7001-j81.dtb
printf 'Artifacts:\n  %s\n  %s\n' \
    "$output/arch/arm64/boot/Image" \
    "$output/arch/arm64/boot/dts/apple/t7001-j81.dtb"
