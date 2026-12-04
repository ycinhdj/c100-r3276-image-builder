# Installing on eMMC

The microSD image runs the system from the card; it cannot be written to eMMC.
To install Jetson Linux R32.7.6 on the C100's eMMC, use the **eMMC flash kit**:
NVIDIA's mass-flash package for the C100's module, with the C100 U-Boot and
boot data already built in. It gives the same result as upstream
[c100-bootupd](https://github.com/LetsOKdo/c100-bootupd)'s `make flash`
followed by `make flash-data`, without the BSP setup or the serial-console
step.

> **Destructive operation:** all existing eMMC partitions, users, applications
> and data are replaced. Back up first.

> **Not tested on hardware.** Recovery-mode pin details come from the Jetson
> Nano B01 developer kit guides linked below, not from a C100.

NVIDIA SDK Manager is not supported for the C100: it would install the stock
U-Boot, which cannot read the C100's microSD slot and lacks the memory fix.

## What you need

- An x86-64 Linux computer with `sudo` and about 15 GB free (Ubuntu 18.04–22.04
  recommended). Use a native install or a VM with USB passthrough: WSL and
  containers usually cannot keep the recovery USB device attached.
- A micro-USB **data** cable and a jumper wire.
- For the first-boot setup: an HDMI display and keyboard, or a 3.3 V
  USB-serial adapter on the debug UART
  ([JetsonHacks: serial console](https://jetsonhacks.com/2019/04/19/jetson-nano-serial-console/);
  115200 baud, do not connect the adapter's power pin).

## 1. Get the kit

Download `c100-emmc-flash-kit-r32.7.6.tar.xz` from the
[latest release](https://github.com/ycinhdj/c100-r3276-image-builder/releases/latest)
(and `SHA256SUMS` to check it), then extract it:

```bash
sha256sum -c SHA256SUMS --ignore-missing
tar xf c100-emmc-flash-kit-r32.7.6.tar.xz
cd c100-emmc-flash-kit-r32.7.6
```

Or build it yourself on an x86-64 Ubuntu host (see
[Requirements](../README.md#requirements)); the kit is written to `output/`:

```bash
git clone https://github.com/ycinhdj/c100-r3276-image-builder.git
cd c100-r3276-image-builder
bash ./build.sh --accept-nvidia-license --install-deps --clean
```

## 2. Enter USB recovery mode

1. Power the C100 off.
2. Short the **FC REC** pin to **GND** with the jumper. The C100 follows the
   Jetson Nano B01 layout (see
   [Talos: Jetson Nano recovery mode](https://www.talos.dev/v1.8/talos-guides/install/single-board-computers/jetson_nano/#flashing-the-firmware-to-on-board-spi-flash)).
3. Connect the micro-USB port to the computer and power the board on.
4. Check that the NVIDIA recovery device is visible:

   ```bash
   lsusb -d 0955:7f21
   ```

5. Remove the jumper. The pin is only read at power-on; left in place, it would
   send the board back to recovery mode when it restarts after flashing.

## 3. Flash

```bash
sudo ./flash-c100.sh
```

The script checks the kit's files, finds the board, asks you to type `yes`,
then runs NVIDIA's flasher (`mfi_jetson-nano-emmc/nvaflash.sh`) and saves a
log next to itself. Do not disconnect power or USB until it reports
completion. The board then restarts.

## 4. First boot

The board boots the new system from eMMC. Remove any microSD card with a system
on it first (the card boots before eMMC; see [BOOT-ORDER.md](BOOT-ORDER.md)).
Ubuntu's first-time setup starts: language, keyboard, time zone, user account
and password, on HDMI with a keyboard or on the serial console when no display
is connected.

Then install the JetPack components if you need them:

```bash
sudo apt update
sudo apt install nvidia-jetpack
```

## Other ways

- **Your own BSP or root filesystem, or only the bootloader:** use the
  `c100-boot-files-r32.7.6.tar.gz` release asset; its README has the
  `flash.sh` steps and the bootloader-only update.
- **Upstream's workflow:** `bash ./build.sh --accept-nvidia-license --prepare-only`
  leaves a ready c100-bootupd tree in
  `~/.cache/c100-r3276-image-builder/src/c100-bootupd`, where upstream's
  `make flash` and `make MNTDIR=… flash-data` work as documented in
  [c100-bootupd](https://github.com/LetsOKdo/c100-bootupd).

## How the kit is made

`lib/flashkit.sh`, after the microSD image:

1. NVIDIA's `flash.sh --no-flash jetson-nano-emmc mmcblk0p1` builds the system
   image with the patched U-Boot in the BSP. With no board attached, the board
   identity is given explicitly: `BOARDID=3448 BOARDSKU=0002 FAB=300`
   (P3448-0002 module; FAB 300 selects NVIDIA's `b00` device tree, the one the
   c100-bootupd overlays list for this module) and production fuses.
2. The C100 boot data is installed into that image, as `make flash-data` would
   on the flashed eMMC. (`flash.sh` rewrites `/etc/nv_boot_control.conf` on
   every run, so this cannot be done in the BSP's `rootfs/` beforehand.)
3. `nvmassflashgen.sh -r` signs everything and packages it, reusing that image.
