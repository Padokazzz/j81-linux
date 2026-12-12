#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
set -eu
trap 'poweroff -f' EXIT

grep -q '^ID=alpine$' /etc/os-release
test "$(rc-status -r)" = default
rc-service sshd status
rc-service j81-demo start
attempt=0
while [ "$attempt" -lt 45 ]; do
    attempt=$((attempt + 1))
    if wget -qO /tmp/j81-demo.html http://127.0.0.1:8080/; then
        break
    fi
    sleep 1
done
if ! grep -F '<h1>J81 Linux</h1>' /tmp/j81-demo.html; then
    ip address show lo
    ss -lnt
    ps -o pid,ppid,user,args
    cat /run/j81-demo.pid /var/log/j81-demo.log
    rc-service j81-demo status
    exit 1
fi
printf '\nJ81_ALPINE_BOOT_OK\n'
