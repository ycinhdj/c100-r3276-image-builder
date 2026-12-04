# OKdo Nano C100 boot files (Jetson Linux R32.7.6)

Prebuilt C100 bootloader files, for flashing a C100 with NVIDIA's own
`flash.sh` without building anything. Built by
[c100-r3276-image-builder](https://github.com/ycinhdj/c100-r3276-image-builder)
from [c100-bootupd](https://github.com/LetsOKdo/c100-bootupd); `BUILD-INFO`
lists the exact versions and commits.

> **Not tested on hardware.** The procedure follows the upstream c100-bootupd
> `make flash` / `make flash-data` targets. Flashing eMMC erases it: back up
> first. Only for the OKdo Nano C100 / Jetson Nano (T210).

## Contents

```text
u-boot/      patched U-Boot (u-boot, u-boot.bin, u-boot.dtb, u-boot-dtb.bin)
             for Linux_for_Tegra/bootloader/t210ref/p3450-0000/
lnx/         boot.img.encrypt: the signed LNX partition image (U-Boot), as
             written by the c100-bootupd updater
rootfs/      C100 boot data, at the paths it takes on the eMMC APP partition:
             /boot/*.dtbo, /u-boot-preboot.scr, /etc/nv_boot_control.conf,
             /etc/systemd/system/nv_boot_control.service
install.sh   helper: verify, bsp, data
BUILD-INFO   versions and commits the files were built from
SHA256SUMS   checksums of every file above
```

Check the bundle first:

```bash
./install.sh verify
```

## Full eMMC install

Needs an x86-64 Ubuntu host (20.04 recommended; a native install or a VM with
USB passthrough, not WSL), a micro-USB data cable, a jumper wire and a 3.3 V
USB-serial adapter.

1. **Prepare NVIDIA's R32.7.6 BSP.** Download NVIDIA's T210 driver package,
   sample root filesystem and the PCN211181 overlay (listed on
   <https://developer.nvidia.com/embedded/linux-tegra-r3276>; by using them
   you accept NVIDIA's license), then extract them in one directory:

   ```bash
   l4t=https://developer.nvidia.com/downloads/embedded/l4t
   wget $l4t/r32_release_v7.6/t210/jetson-210_linux_r32.7.6_aarch64.tbz2 -O Jetson-210_Linux_R32.7.6_aarch64.tbz2
   wget $l4t/r32_release_v7.6/t210/tegra_linux_sample-root-filesystem_r32.7.6_aarch64.tbz2 -O Tegra_Linux_Sample-Root-Filesystem_R32.7.6_aarch64.tbz2
   wget https://developer.nvidia.com/downloads/embedded/L4T/r32_Release_v7.5/overlay_32.7.5_PCN211181.tbz2
   tar xf Jetson-210_Linux_R32.7.6_aarch64.tbz2
   sudo tar xpf Tegra_Linux_Sample-Root-Filesystem_R32.7.6_aarch64.tbz2 -C Linux_for_Tegra/rootfs
   sudo tar xf overlay_32.7.5_PCN211181.tbz2
   (cd Linux_for_Tegra && sudo ./apply_binaries.sh)
   ```

2. **Install the C100 U-Boot into the BSP:**

   ```bash
   ./install.sh bsp /path/to/Linux_for_Tegra
   ```

3. **Put the board in recovery mode:** power off, short FC REC to GND, connect
   micro-USB to the host, power on, and check `lsusb -d 0955:7f21` lists the
   NVIDIA device. Remove the jumper.

4. **Flash:**

   ```bash
   cd /path/to/Linux_for_Tegra
   sudo ./flash.sh jetson-nano-emmc mmcblk0p1
   ```

5. **Install the C100 boot data.** On the serial console (115200 baud), stop
   the U-Boot countdown when the board restarts and run `ums 0 0`. On the host,
   mount the eMMC `APP` partition (find it with `lsblk`) and copy the data:

   ```bash
   sudo mkdir -p /mnt/c100-emmc
   sudo mount /dev/sdX1 /mnt/c100-emmc
   ./install.sh data /mnt/c100-emmc
   sudo umount /mnt/c100-emmc
   ```

   Press `Ctrl+C` in the console to stop `ums`, then `reset`. The board boots
   the new system and starts the Ubuntu setup.

## Bootloader only

To keep an existing R32.7.x eMMC system and replace only U-Boot, do steps 1–3,
then flash just the LNX partition (upstream's `make flash-u-boot`) and do
step 5:

```bash
sudo ./flash.sh -k LNX jetson-nano-emmc mmcblk0p1
```

From a running board instead, install the `c100-bootupd_*_all.deb` from the
same release (`sudo apt install ./c100-bootupd_*_all.deb`): its service writes
`lnx/boot.img.encrypt` to the LNX partitions and the boot data to the APP
partition, then powers the board off.

## Licenses

U-Boot is GPL-2.0-or-later; its corresponding source is the
`c100-u-boot-source-*.tar.xz` file on the same release. The boot data and
`install.sh` come from c100-bootupd (GPL-3.0-or-later) and the builder (MIT).
`lnx/boot.img.encrypt` is produced with NVIDIA's flash tools; the NVIDIA Tegra
Software License Agreement (`NVIDIA-Tegra-Software-License-Agreement.txt`, also
attached to the release) covers any NVIDIA content in it.
