#!/usr/bin/env bash
# Packages the patched U-Boot and the C100 boot data as a standalone bundle,
# so a C100 can be flashed with NVIDIA's flash.sh without building anything.

BOOT_FILES_UBOOT=(u-boot u-boot.bin u-boot.dtb u-boot-dtb.bin)

# Path in the bundle's rootfs/ tree <- file name in the updater package.
BOOT_FILES_DATA=(
    "etc/nv_boot_control.conf:nv_boot_control.conf"
    "etc/systemd/system/nv_boot_control.service:nv_boot_control.service"
    "boot/tegra210-p3448-common-sdmmc3.dtbo:tegra210-p3448-common-sdmmc3.dtbo"
    "boot/tegra210-porg-p3448-emc-a00.dtbo:tegra210-porg-p3448-emc-a00.dtbo"
    "u-boot-preboot.scr:u-boot-preboot.scr"
)

# Deterministic tar flags, so the same inputs give the same archive.
reproducible_tar() {
    local epoch="${SOURCE_DATE_EPOCH:-$(git -C "$PROJECT_ROOT" log -1 --format=%ct 2>/dev/null || date +%s)}"
    tar --sort=name --mtime="@$epoch" --owner=0 --group=0 --numeric-owner --mode='u+rwX,go+rX,go-w' \
        --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime "$@"
}

write_boot_files_info() {
    local destination="$1"
    cat > "$destination" <<INFO
BUNDLE=$BOOT_FILES_NAME
JETSON_LINUX=$JETSON_LINUX_RELEASE
JETPACK=$JETPACK_RELEASE
BOARD_CONFIG=jetson-nano-emmc
C100_BOOTUPD=$C100_BOOTUPD_VERSION
C100_BOOTUPD_COMMIT=$C100_BOOTUPD_COMMIT
UBOOT_BASE_COMMIT=$UBOOT_BASE_COMMIT
UBOOT_DEFCONFIG=p3450-0000_defconfig
BUILDER_VERSION=$PROJECT_VERSION
BUILDER_COMMIT=$(git -C "$PROJECT_ROOT" rev-parse HEAD 2>/dev/null || printf 'unknown')
BUILD_TIME_UTC=$(utc_timestamp)
INFO
}

