#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
umask 077

if [[ $# -lt 2 || $# -gt 3 ]]; then
    printf 'Usage: %s j81-rootfs.tar.gz output.ext4 [provisioning-directory]\n' "$0" >&2
    exit 2
fi

archive=$(realpath -- "$1")
output=$2
provision=''
if [[ $# -eq 3 ]]; then
    provision=$(realpath -- "$3")
    [[ -d $provision ]] || { printf 'Provisioning directory does not exist.\n' >&2; exit 2; }
fi

mkdir -p -- "$(dirname -- "$output")"
work=$(mktemp -d "$(dirname -- "$output")/.j81-rootfs.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/root"

fakeroot bash -euo pipefail -c '
    archive=$1
    work=$2
    provision=$3
    root="$work/root"
    tar --extract --gzip --numeric-owner --same-permissions --file "$archive" --directory "$root"
    rm -f -- "$root/.dockerenv" "$root/run/.containerenv"
    test -x "$root/sbin/init"
    id_pair=$(awk -F: '\''$1=="j81" {print $3 ":" $4}'\'' "$root/etc/passwd")
    test -n "$id_pair"

    if [[ -n $provision && -f "$provision/authorized_keys" ]]; then
        install -d -m 0700 "$root/home/j81/.ssh"
        install -m 0600 "$provision/authorized_keys" "$root/home/j81/.ssh/authorized_keys"
        chown -R "$id_pair" "$root/home/j81/.ssh"
    fi
    if [[ -n $provision && -f "$provision/console-password.sha512" ]]; then
        password_hash=$(< "$provision/console-password.sha512")
        if [[ ! $password_hash =~ ^\$6\$[^:[:space:]]+\$[^:[:space:]]+$ ]]; then
            printf "Expected a single SHA-512 crypt password hash.\n" >&2
            exit 2
        fi
        shadow="$root/etc/shadow"
        J81_PASSWORD_HASH=$password_hash awk -F: '\''
            BEGIN {OFS=FS}
            $1=="j81" {$2=ENVIRON["J81_PASSWORD_HASH"]; found=1}
            {print}
            END {if (!found) exit 1}
        '\'' "$shadow" > "$work/shadow"
        cat "$work/shadow" > "$shadow"
        rm "$work/shadow"
    fi
    if [[ -n $provision && -f "$provision/wpa_supplicant.conf" ]]; then
        install -d -m 0755 "$root/etc/wpa_supplicant"
        install -m 0600 "$provision/wpa_supplicant.conf" "$root/etc/wpa_supplicant/wpa_supplicant.conf"
        printf "\nauto wlan0\n" >> "$root/etc/network/interfaces"
    fi

    size_mib=$(du -sm "$root" | cut -f1)
    truncate -s "$((size_mib * 2 + 128))M" "$work/root.ext4"
    mkfs.ext4 -q -F -L j81-root -d "$root" "$work/root.ext4"
' bash "$archive" "$work" "$provision"

ln -T -- "$work/root.ext4" "$output"
printf 'Wrote %s\n' "$output"
