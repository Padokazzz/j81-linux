# J81 Linux engineering roadmap

Target hardware: iPad Air 2 Wi-Fi, A1566, iPad5,3, J81, Apple A8X/T7001, 128 GB test unit. The release goal is native ARM64 Linux that cold-boots into a usable touchscreen desktop without a host, accepts mouse and keyboard, provides SSH on the local network, and supports development and local application hosting.

## Integration rules

- Start each branch from the latest merged `main`. The branch names below are ordered by dependency. The USB and Bluetooth branches can proceed independently after the basic desktop.
- Open one PR per branch. Record the purpose, source revisions, build commands, test results and known gaps. Merge software changes after their automated checks pass. Physical tests are deferred. The hardware checks in the table describe how to validate a future hardware release and do not block software merges.
- Keep build CI and hardware acceptance distinct. Successful compilation does not establish that the artifact boots. Record hardware status as **unverified**, **passed** or **failed**, with the board, revision and evidence.
- Store source, configuration and reproducible recipes in Git. Keep device-specific data, Apple firmware, private keys and raw logs with identifiers out of the repository. Consumers generate their own SSH host keys and supply any required firmware through documented paths.
- Keep a known-good build available and retain a verified backup before any test that changes internal storage. Early hardware work uses a RAM-resident system. Defer internal installation until storage and recovery checks pass.

## Branch plan

| Branch | Deliverable | Acceptance checks |
| --- | --- | --- |
| `codex/01-kernel-baseline` | Resolve the first Linux v6.18 build. Pin the source commit, record compiler and config, and publish the kernel, DTB and SHA-256 manifest as CI artifacts. Retain a separate upstream baseline if a hardware-tested community tree is needed. | Clean CI build publishes all expected artifacts. DTB identifies `apple,j81` and `apple,t7001`. A second clean build records the same source and configuration. Compare hashes before claiming bit-for-bit reproducibility. |
| `codex/02-initramfs` | Build an ARM64 BusyBox initramfs with a project-owned `/init`, proc, sysfs and devtmpfs mounts, a console and a script that reports hardware probes. Keep the root filesystem RAM-resident. | CI inspects the archive, validates a static ARM64 BusyBox and confirms `/init` is executable. On a supported kernel-launch path, capture the banner, DT model, kernel revision and an interactive shell on the J81. |
| `codex/03-board-support` | Compare the upstream baseline with a pinned J81-tested kernel. Add the smallest required configuration and board patches. Inventory display and backlight, touch, Wi-Fi, Bluetooth, USB roles, battery and internal storage. Record required firmware and origin. | Kernel probes are recorded on the J81 with a table of confirmed and missing capabilities. Display draws a test pattern and physical touch produces raw input events. Internal storage, if visible, is inspected read-only. |
| `codex/04-linux-rootfs` | Build a pinned Alpine ARM64 root filesystem with OpenRC, package management, a regular user, a console and tools for logs. Include `git`, a compiler, a text editor and Python in a documented development profile. | Boot to a regular-user shell, install a package, compile and run a small C program, and build and run a sample Python app. Record package versions and image size. |
| `codex/05-wifi-ssh` | Bring up Wi-Fi with a local provisioning flow, DHCP and OpenSSH as an OpenRC service. Generate host keys per installation. Import an operator public key and use key-based access with root login disabled. Document local recovery when Wi-Fi is unavailable. | Connect to a WPA2 test network, obtain an address, log in over SSH from a second device, copy a file over SFTP, and reconnect after a network interruption. Verify the service remains usable when the graphical session exits. |
| `codex/06-touch-desktop` | Prototype Wayland with a small compositor, initially labwc if the J81 display path supports it, libinput and CPU rendering via Pixman. Provide a touch launcher, terminal, file manager, on-screen keyboard and rotation handling. Keep console recovery available. | From the touch screen alone, launch and close apps, scroll a list, enter text and switch between windows. Check touch coordinates after each supported rotation. Record frame pacing, input latency and memory on hardware before selecting the desktop stack. |
| `codex/07-bluetooth-input` | Add BlueZ and a pairing UI or local command flow for Bluetooth HID. Document pairing, battery and reconnection behavior. | Pair a mouse and a keyboard, use both at once, verify layout and scrolling, and verify reconnection after disconnect, reboot and, once supported, suspend/resume. |
| `codex/08-usb-input` | Verify Lightning USB host mode with the intended adapter and power arrangement. Enable standard USB HID and document tested adapters, hub and charging combinations. | Plug and unplug a mouse and keyboard with the system running. Test both through a hub and record whether the tested setup can charge simultaneously. Mark USB support partial if any combination fails. |
| `codex/09-power-performance` | Integrate brightness, battery indication and idle behavior. Measure stability and tune redraw, scale and service footprint. Compare compositor candidates on the same kernel and workload if the first option misses the targets. | Run the performance protocol below and document repeatable results. Exercise sleep/wake and verify touch, Wi-Fi and input recovery. Record battery drain and thermal behavior. |
| `codex/10-apps-browser` | Package a local HTTP service as an OpenRC service under an unprivileged user. Evaluate a maintained ARM64 browser on-device with software rendering and publish the results. | Install a package, clone or copy a project, edit and run it on the iPad, and load the hosted app from another machine on Wi-Fi. On-device browser tests record interactive pages, memory, stability and unsupported workloads. |
| `codex/11-storage-recovery` | Define the internal storage layout, safe update and rollback format, image manifest and recovery procedure. Preserve the test device's data until backups and recovery have been verified and any disk-changing test is explicitly authorized. | Demonstrate read/write persistence on the approved test layout and recover to a known-good state after a failed update. Verify settings, paired peripherals and SSH identity persist. |
| `codex/12-autonomous-boot` | Validate a supported path to select Linux as the default cold-boot target and document recovery. Boot-chain feasibility is tracked from day one, independently from desktop work. | With the iPad fully off and disconnected, press the power button and reach Linux in three consecutive trials. Repeat after an update and confirm recovery remains available. This milestone is blocked until an autonomous path is established. |
| `codex/13-release-candidate` | Build and publish a versioned image and checksums with install and recovery documentation, a hardware compatibility matrix and a record of known limitations. | Re-run the end-to-end acceptance suite on the physical A1566. Label development builds according to their verified boot mode. Claim a complete release only once the cold-boot requirement passes. |

