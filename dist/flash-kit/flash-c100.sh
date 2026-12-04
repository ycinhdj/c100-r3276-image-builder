#!/usr/bin/env bash
# Flash an OKdo Nano C100's eMMC with this kit. The board must be connected
# over micro-USB and in USB recovery mode. See README.md.
#
#   sudo ./flash-c100.sh [--yes] [--no-verify]
set -Eeuo pipefail

KIT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MFI="$KIT/mfi_jetson-nano-emmc"
ASSUME_YES=0
VERIFY=1

die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

for arg in "$@"; do
    case "$arg" in
        --yes|-y) ASSUME_YES=1 ;;
        --no-verify) VERIFY=0 ;;
        -h|--help) sed -n '2,5p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) die "Unknown option: $arg (see --help)" ;;
    esac
done

if ((EUID != 0)); then
    exec sudo -- bash "$KIT/flash-c100.sh" "$@"
fi

[[ "$(uname -s)" == Linux && "$(uname -m)" == x86_64 ]] || \
    die "Run this on an x86-64 Linux host: NVIDIA's flashing tools are x86-64 Linux programs."
[[ -x "$MFI/nvaflash.sh" ]] || die "Incomplete kit: $MFI/nvaflash.sh is missing."

if ((VERIFY)); then
    printf 'Checking the kit files (about a minute)...\n'
    (cd "$KIT" && sha256sum --quiet --strict -c SHA256SUMS) || \
        die "The kit is damaged or incomplete. Download and extract it again."
fi

# Jetson Nano (T210) in USB recovery mode: NVIDIA 0955:7f21.
devices=()
for dir in /sys/bus/usb/devices/*; do
    [[ -f "$dir/idVendor" && -f "$dir/idProduct" && -f "$dir/busnum" && -f "$dir/devpath" ]] || continue
    [[ "$(cat "$dir/idVendor")" == 0955 && "$(cat "$dir/idProduct")" == 7f21 ]] || continue
    devices+=("$(cat "$dir/busnum")-$(cat "$dir/devpath")")
done

if ((${#devices[@]} == 0)); then
    die "No C100 in recovery mode was found (USB ID 0955:7f21).
  1. Power the board off and short FC REC to GND with a jumper.
  2. Connect its micro-USB port to this computer and power it on.
  3. Check with: lsusb -d 0955:7f21
  4. Remove the jumper and run this script again.
In a VM, pass the NVIDIA USB device through to it first."
fi
((${#devices[@]} == 1)) || die "Found ${#devices[@]} boards in recovery mode (${devices[*]}). Connect only one."

cat <<NOTICE

Found the C100 in recovery mode at USB ${devices[0]}.
This ERASES the board's eMMC and installs Jetson Linux R32.7.6 with the C100
bootloader. Keep power and USB connected until it finishes; this takes a while.
NOTICE
if ((ASSUME_YES == 0)); then
    read -r -p "Type 'yes' to flash: " answer
    [[ "$answer" == yes ]] || die "Cancelled."
fi

log="$KIT/flash-$(date +%Y%m%d-%H%M%S).log"
cd "$MFI"
# As NVIDIA's nvmflash.sh does: stale partition tables are rebuilt during flashing.
rm -f mbr_* gpt_*
set +e
./nvaflash.sh "${devices[0]}" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
set -e
((status == 0)) || die "Flashing failed (exit $status). Log: $log"

cat <<DONE

Flashing complete. Log: $log
The board restarts from eMMC. Remove any microSD card that holds a system (the
microSD boots first), then finish the Ubuntu setup on an HDMI display with a
keyboard, or on the serial console.
DONE
