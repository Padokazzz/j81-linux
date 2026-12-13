# Native boot on the A1566

Target: iPad Air 2 Wi-Fi, iPad5,3, J81, Apple A8X/T7001.

## Current finding

Native execution and autonomous startup are separate milestones. Orchard documents a native installation for J81 and a USB-connected computer to start Linux again. Its documented host can run Linux or macOS. iPad NixOS likewise reports native execution with a host required on every power cycle. We found no documented host-free cold boot for this model in these projects. A report for another board does not establish J81 support.

- [Orchard J81 restart procedure](https://orchardlinux.org/devices/ipad-air-2-wi-fi/)
- [iPad NixOS J81 status](https://github.com/mattonik/ipad-nixos)
- [Apple iPad boot process](https://support.apple.com/en-ie/guide/security/secb3000f149/web)

The missing component is a supported startup path on J81 that the device's firmware can enter from power-on and that hands control to Linux using locally available data. Apple's immutable Boot ROM starts a signature-verified chain. Changing a DTB, keeping a root filesystem on internal storage, or passing an initramfs test cannot establish a path through that earlier stage.

## Kernel handoff contract

The kernel pipeline validates the generated ARM64 Image header, little-endian 4 KiB page encoding, declared effective image size, and a parseable DTB with the ordered J81/T7001 identifiers. A separate CI job exercises failure cases and the valid fixture. The existing QEMU tests verify the next stage, from Linux entry through the initramfs into Alpine on ext4 on a virtual ARM64 board.

The Linux boot protocol also requires a correctly placed Image, a DTB address in x0, suitable CPU and memory state, and valid runtime memory and initrd information from the launching environment. Static checks leave these runtime properties unverified. The DTB checked by this pipeline is the J81 base tree. The QEMU boot uses a virtual board and its own tree.

- [Linux ARM64 boot protocol](https://www.kernel.org/doc/html/v6.18/arch/arm64/booting.html)
- [Linux device-tree usage](https://www.kernel.org/doc/html/v6.18/devicetree/usage-model.html)

## Release criteria

- Identify a supported J81 startup path that does not require an external host or a prior iPadOS session.
- Establish persistent access to the boot payload and root filesystem with recovery available.
- Establish the ARM64 handoff and retain boot logs showing the model, kernel revision, and userspace startup.
- A future hardware release must demonstrate a cold start from power-off with Lightning disconnected. This development cycle defers physical testing and leaves the autonomous-boot milestone open.