## Desktop performance protocol

Use the same kernel, root filesystem, display settings and power state for each candidate. Record display resolution and scale. Capture idle memory once the desktop has settled, latency between a tap and the first visible response, and frame intervals during a repeatable scrolling test. Measure three runs and report the median and worst result. Record peak memory during the browser and development workload, plus any OOM or compositor restart.

Initial targets for testing, subject to hardware measurement: at least 30 rendered frames per second during continuous launcher scrolling, tap response within 120 ms at the 95th percentile over 50 taps, and at least 750 MiB `MemAvailable` with the desktop idle. Keep a shell and SSH session responsive during a 30-minute workload with a local app server. If the display driver cannot support the selected compositor or the targets fail, test another lightweight desktop path before making benchmark claims.

## Physical release test

1. Cold-boot three times without a cable or a second computer.
2. Join Wi-Fi using touch and the on-screen keyboard. Open a terminal, change brightness, rotate and return to the launcher.
3. Pair a Bluetooth keyboard and mouse, verify reconnection, and test the documented wired set if supported.
4. Connect by SSH and SFTP from a second device. Suspend and resume, then verify touch, network and authenticated SSH again.
5. Create or clone a project, edit and run it on the iPad, serve it across the LAN and restart to check data persistence.
6. Verify an update and an intentional rollback using the documented recovery process.

## References and open dependencies

- [Linux v6.18 J81 device tree](https://github.com/torvalds/linux/blob/v6.18/arch/arm64/boot/dts/apple/t7001-j81.dts)
- [Hoolock A8/A8X support notes](https://github.com/HoolockLinux/docs/blob/master/features/A8.md)
- [J81 hardware experiments](https://github.com/mattonik/ipad-nixos)
- [Orchard J81 hardware status](https://orchardlinux.org/devices/ipad-air-2-wi-fi/) documents computer-assisted startup.
- [A8X GPU research](https://github.com/OrchardLinux/gpu) records ongoing GPU bring-up. Software rendering is the initial target.
- [labwc manual](https://man.archlinux.org/man/labwc.1.en) describes the candidate compositor.
