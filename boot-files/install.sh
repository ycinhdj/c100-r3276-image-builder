#!/usr/bin/env bash
# Installs the OKdo Nano C100 boot files from this bundle.
#   install.sh verify              check the bundle against SHA256SUMS
#   install.sh bsp  <L4T dir>      put the patched U-Boot into a Linux_for_Tegra tree
#   install.sh data <mount point>  copy the C100 boot data onto a mounted APP partition
set -Eeuo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
UBOOT_FILES=(u-boot u-boot.bin u-boot.dtb u-boot-dtb.bin)
UBOOT_SUBDIR="bootloader/t210ref/p3450-0000"

die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
info() { printf '%s\n' "$*"; }

usage() {
    cat <<USAGE
Usage:
  $0 verify
      Check every file in the bundle against SHA256SUMS.

  $0 bsp <Linux_for_Tegra>
      Replace the stock U-Boot in an R32.7.6 Linux_for_Tegra tree with the
      patched C100 build (the originals are kept as *.orig). Then flash with
      NVIDIA's flash.sh, e.g.: sudo ./flash.sh jetson-nano-emmc mmcblk0p1

  $0 data <mount point>
      Copy the C100 device-tree overlays, U-Boot preboot script and
      nv_boot_control files onto a mounted eMMC APP partition (after flash.sh,
      exposed with "ums 0 0" from U-Boot).

See README.md for the full procedure.
USAGE
}

# Run a command with sudo only when the target is not writable by this user.
as_owner() {
    local target="$1"
    shift
    if [[ -w "$target" ]]; then
        "$@"
    else
        sudo "$@"
    fi
}

cmd_verify() {
    (cd "$HERE" && sha256sum --quiet --strict -c SHA256SUMS) || die "Bundle checksum mismatch."
    info "Bundle OK: every file matches SHA256SUMS."
}

l4t_release() {
    local file="$1"
    [[ -f "$file" ]] || return 1
    sed -n 's/^# R\([0-9]*\) (release), REVISION: \([0-9.]*\),.*/R\1.\2/p' "$file" | head -n1
}

cmd_bsp() {
    local l4t="${1:-}" dest release file
    [[ -n "$l4t" ]] || die "Give the path of the Linux_for_Tegra directory."
    l4t="$(cd -- "$l4t" && pwd)" || die "No such directory: $1"
    dest="$l4t/$UBOOT_SUBDIR"
    [[ -f "$l4t/flash.sh" && -d "$dest" ]] || \
        die "$l4t is not a Jetson Nano (T210) Linux_for_Tegra directory (no flash.sh or $UBOOT_SUBDIR)."

    release="$(l4t_release "$l4t/rootfs/etc/nv_tegra_release" || true)"
    if [[ -z "$release" ]]; then
        warn "rootfs/etc/nv_tegra_release is missing: run 'sudo ./apply_binaries.sh' in $l4t before flashing."
    elif [[ "$release" != R32.7.6 ]]; then
        die "This bundle is for R32.7.6, but $l4t is $release."
    fi

    cmd_verify
    for file in "${UBOOT_FILES[@]}"; do
        if [[ -f "$dest/$file" && ! -e "$dest/$file.orig" ]]; then
            as_owner "$dest" cp -p "$dest/$file" "$dest/$file.orig"
        fi
        as_owner "$dest" install -m 0644 "$HERE/u-boot/$file" "$dest/$file"
    done
    info "Patched C100 U-Boot installed in $dest."
    info "Next: cd $l4t && sudo ./flash.sh jetson-nano-emmc mmcblk0p1"
}

cmd_data() {
    local root="${1:-}" file
    [[ -n "$root" ]] || die "Give the mount point of the eMMC APP partition."
    [[ -d "$root" ]] || die "No such directory: $root"
    root="$(cd -- "$root" && pwd)"
    [[ "$root" != / ]] || die "Refusing to write to /. Mount the eMMC APP partition and pass its mount point."
    [[ -d "$root/etc/systemd/system" && -d "$root/boot" && -f "$root/etc/nv_tegra_release" ]] || \
        die "$root does not look like a Jetson Linux root filesystem (APP partition)."

    cmd_verify
    while IFS= read -r -d '' file; do
        file="${file#"$HERE/rootfs/"}"
        as_owner "$root" install -D -m 0644 "$HERE/rootfs/$file" "$root/$file"
        info "  /$file"
    done < <(find "$HERE/rootfs" -type f -print0 | sort -z)
    sync
    info "C100 boot data installed in $root."
}

case "${1:-}" in
    verify) cmd_verify ;;
    bsp) shift; cmd_bsp "$@" ;;
    data) shift; cmd_data "$@" ;;
    -h|--help|help|"") usage ;;
    *) usage >&2; exit 2 ;;
esac
