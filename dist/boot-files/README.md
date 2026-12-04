# OKdo Nano C100 boot files (Jetson Linux R32.7.6)

The C100 bootloader pieces on their own, for people who flash with their own
NVIDIA R32.7.6 BSP (a custom root filesystem, for example) or who only want to
update the bootloader. To simply install the system on eMMC, use the
`c100-emmc-flash-kit-*.tar.xz` from the same release instead.

> **Not tested on hardware.** The steps follow upstream
> [c100-bootupd](https://github.com/LetsOKdo/c100-bootupd)'s `make flash`,
> `make flash-u-boot` and `make flash-data`. Flashing erases the eMMC: back up
> first.

## Contents

```text
u-boot/      patched U-Boot, for Linux_for_Tegra/bootloader/t210ref/p3450-0000/
lnx/         boot.img.encrypt: the signed LNX partition image (U-Boot)
rootfs/      C100 boot data, at its paths on the eMMC APP partition:
             /boot/*.dtbo, /u-boot-preboot.scr, /etc/nv_boot_control.conf,
             /etc/systemd/system/nv_boot_control.service
c100-bootupd_*_all.deb   upstream's updater package, for a running board
install.sh   helper: verify, bsp, data
BUILD-INFO   versions and commits; SHA256SUMS: checksums of every file
```

Check the bundle first: `./install.sh verify`.

## Flash with your own BSP

On an x86-64 Ubuntu host (a native install or a VM with USB passthrough):

1. **Prepare NVIDIA's R32.7.6 BSP** with the PCN211181 overlay, following
   NVIDIA's order (overlay after `apply_binaries.sh`). By downloading these you
   accept NVIDIA's license:

   ```bash
   l4t=https://developer.nvidia.com/downloads/embedded/l4t
   wget -O Jetson-210_Linux_R32.7.6_aarch64.tbz2 $l4t/r32_release_v7.6/t210/jetson-210_linux_r32.7.6_aarch64.tbz2
   wget -O Tegra_Linux_Sample-Root-Filesystem_R32.7.6_aarch64.tbz2 $l4t/r32_release_v7.6/t210/tegra_linux_sample-root-filesystem_r32.7.6_aarch64.tbz2
   wget https://developer.nvidia.com/downloads/embedded/L4T/r32_Release_v7.5/overlay_32.7.5_PCN211181.tbz2
   tar xf Jetson-210_Linux_R32.7.6_aarch64.tbz2
   sudo tar xpf Tegra_Linux_Sample-Root-Filesystem_R32.7.6_aarch64.tbz2 -C Linux_for_Tegra/rootfs
   (cd Linux_for_Tegra && sudo ./apply_binaries.sh)
   sudo tar xpf overlay_32.7.5_PCN211181.tbz2 Linux_for_Tegra
   ```

2. **Install the C100 U-Boot into the BSP** (the originals are kept as
   `*.orig`):

   ```bash
   ./install.sh bsp Linux_for_Tegra
   ```

3. **Recovery mode:** power off, short FC REC to GND, connect micro-USB, power
   on, check `lsusb -d 0955:7f21`, remove the jumper.

4. **Flash:** `cd Linux_for_Tegra && sudo ./flash.sh jetson-nano-emmc mmcblk0p1`

5. **Install the C100 boot data.** On the serial console (115200 baud), stop
   the U-Boot countdown when the board restarts and run `ums 0 0`. On the host,
   mount the eMMC `APP` partition (find it with `lsblk`) and copy the data:

   ```bash
   sudo mkdir -p /mnt/c100-emmc
   sudo mount /dev/sdX1 /mnt/c100-emmc
   ./install.sh data /mnt/c100-emmc
   sudo umount /mnt/c100-emmc
   ```

   Press `Ctrl+C` in the console to stop `ums`, then `reset`.

## Bootloader only

To keep an existing R32.7.x eMMC system and replace only U-Boot: do steps 1–3,
then flash just the LNX partition and do step 5:

```bash
cd Linux_for_Tegra && sudo ./flash.sh -k LNX jetson-nano-emmc mmcblk0p1
```

Or, on the running board, install the package:
`sudo apt install ./c100-bootupd_*_all.deb`. Its service immediately writes
`lnx/boot.img.encrypt` to the LNX partitions and the C100 boot files to the APP
partition, then **powers the board off**.

## Licenses

U-Boot is GPL-2.0-or-later; its source is the `c100-u-boot-source-*.tar.xz`
file on the same release. The boot data and the package come from c100-bootupd
(GPL-3.0-or-later); `install.sh` from the builder (MIT). `lnx/boot.img.encrypt`
is produced with NVIDIA's flash tools; the NVIDIA Tegra Software License
Agreement (`NVIDIA-Tegra-Software-License-Agreement.txt`) covers any NVIDIA
content in it.
