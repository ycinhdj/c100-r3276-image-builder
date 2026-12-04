# OKdo Nano C100 eMMC flash kit (Jetson Linux R32.7.6)

Installs Jetson Linux R32.7.6 (Ubuntu 18.04) with the C100 bootloader on the
C100's eMMC, from any x86-64 Linux computer. Nothing to download or build
besides this kit.

> **Erases the eMMC.** Back up anything you need first.
> **Not tested on hardware.** It is NVIDIA's mass-flash package (generated
> with `nvmassflashgen.sh`), with the same result as upstream c100-bootupd's
> `make flash` followed by `make flash-data`.

## You need

- An x86-64 Linux computer with `sudo` (Ubuntu 18.04–22.04 recommended; a
  native install or a VM with USB passthrough, not WSL), about 15 GB free.
- A micro-USB **data** cable and a jumper wire.

## Flash

1. **Extract the kit:**

   ```bash
   tar xf c100-emmc-flash-kit-r32.7.6.tar.xz
   cd c100-emmc-flash-kit-r32.7.6
   ```

2. **Put the C100 in recovery mode:** power it off, short the **FC REC** pin to
   **GND** with the jumper (same pins as the Jetson Nano B01 developer kit, see
   [this guide](https://www.talos.dev/v1.8/talos-guides/install/single-board-computers/jetson_nano/#flashing-the-firmware-to-on-board-spi-flash)),
   connect its micro-USB port to the computer and power it on. Check that it
   is detected, then **remove the jumper**:

   ```bash
   lsusb -d 0955:7f21
   ```

3. **Flash:**

   ```bash
   sudo ./flash-c100.sh
   ```

   It checks the kit, finds the board, asks for confirmation and flashes it.
   Keep power and USB connected until it reports completion. A log is saved
   next to the script.

4. **First boot:** the board restarts from eMMC. Remove any microSD card that
   holds a system (microSD boots first), then complete the Ubuntu setup on an
   HDMI display with a keyboard, or on the serial console.

JetPack components (CUDA, cuDNN, TensorRT) are not preinstalled; add them with
`sudo apt update && sudo apt install nvidia-jetpack`.

## Contents

```text
flash-c100.sh            flashes one C100 (wraps NVIDIA's nvaflash.sh)
mfi_jetson-nano-emmc/    NVIDIA mass-flash package: signed bootloader, the
                         C100 U-Boot, partition layout, system.img and the
                         flashing tools (nvmflash.sh flashes several boards)
README.md                this file
BUILD-INFO               versions, commits and board identity used
SHA256SUMS               checksums of every file
NVIDIA-Tegra-Software-License-Agreement.txt
```

The system image is NVIDIA's R32.7.6 sample root filesystem with the PCN211181
overlay, plus the C100 boot data (`/etc/nv_boot_control.conf`,
`/etc/systemd/system/nv_boot_control.service`, two device-tree overlays in
`/boot` and `/u-boot-preboot.scr`). It was generated for the P3448-0002 module
(`BOARDID=3448 BOARDSKU=0002 FAB=300`), which selects NVIDIA's `b00` device
tree.

## Licenses

NVIDIA software in this kit is under the NVIDIA Tegra Software License
Agreement (`NVIDIA-Tegra-Software-License-Agreement.txt`); NVIDIA binaries are
unmodified. U-Boot is GPL-2.0-or-later: its source is the
`c100-u-boot-source-*.tar.xz` file on the same release. The C100 boot data
comes from [c100-bootupd](https://github.com/LetsOKdo/c100-bootupd)
(GPL-3.0-or-later). Built by
[c100-r3276-image-builder](https://github.com/ycinhdj/c100-r3276-image-builder).
