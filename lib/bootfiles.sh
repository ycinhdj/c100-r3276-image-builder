#!/usr/bin/env bash
# The C100 boot files bundle: patched U-Boot, the signed LNX image, the C100
# boot data and the c100-bootupd package, for use with a stock NVIDIA BSP.
# Also the corresponding U-Boot source.

BOOT_FILES_UBOOT=(u-boot u-boot.bin u-boot.dtb u-boot-dtb.bin)

# Where `make replace-u-boot` puts the patched U-Boot in the BSP. The copies in
# u-boot/ do not survive: debuild's clean step runs upstream's `make distclean`.
bsp_u_boot_dir() {
    printf '%s\n' "$REPO_DIR/Linux_for_Tegra/bootloader/t210ref/p3450-0000"
}

# Fail unless the BSP holds the C100 build, not NVIDIA's stock U-Boot.
check_bsp_u_boot() {
    local dir file
    dir="$(bsp_u_boot_dir)"
    for file in "${BOOT_FILES_UBOOT[@]}"; do
        [[ -s "$dir/$file" ]] || die "Missing U-Boot file: $dir/$file"
    done
    if ! grep -aq 'u-boot-preboot.scr' "$dir/u-boot.bin" || ! grep -aq 'OKdo Nano C100' "$dir/u-boot.dtb"; then
        die "The U-Boot in $dir is not the patched C100 build."
    fi
}

# The C100 boot data, as upstream's `make flash-data` installs it on the eMMC
# APP partition: "path in the root filesystem:file in c100-bootupd/data".
C100_BOOT_DATA=(
    "etc/nv_boot_control.conf:nv_boot_control.conf"
    "etc/systemd/system/nv_boot_control.service:nv_boot_control.service"
    "boot/tegra210-p3448-common-sdmmc3.dtbo:tegra210-p3448-common-sdmmc3.dtbo"
    "boot/tegra210-porg-p3448-emc-a00.dtbo:tegra210-porg-p3448-emc-a00.dtbo"
    "u-boot-preboot.scr:u-boot-preboot.scr"
)

# Copy the C100 boot data into a root filesystem tree ($1), with an optional
# command prefix ($2..., e.g. sudo) for trees this user cannot write.
install_c100_boot_data() {
    local root="$1" entry target file
    shift
    for entry in "${C100_BOOT_DATA[@]}"; do
        target="${entry%%:*}"
        file="${entry#*:}"
        [[ -s "$REPO_DIR/data/$file" ]] || die "Missing C100 boot data: $REPO_DIR/data/$file"
        "$@" install -D -m 0644 "$REPO_DIR/data/$file" "$root/$target"
    done
}

create_u_boot_source_archive() {
    local stage="$1" root="$1/$UBOOT_SOURCE_NAME"
    mkdir -p "$root/patches"

    git -C "$REPO_DIR/u-boot" cat-file -e "$UBOOT_BASE_COMMIT^{commit}" 2>/dev/null || \
        die "U-Boot base commit $UBOOT_BASE_COMMIT is not in $REPO_DIR/u-boot."
    git -C "$REPO_DIR/u-boot" archive --format=tar --prefix=u-boot/ "$UBOOT_BASE_COMMIT" | tar -x -C "$root"
    cp "$REPO_DIR"/patches/*.patch "$root/patches/"

    cat > "$root/BUILD.md" <<SOURCE
# C100 U-Boot source

Corresponding source for the U-Boot in the $BOOT_FILES_NAME and
$FLASH_KIT_NAME archives (GPL-2.0-or-later, see \`u-boot/Licenses/\`).

- \`u-boot/\`: NVIDIA's L4T U-Boot at \`$UBOOT_BASE_COMMIT\`
  (git://nv-tegra.nvidia.com/3rdparty/u-boot.git, tag \`tegra-l4t-r32.7.6_good\`).
- \`patches/\`: the C100 patches from c100-bootupd \`$C100_BOOTUPD_COMMIT\`
  (https://github.com/LetsOKdo/c100-bootupd).

Build on Ubuntu with \`gcc-aarch64-linux-gnu\`, \`bison\`, \`flex\`, \`bc\`,
\`python3\` and \`device-tree-compiler\`:

\`\`\`bash
cd u-boot
for p in ../patches/*.patch; do patch -p1 < "\$p"; done
make ARCH=arm CROSS_COMPILE=aarch64-linux-gnu- p3450-0000_defconfig
make ARCH=arm CROSS_COMPILE=aarch64-linux-gnu- -j"\$(nproc)"
\`\`\`
SOURCE

    reproducible_tar -C "$stage" -cf - "$UBOOT_SOURCE_NAME" | xz -T0 -9 > "$OUTPUT_DIR/$UBOOT_SOURCE_NAME.tar.xz"
}

create_boot_files() {
    local stage bundle file signed="$REPO_DIR/Linux_for_Tegra/bootloader/signed/boot.img.encrypt"
    check_bsp_u_boot
    [[ -s "$signed" ]] || die "Missing signed LNX image: $signed"

    log "Packaging the C100 boot files"
    stage="$WORK_DIR/boot-files"
    rm -rf -- "$stage"
    bundle="$stage/$BOOT_FILES_NAME"
    mkdir -p "$bundle/u-boot" "$bundle/lnx"

    for file in "${BOOT_FILES_UBOOT[@]}"; do
        install -m 0644 "$(bsp_u_boot_dir)/$file" "$bundle/u-boot/$file"
    done
    install -m 0644 "$signed" "$bundle/lnx/boot.img.encrypt"
    install_c100_boot_data "$bundle/rootfs"
    install -m 0644 "$DEB_FILE" "$bundle/"
    install -m 0755 "$PROJECT_ROOT/dist/boot-files/install.sh" "$bundle/install.sh"
    install -m 0644 "$PROJECT_ROOT/dist/boot-files/README.md" "$bundle/README.md"
    install -m 0644 "$DOWNLOAD_DIR/$NVIDIA_LICENSE_NAME" "$bundle/"
    cat > "$bundle/BUILD-INFO" <<INFO
JETSON_LINUX=$JETSON_LINUX_RELEASE
C100_BOOTUPD=$C100_BOOTUPD_VERSION ($C100_BOOTUPD_COMMIT)
UBOOT_BASE_COMMIT=$UBOOT_BASE_COMMIT
UBOOT_DEFCONFIG=p3450-0000_defconfig
BUILDER=$PROJECT_NAME $PROJECT_VERSION ($(builder_commit))
INFO
    write_tree_checksums "$bundle"

    reproducible_tar -C "$stage" -cf - "$BOOT_FILES_NAME" | gzip -n -9 > "$OUTPUT_DIR/$BOOT_FILES_NAME.tar.gz"
    create_u_boot_source_archive "$stage"
    rm -rf -- "$stage"
    ok "Boot files: $OUTPUT_DIR/$BOOT_FILES_NAME.tar.gz"
}
