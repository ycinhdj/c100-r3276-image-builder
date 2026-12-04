#!/usr/bin/env bash
# The eMMC flash kit: NVIDIA's mass-flash package (nvmassflashgen.sh) for a
# C100, with the patched U-Boot and the C100 boot data already in the system
# image. Flashing needs only an x86-64 Linux host and USB recovery mode.

FLASH_KIT_MOUNT=""

cleanup_flash_kit_mount() {
    if [[ -n "$FLASH_KIT_MOUNT" ]]; then
        if mountpoint -q "$FLASH_KIT_MOUNT"; then
            sudo umount "$FLASH_KIT_MOUNT"
        fi
        rmdir "$FLASH_KIT_MOUNT" 2>/dev/null || true
        FLASH_KIT_MOUNT=""
    fi
}

flash_kit_env() {
    printf '%s\n' \
        "BOARDID=$FLASH_KIT_BOARDID" \
        "BOARDSKU=$FLASH_KIT_BOARDSKU" \
        "FAB=$FLASH_KIT_FAB" \
        "FUSELEVEL=$FLASH_KIT_FUSELEVEL"
}

create_flash_kit() {
    local l4t="$REPO_DIR/Linux_for_Tegra" bootloader mfi stage kit shim
    local -a board_env
    bootloader="$l4t/bootloader"
    mfi="$bootloader/mfi_$FLASH_KIT_BOARD"
    mapfile -t board_env < <(flash_kit_env)

    log "Building the eMMC flash kit"
    check_bsp_u_boot

    # 1. System image for the C100's eMMC, as `make flash` would write it.
    (cd "$l4t" && sudo env "${board_env[@]}" ./flash.sh --no-flash "$FLASH_KIT_BOARD" "$FLASH_KIT_ROOTDEV")
    [[ -s "$bootloader/system.img.raw" ]] || die "flash.sh did not produce bootloader/system.img.raw."

    # 2. Add the C100 boot data, as upstream's `make flash-data` does on the
    #    flashed eMMC. flash.sh rewrites nv_boot_control.conf on every run, so
    #    this has to happen on the finished image, not in rootfs/.
    FLASH_KIT_MOUNT="$(mktemp -d)"
    trap cleanup_flash_kit_mount EXIT
    sudo mount -o loop "$bootloader/system.img.raw" "$FLASH_KIT_MOUNT"
    install_c100_boot_data "$FLASH_KIT_MOUNT" sudo
    sync
    cleanup_flash_kit_mount
    trap - EXIT

    # 3. Sparse image again, with the same block size as flash.sh
    #    (BLBlockSize in jetson-nano-emmc.conf).
    (cd "$bootloader" && sudo ./mksparse -b 1048576 --fillpattern=0 system.img.raw system.img)

    # 4. NVIDIA's mass-flash package, reusing that system image (-r). Its own
    #    .tbz2 is not used; lbzip2 just makes producing it fast.
    shim="$(mktemp -d)"
    ln -s "$(command -v lbzip2)" "$shim/bzip2"
    sudo rm -rf -- "$mfi" "$l4t/mfi_$FLASH_KIT_BOARD.tbz2"
    (cd "$l4t" && sudo env PATH="$shim:$PATH" "${board_env[@]}" \
        ./nvmassflashgen.sh -r "$FLASH_KIT_BOARD" "$FLASH_KIT_ROOTDEV")
    rm -rf -- "$shim"
    sudo rm -f -- "$l4t/mfi_$FLASH_KIT_BOARD.tbz2"
    [[ -x "$mfi/nvaflash.sh" && -s "$mfi/system.img" ]] || die "nvmassflashgen.sh did not produce a complete $mfi."
    sudo cmp -s "$bootloader/system.img" "$mfi/system.img" || \
        die "The mass-flash package does not carry the C100 system image."

    # 5. The kit: NVIDIA's directory plus the C100 flashing script.
    stage="$WORK_DIR/flash-kit"
    sudo rm -rf -- "$stage"
    kit="$stage/$FLASH_KIT_NAME"
    mkdir -p "$kit"
    sudo mv "$mfi" "$kit/"
    sudo chown -R "$(id -u):$(id -g)" "$stage"
    rm -rf -- "$kit/mfi_$FLASH_KIT_BOARD"/mbr_* "$kit/mfi_$FLASH_KIT_BOARD"/gpt_*
    install -m 0755 "$PROJECT_ROOT/dist/flash-kit/flash-c100.sh" "$kit/flash-c100.sh"
    install -m 0644 "$PROJECT_ROOT/dist/flash-kit/README.md" "$kit/README.md"
    install -m 0644 "$DOWNLOAD_DIR/$NVIDIA_LICENSE_NAME" "$kit/"
    cat > "$kit/BUILD-INFO" <<INFO
JETSON_LINUX=$JETSON_LINUX_RELEASE
BOARD_CONFIG=$FLASH_KIT_BOARD $FLASH_KIT_ROOTDEV
BOARD=BOARDID=$FLASH_KIT_BOARDID BOARDSKU=$FLASH_KIT_BOARDSKU FAB=$FLASH_KIT_FAB FUSELEVEL=$FLASH_KIT_FUSELEVEL
C100_BOOTUPD=$C100_BOOTUPD_VERSION ($C100_BOOTUPD_COMMIT)
UBOOT_BASE_COMMIT=$UBOOT_BASE_COMMIT
BUILDER=$PROJECT_NAME $PROJECT_VERSION ($(builder_commit))
INFO
    write_tree_checksums "$kit"

    log "Compressing the eMMC flash kit"
    reproducible_tar -C "$stage" -cf - "$FLASH_KIT_NAME" | xz -T0 -6 > "$OUTPUT_DIR/$FLASH_KIT_NAME.tar.xz"
    rm -rf -- "$stage"
    ok "eMMC flash kit: $OUTPUT_DIR/$FLASH_KIT_NAME.tar.xz"
}
