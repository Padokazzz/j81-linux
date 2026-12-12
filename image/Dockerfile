FROM alpine:3.23

RUN apk add --no-cache openrc openssh eudev udev-init-scripts-openrc dbus seatd seatd-openrc bluez bluez-openrc wpa_supplicant \
    ifupdown-ng ifupdown-ng-wifi iproute2 labwc foot waybar wvkbd font-dejavu pcmanfm \
    git build-base nano python3 py3-pip doas

COPY overlay/ /

RUN set -ex; \
    for group in seat video input wheel; do grep -q "^$group:" /etc/group || addgroup -S "$group"; done; \
    adduser -D j81 && addgroup j81 seat && addgroup j81 video && addgroup j81 input && addgroup j81 wheel \
    && rc-update add udev sysinit && rc-update add udev-trigger sysinit \
    && rc-update add udev-settle sysinit && rc-update add udev-postmount default \
    && rc-update add devfs sysinit \
    && rc-update add procfs sysinit && rc-update add sysfs sysinit \
    && rc-update add root boot && rc-update add hostname boot && rc-update add bootmisc boot && rc-update add networking default \
    && rc-update add dbus default && rc-update add seatd default \
    && rc-update add bluetooth default && rc-update add sshd default \
    && ln -sf /proc/mounts /etc/mtab \
    && printf '%s\n' 'j81-linux' > /etc/hostname \
    && test -x /sbin/init \
    && grep -iq '^Include[[:space:]]\+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config \
    || exit 1
