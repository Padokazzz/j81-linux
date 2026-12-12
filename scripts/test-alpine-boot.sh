#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
if [[ $# -ne 1 ]]; then
    printf 'Usage: %s /path/to/arm64/Image\n' "$0" >&2
    exit 2
fi

project_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
container=''
cleanup() {
    if [[ -n "$container" ]]; then
        docker rm -f "$container" >/dev/null
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT
docker build --pull --platform linux/arm64 -t j81-boot-ci "$project_root/image"
container=$(docker create -v "$project_root/image/tests/alpine-boot-probe.sh:/tmp/boot-probe.sh:ro" \
    j81-boot-ci sh -ec '
    cp /tmp/boot-probe.sh /j81-ci-probe.sh
    printf "\n::once:/bin/sh /j81-ci-probe.sh\n" >> /etc/inittab
')
docker start --attach "$container"
docker export "$container" | gzip -n > "$work/alpine-ci.tar.gz"
"$project_root/scripts/build-rootfs-image.sh" "$work/alpine-ci.tar.gz" "$work/alpine-ci.ext4"
"$project_root/scripts/test-root-handoff.sh" "$1" "$work/alpine-ci.ext4"