create_u_boot_source_archive() {
    local stage="$1" name="$UBOOT_SOURCE_NAME" root
    root="$stage/$name"
    mkdir -p "$root/patches"

    git -C "$REPO_DIR/u-boot" cat-file -e "$UBOOT_BASE_COMMIT^{commit}" 2>/dev/null || \
        die "U-Boot base commit $UBOOT_BASE_COMMIT is not in $REPO_DIR/u-boot."
    git -C "$REPO_DIR/u-boot" archive --format=tar --prefix=u-boot/ "$UBOOT_BASE_COMMIT" | \
        tar -x -C "$root"
    cp "$REPO_DIR"/patches/*.patch "$root/patches/"

    cat > "$root/BUILD.md" <<SOURCE
# C100 U-Boot source

Corresponding source for the U-Boot binaries in \`$BOOT_FILES_NAME.tar.gz\`
(GPL-2.0-or-later, see \`u-boot/Licenses/\`).

- \`u-boot/\`: NVIDIA's L4T U-Boot at \`$UBOOT_BASE_COMMIT\`
  (git://nv-tegra.nvidia.com/3rdparty/u-boot.git, tag \`tegra-l4t-r32.7.6_good\`).
- \`patches/\`: the C100 patches from c100-bootupd \`$C100_BOOTUPD_COMMIT\`
  (https://github.com/LetsOKdo/c100-bootupd).

Build on an Ubuntu host with \`gcc-aarch64-linux-gnu\`, \`bison\`, \`flex\`,
\`python3\` and \`device-tree-compiler\`:

\`\`\`bash
cd u-boot
for p in ../patches/*.patch; do patch -p1 < "\$p"; done
make ARCH=arm CROSS_COMPILE=aarch64-linux-gnu- p3450-0000_defconfig
make ARCH=arm CROSS_COMPILE=aarch64-linux-gnu- -j"\$(nproc)" all
\`\`\`
SOURCE

    reproducible_tar -C "$stage" -cf - "$name" | xz -T0 -9 > "$OUTPUT_DIR/$name.tar.xz"
}

create_boot_files() {
    local stage package_dir bundle entry target source file
    for file in "${BOOT_FILES_UBOOT[@]}"; do
        [[ -s "$REPO_DIR/u-boot/$file" ]] || die "Missing U-Boot output: $REPO_DIR/u-boot/$file"
    done

    log "Packaging the C100 boot files"
    stage="$(mktemp -d "$WORK_DIR/boot-files.XXXXXX")"
    package_dir="$stage/package"
    bundle="$stage/$BOOT_FILES_NAME"
    mkdir -p "$bundle/u-boot" "$bundle/lnx" "$bundle/rootfs"

    # Boot data and the signed LNX image come from the updater package, so the
    # bundle carries exactly what the microSD image installs.
    dpkg-deb -x "$DEB_FILE" "$package_dir"
    source="$package_dir/usr/share/c100-bootupd"

    for file in "${BOOT_FILES_UBOOT[@]}"; do
        install -m 0644 "$REPO_DIR/u-boot/$file" "$bundle/u-boot/$file"
    done
    install -m 0644 "$source/boot.img.encrypt" "$bundle/lnx/boot.img.encrypt"
    for entry in "${BOOT_FILES_DATA[@]}"; do
        target="${entry%%:*}"
        file="${entry#*:}"
        [[ -s "$source/$file" ]] || die "The updater package has no $file."
        install -D -m 0644 "$source/$file" "$bundle/rootfs/$target"
    done

    install -m 0755 "$PROJECT_ROOT/boot-files/install.sh" "$bundle/install.sh"
    install -m 0644 "$PROJECT_ROOT/boot-files/README.md" "$bundle/README.md"
    write_boot_files_info "$bundle/BUILD-INFO"
    if ! curl -fsSL --retry 3 "$NVIDIA_LICENSE_PAGE" -o "$bundle/NVIDIA-Tegra-Software-License-Agreement.txt"; then
        rm -f -- "$bundle/NVIDIA-Tegra-Software-License-Agreement.txt"
        warn "Could not fetch NVIDIA's license; the boot files bundle is built without it."
    fi
    (
        cd "$bundle" || exit 1
        find . -type f -printf '%P\n' | LC_ALL=C sort | xargs -d '\n' sha256sum > "$stage/SHA256SUMS"
    )
    mv -- "$stage/SHA256SUMS" "$bundle/SHA256SUMS"

    rm -f -- "$OUTPUT_DIR/$BOOT_FILES_NAME".tar.gz* "$OUTPUT_DIR/$UBOOT_SOURCE_NAME".tar.xz*
    reproducible_tar -C "$stage" -cf - "$BOOT_FILES_NAME" | gzip -n -9 > "$OUTPUT_DIR/$BOOT_FILES_NAME.tar.gz"
    create_u_boot_source_archive "$stage"

    UPDATER_DEB="$OUTPUT_DIR/$(basename -- "$DEB_FILE")"
    cp -f -- "$DEB_FILE" "$UPDATER_DEB"

    (
        cd "$OUTPUT_DIR" || exit 1
        for file in "$BOOT_FILES_NAME.tar.gz" "$UBOOT_SOURCE_NAME.tar.xz" "$(basename -- "$UPDATER_DEB")"; do
            sha256sum "$file" > "$file.sha256"
        done
    )
    rm -rf -- "$stage"

    BOOT_FILES_ARCHIVE="$OUTPUT_DIR/$BOOT_FILES_NAME.tar.gz"
    ok "Boot files: $BOOT_FILES_ARCHIVE"
}
