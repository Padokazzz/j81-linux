# J81 Linux

An open-source project for native ARM64 Linux on the iPad Air 2 Wi-Fi (A1566, iPad5,3, board J81, Apple A8X/T7001). The long-term goal is a development workstation and local application server that starts from the power button with no host computer attached.

## Status

This repository starts with a build for upstream Linux v6.18 and the J81 device tree. Hardware boot and peripheral support have yet to be validated for this build. The independent [Orchard port](https://orchardlinux.org/devices/ipad-air-2-wi-fi/) documents native Linux on J81 with a computer required to start Linux again. Autonomous cold boot remains an open milestone. See the [J81 native boot investigation](docs/NATIVE_BOOT.md) for the firmware dependency and the limits of the CI tests.

## Build

### Build on GitHub Actions

Open [J81 kernel compilation](https://github.com/Padokazzz/j81-linux/actions/workflows/kernel.yml) and select a successful run. Download the `j81-linux-v6.18` artifact. Each bundle contains `Image`, `t7001-j81.dtb`, `kernel.config`, `build-info.txt` and `SHA256SUMS`. The workflow checks the upstream commit and verifies that the DTB lists the J81 board and T7001 SoC. It records the compiler version and project commit so builds can be compared.

Verify the extracted files with `shasum -a 256 -c SHA256SUMS` on macOS or `sha256sum -c SHA256SUMS` on Linux. This verifies the bundle. A hardware boot test also needs an initramfs and a supported kernel-launch path for the iPad.

### Build on Linux

On Debian or Ubuntu Linux, install the build tools:

```sh
sudo apt-get install build-essential git gcc-aarch64-linux-gnu bc bison flex libssl-dev libelf-dev dwarves
git clone --depth 1 --branch v6.18 https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git linux-source
./scripts/build-kernel.sh linux-source
```

The script writes the ARM64 kernel and `t7001-j81.dtb` under `build/j81`. GitHub Actions uses the same script on Ubuntu. This is a compilation workflow. It has no device installation step.

## RAM diagnostics

The [J81 RAM initramfs workflow](https://github.com/Padokazzz/j81-linux/actions/workflows/initramfs.yml) builds `initramfs.cpio.gz` on an ARM64 Linux runner and checks that two archive builds match. The bundle includes a checksum manifest and the corresponding BusyBox source package.

On a supported kernel-launch path, supply the J81 kernel, its device tree and the initramfs. The `/init` script prints the kernel version and device-tree identity, lists input, network and storage devices, and opens an interactive console. Capture the output through `J81_RAM_READY` plus the result of running `uname -a` at the prompt. The startup script mounts virtual filesystems in RAM. With `j81.root=UUID=<ext4-filesystem-uuid>` (preferred for persistent storage) or `j81.root=/dev/<block-device>`, it instead attempts a handoff to an ext4 filesystem containing an executable `/sbin/init`. It mounts that target read-only for the handoff. Omit the argument for RAM diagnostics. The ARM64 QEMU CI job exercises the handoff with a disposable ext4 volume.

To build locally on Linux with `binutils`, `cpio`, `fakeroot` and `gzip` installed, run `./scripts/build-initramfs.sh /path/to/static-arm64-busybox build/initramfs.cpio.gz`. CI checks the archive. Boot on physical J81 hardware requires a separate test.

## Milestones

The [engineering roadmap](docs/ROADMAP.md) defines the branch sequence, merge criteria and hardware acceptance tests.

- Compile the J81 kernel and device tree in CI.
- Build a minimal initramfs with a project-owned init and capture the first hardware boot log.
- Verify storage, touch, Wi-Fi and persistent development tools on J81.
- Serve an application from J81 and verify it from another device on the local network.
- Verify autonomous cold boot with the iPad fully powered off and its cable disconnected.

For hardware reports, include the board, kernel revision, configuration and the relevant logs. The [Hoolock project](https://github.com/HoolockLinux) documents existing driver support for Apple A-series hardware.

Project source and configuration are distributed under [GPL-2.0-only](LICENSE). Linux is downloaded separately from its upstream repository.

## Alpine system image

The [J81 system userspace workflow](https://github.com/Padokazzz/j81-linux/actions/workflows/system-image.yml) builds an ARM64 Alpine 3.23 root filesystem. It includes OpenRC, development tools, a labwc desktop preset with software rendering, a touch launcher and on-screen keyboard, Bluetooth tools, Wi-Fi configuration and key-only SSH for user `j81`.

The artifact contains a root filesystem archive, a package manifest and checksums. It requires a kernel and a compatible root filesystem handoff. CI verifies the software configuration inside a Linux container. It cannot establish J81 display, touch, radios, USB host, performance or boot behavior.

Before use, provision the `j81` account locally with a unique password for console login and install an operator public key at `/home/j81/.ssh/authorized_keys` (owned by `j81`, directory mode 0700, file mode 0600). Keep SSH host keys unique per installation. Provide a private `wpa_supplicant.conf` and enable the actual Wi-Fi interface in `/etc/network/interfaces`. From a local console, start the graphical session as `j81` with `j81-session`. The demo server is opt-in through OpenRC with `rc-service j81-demo start`.

### Prepare an ext4 file offline

On Linux, install `fakeroot` and `e2fsprogs`, then run:

```sh
./scripts/build-rootfs-image.sh j81-rootfs.tar.gz j81-root.ext4 ./provisioning
```

The optional provisioning directory accepts `authorized_keys`, `console-password.sha512` (one SHA-512 crypt hash for user `j81`) and `wpa_supplicant.conf` (for `wlan0`). Keep this directory and the resulting personal image private. An image without these inputs has no preset login credentials or Wi-Fi network. The script creates a new regular file and does not write to a device. The CI test builds and checks a disposable ext4 image using fixture credentials. Public artifacts contain the unprovisioned root filesystem archive.

### Optional browser

Install Firefox ESR after configuring networking and starting the graphical session:

```sh
doas apk add firefox-esr ca-certificates
j81-browser https://example.org
```

The base root filesystem keeps the browser optional to limit its size. The launcher enables native Wayland when launched in the desktop session. The ARM64 CI installs Firefox in a disposable container, opens the project's HTTP demo and verifies the rendered PNG. Interactive site compatibility, video playback and performance remain unverified on J81.
