# Full eMMC reinstall

The generated microSD image (including the one on the Releases page) does not
reinstall the eMMC operating system, and it cannot be written to eMMC directly.
It boots a fresh system from microSD and updates only the C100
bootloader-related content stored in eMMC.

Use the procedure below only when the goal is to erase and replace the complete
eMMC installation. It is NVIDIA's standard `flash.sh` installation for an eMMC
Jetson Nano, with the C100 patched U-Boot and one extra C100 step at the end.

> **Destructive operation:** all existing eMMC partitions, users, applications,
> and data will be replaced. Create a backup first.

> **Not tested on hardware.** The steps follow the upstream
> [c100-bootupd](https://github.com/LetsOKdo/c100-bootupd) instructions.

## Without building

Each [release](https://github.com/ycinhdj/c100-r3276-image-builder/releases)
has `c100-boot-files-r32.7.6.tar.gz`, built by GitHub Actions together with the
image. It holds the patched U-Boot and the C100 boot data, so steps 1 and 2
below can be replaced by NVIDIA's stock BSP setup plus one command:

```bash
tar xzf c100-boot-files-r32.7.6.tar.gz && cd c100-boot-files-r32.7.6
./install.sh verify
./install.sh bsp /path/to/Linux_for_Tegra
```

Then flash with `sudo ./flash.sh jetson-nano-emmc mmcblk0p1` from
`Linux_for_Tegra` (step 4), and in step 5 use
`./install.sh data /mnt/c100-emmc` instead of `make flash-data`. The bundle's
`README.md` has the whole procedure, including the BSP download.

## What you need

- An x86-64 Ubuntu host (20.04 recommended) with at least 50 GB free on a
  Linux filesystem and `sudo` access. See [Requirements](../README.md#requirements).
  Use a native Ubuntu install or a VM with USB passthrough: WSL and containers
  usually cannot keep the recovery USB device attached while `flash.sh` runs.
- A USB data cable from the host to the C100's micro-USB port.
- A 3.3 V USB-to-serial adapter for the debug UART (needed in step 5).
- A jumper wire for Force Recovery Mode.

NVIDIA SDK Manager is not supported for the C100: it would install the stock
U-Boot, which cannot read the C100 microSD slot and lacks the memory fix.

## 1. Get the builder

```bash
git clone https://github.com/ycinhdj/c100-r3276-image-builder.git
cd c100-r3276-image-builder
```

## 2. Prepare the flash workspace

```bash
bash ./build.sh --accept-nvidia-license --install-deps --clean --prepare-only
```

This downloads NVIDIA's R32.7.6 BSP and sample root filesystem, extracts them
and runs NVIDIA's `apply_binaries.sh` (through upstream `init-jetpack`), then
builds the patched U-Boot and C100 boot data. The prepared upstream tree is
stored by default at:

```text
~/.cache/c100-r3276-image-builder/src/c100-bootupd
```

## 3. Connect the serial console

The C100 follows the Jetson Nano Developer Kit (B01) layout for the debug UART
and the recovery pins. Wire the USB-serial adapter as described in
[JetsonHacks: Jetson Nano serial console](https://jetsonhacks.com/2019/04/19/jetson-nano-serial-console/)
(TX to RX, RX to TX, GND to GND; do not connect the adapter's power pin), and
open it on the host at 115200 baud, for example:

```bash
sudo screen /dev/ttyUSB0 115200
```

## 4. Enter USB recovery mode and flash

1. Power the C100 off.
2. Short the **FC REC** pin to **GND** with the jumper (see
   [Talos: Jetson Nano recovery mode](https://www.talos.dev/v1.8/talos-guides/install/single-board-computers/jetson_nano/#flashing-the-firmware-to-on-board-spi-flash)).
3. Connect the micro-USB port to the host and power the board on.
4. Check that the NVIDIA recovery device is visible:

   ```bash
   lsusb -d 0955:7f21
   ```

   Do not continue until it is listed in the Ubuntu environment that will run
   the flash. Then remove the jumper: the recovery pin is only read at power-on,
   and leaving it in place would send the board back to recovery mode when it
   restarts after flashing.

5. Flash:

   ```bash
   cd ~/.cache/c100-r3276-image-builder/src/c100-bootupd
   make flash
   ```

`make flash` replaces U-Boot with the patched C100 build and runs NVIDIA's
`sudo ./flash.sh jetson-nano-emmc mmcblk0p1`, recreating the eMMC partition
layout and installing the R32.7.6 bootloader and root filesystem. Do not
disconnect power or USB while flashing. When it finishes, the board restarts.

## 5. Install the C100 boot data

Watch the serial console while the board restarts and press a key (or
`Ctrl+C`) during the U-Boot countdown. At the U-Boot prompt, expose eMMC to the
host as a USB mass-storage device:

```text
ums 0 0
```

On the host, find the eMMC with `lsblk` (a new disk of about 16 GB; its first
partition is `APP`) and mount that partition. Replace `/dev/sdX1` with the
device you found:

```bash
sudo mkdir -p /mnt/c100-emmc
sudo mount /dev/sdX1 /mnt/c100-emmc

cd ~/.cache/c100-r3276-image-builder/src/c100-bootupd
make MNTDIR=/mnt/c100-emmc flash-data

sync
sudo umount /mnt/c100-emmc
```

`flash-data` copies the C100 device-tree overlays, the U-Boot preboot script and
the `nv_boot_control` configuration onto the eMMC system.

In the serial console, press `Ctrl+C` to stop `ums`, then restart the board:

```text
reset
```

## 6. First boot

The board boots the new R32.7.6 installation from eMMC (remove any microSD card
with a system on it first; see [BOOT-ORDER.md](BOOT-ORDER.md)). Ubuntu's
first-time setup starts: language, keyboard, time zone, user account and
password. It runs on an HDMI display with a keyboard, or on the serial console
when no display is connected.

After setup, install the JetPack components if you need them:

```bash
sudo apt update
sudo apt install nvidia-jetpack
```

The same patched bootloader also supports the C100 microSD interface.
