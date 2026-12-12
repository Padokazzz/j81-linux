#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
set -eu
umask 077

mkdir -p /run/sshd
ssh-keygen -A
ssh-keygen -q -t ed25519 -N '' -f /tmp/j81-client
install -d -o j81 -g j81 -m 0700 /home/j81/.ssh
install -o j81 -g j81 -m 0600 /tmp/j81-client.pub /home/j81/.ssh/authorized_keys
printf 'j81:%s\n' "$(head -c 24 /dev/urandom | base64)" | chpasswd
printf '[127.0.0.1]:2222 %s\n' "$(ssh-keygen -y -f /etc/ssh/ssh_host_ed25519_key)" > /tmp/j81-known-hosts

/usr/sbin/sshd -D -e -p 2222 -o ListenAddress=127.0.0.1 &
sshd_pid=$!
trap 'kill "$sshd_pid" 2>/dev/null || true' EXIT

connected=false
for attempt in 1 2 3 4 5; do
    if ssh -p 2222 -i /tmp/j81-client -o BatchMode=yes -o ConnectTimeout=2 \
        -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/tmp/j81-known-hosts \
        j81@127.0.0.1 'test "$(id -un)" = j81 && printf "%s\n" J81_SSH_OK'; then
        connected=true
        break
    fi
    sleep 1
done
test "$connected" = true

install -d -o j81 -g j81 -m 0700 /tmp/j81-wayland
su -s /bin/sh j81 -c '
    XDG_RUNTIME_DIR=/tmp/j81-wayland
    WLR_BACKENDS=headless
    WLR_HEADLESS_OUTPUTS=1
    export XDG_RUNTIME_DIR WLR_BACKENDS WLR_HEADLESS_OUTPUTS
    exec j81-session
' > /tmp/j81-desktop.log 2>&1 &
wayland_pid=$!
trap 'kill "$wayland_pid" "$sshd_pid" 2>/dev/null || true' EXIT

for attempt in 1 2 3 4 5; do
    for socket in /tmp/j81-wayland/wayland-*; do
        if [ -S "$socket" ] && su -s /bin/sh j81 -c \
            "XDG_RUNTIME_DIR=/tmp/j81-wayland WAYLAND_DISPLAY=${socket##*/} wayland-info" > /tmp/j81-wayland-info; then
            grep -F wl_compositor /tmp/j81-wayland-info
            grep -F wl_output /tmp/j81-wayland-info
            printf '%s\n' J81_HEADLESS_WAYLAND_OK
            exit 0
        fi
    done
    sleep 1
done
cat /tmp/j81-desktop.log >&2
exit 1
