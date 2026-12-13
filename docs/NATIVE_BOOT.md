# Native boot on the A1566

Target: iPad Air 2 Wi-Fi, iPad5,3, J81, Apple A8X/T7001.

## Current finding

Native execution and autonomous startup are separate milestones. Orchard documents a native installation for J81 and a USB-connected computer to start Linux again. Its documented host can run Linux or macOS. iPad NixOS likewise reports native execution with a host required on every power cycle. We found no documented host-free cold boot for this model in these projects. A report for another board does not establish J81 support.

- [Orchard J81 restart procedure](https://orchardlinux.org/devices/ipad-air-2-wi-fi/)
- [iPad NixOS J81 status](https://github.com/mattonik/ipad-nixos)
- [Apple iPad boot process](https://support.apple.com/en-ie/guide/security/secb3000f149/web)

The missing component is a supported startup path on J81 that the device's firmware can enter from power-on and that hands control to Linux using locally available data. Apple's immutable Boot ROM starts a signature-verified chain. Changing a DTB, keeping a root filesystem on internal storage, or passing an initramfs test cannot establish a path through that earlier stage.

## Cold-boot paths reviewed

Review date: 2026-12-13. The target is a stock A1566 starting from a fully powered-off state with Lightning disconnected and without an iPadOS session.

| Route | Where execution begins | What the evidence establishes |
| --- | --- | --- |
| Stock A1566 | Boot ROM verifies the LLB, which verifies iBoot | Apple documents signature checks through the operating system. Its iPad boot documentation gives no owner-controlled policy for authorizing a third-party loader. |
| Orchard on J81 | A host starts the community loader; installed data can live on the iPad | The board-specific guide still calls for reconnecting the iPad to a computer for startup. The ability to read boot entries locally applies after the loader is running. |
| Cascadia on the first-generation iPad mini | An application starts Linux after iOS is already running | The report concerns a different device and an already running OS. |
| Apple silicon Mac policy | A Mac owner can set an OS boot policy with LocalPolicy | Apple documents this for Macs with Apple silicon. The A1566 documentation describes the signed iPad chain above. |

Sources: [Apple iPad boot chain](https://support.apple.com/en-za/guide/security-pdf/secb3000f149/web), [Orchard J81](https://orchardlinux.org/devices/ipad-air-2-wi-fi/), [Orchard boot architecture](https://github.com/OrchardLinux/orchard), [Cascadia status](https://ipadlinux.org/), [Apple silicon Mac boot policy](https://support.apple.com/en-in/guide/security/secac71d5623/web).

The missing evidence is a J81-specific way for the reset path to authorize and enter a local loader. CI can validate that loader's documented inputs and outputs once an authorized entry point exists. The current CI uses an ARM64 virtual board whose startup path is provided by QEMU, so it cannot reproduce the A8X Boot ROM's trust decision.

## Kernel handoff contract

The kernel pipeline validates the generated ARM64 Image header, little-endian 4 KiB page encoding, declared effective image size, and a parseable DTB with the ordered J81/T7001 identifiers. A separate CI job exercises failure cases and the valid fixture. The existing QEMU tests verify the next stage, from Linux entry through the initramfs into Alpine on ext4 on a virtual ARM64 board.

The Linux boot protocol also requires a correctly placed Image, a DTB address in x0, suitable CPU and memory state, and valid runtime memory and initrd information from the launching environment. Static checks leave these runtime properties unverified. The DTB checked by this pipeline is the J81 base tree. The QEMU boot uses a virtual board and its own tree.

- [Linux ARM64 boot protocol](https://www.kernel.org/doc/html/v6.18/arch/arm64/booting.html)
- [Linux device-tree usage](https://www.kernel.org/doc/html/v6.18/devicetree/usage-model.html)

## Internal storage and cold boot

The [Orchard compatibility table](https://github.com/OrchardLinux/orchard/blob/main/docs/compatibility.md) lists the J81 as installable. Its board-specific documentation still requires an external host to start it again. The [Cascadia report for the first-generation iPad mini](https://ipadlinux.org/) describes launching Linux from an app after iOS starts, on a different SoC. It does not establish a cold-boot path for the A1566.

Once Linux and the initramfs are already running, `j81.root=UUID=<ext4-filesystem-uuid>` can locate the intended Linux volume even if its block-device name changes. The initramfs only attempts the explicitly selected root and retains RAM diagnostics when the device cannot be found. The QEMU test presents two ext4 disks and requires the second disk's UUID to reach userspace. This exercises volume selection after kernel entry. The firmware still needs a separate way to locate and start the kernel and initramfs from power-off.

## Release criteria

- Identify a supported J81 startup path that does not require an external host or a prior iPadOS session.
- Establish persistent access to the boot payload and root filesystem with recovery available.
- Establish the ARM64 handoff and retain boot logs showing the model, kernel revision, and userspace startup.
- A future hardware release must demonstrate a cold start from power-off with Lightning disconnected. This development cycle defers physical testing and leaves the autonomous-boot milestone open.

## Pre-kernel interface for a future loader

The firmware verification stage and the Linux handoff use different interfaces. Orchard describes next-stage loading from a local boot partition in its general architecture. That still follows a host-provided first stage, and the J81 instructions require the host again after a shutdown. We found no documented stock firmware interface for appointing a third-party boot stage on A1566.

- [Orchard architecture](https://github.com/OrchardLinux/orchard)
- [J81 startup procedure](https://orchardlinux.org/devices/ipad-air-2-wi-fi/)
- [Apple platform security](https://support.apple.com/en-ie/guide/security/secb3000f149/web)

Given proposed addresses from a loader, `verify-j81-boot.py Image board.dtb --layout IMAGE_ADDR DTB_ADDR INITRD_ADDR --initramfs initramfs.cpio.gz` checks alignment, range overlap and the shared Image/initramfs window from the ARM64 boot protocol. Addresses accept decimal or hexadecimal. The CI fixtures use synthetic addresses. Device RAM and memory reservations, CPU state, and the live DTB remain separate inputs that a real loader must establish. This tool checks an address plan on a workstation. It does not produce firmware or write to hardware.

## First stage on the A8X

Apple documents an additional Low-Level Bootloader (LLB) on A9 and earlier devices. On this generation, the reset path starts in the immutable Boot ROM, which verifies the LLB. The LLB then verifies iBoot, and iBoot verifies the Apple kernel. A boot partition accessible to a community loader is a later-stage capability. It does not give the stock first stage a way to authorize that loader. We found no documented A1566 firmware interface to select or authorize a third-party first stage from internal storage. Orchard continues to document a host-assisted restart specifically for J81.

- [Apple's documentation of the Boot ROM, LLB and iBoot](https://support.apple.com/en-za/guide/security-pdf/secb3000f149/web)
- [Orchard's J81 restart procedure](https://orchardlinux.org/devices/ipad-air-2-wi-fi/)

For an already prepared handoff, supply the loader's output DTB to the existing layout check and add `--runtime-dtb`. This verifies that the `/chosen/linux,initrd-start` and `/chosen/linux,initrd-end` addresses match the placement and exact size of the initramfs. The end address is exclusive. CI covers a two-cell address above 4 GiB, a mismatched end, and a missing `/chosen`. The stock boot chain and the initial execution of a community loader remain outside the test.

- [Linux kernel parsing of the runtime DTB](https://github.com/torvalds/linux/blob/v6.18/drivers/of/fdt.c)
