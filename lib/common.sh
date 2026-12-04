#!/usr/bin/env bash

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m%s\033[0m\n' "$*"; }
warn() { printf '\n\033[1;33mWARNING: %s\033[0m\n' "$*" >&2; }
die()  { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

require_commands() {
    local command_name
    for command_name in "$@"; do
        command -v "$command_name" >/dev/null 2>&1 || \
            die "Missing command: $command_name. Install dependencies with --install-deps."
    done
}

need_option_value() {
    [[ $# -ge 2 && -n "$2" ]] || die "Missing value after $1"
}

safe_remove_tree() {
    local path resolved
    path="$1"
    resolved="$(readlink -m -- "$path")"
    case "$resolved" in
        /|/home|/root|"$HOME") die "Refusing to remove unsafe path: $resolved" ;;
    esac
    sudo rm -rf --one-file-system -- "$resolved"
}

write_state() {
    local destination="$1" value="$2" temporary
    mkdir -p "$(dirname -- "$destination")"
    temporary="$(mktemp "${destination}.XXXXXX")"
    printf '%s\n' "$value" > "$temporary"
    mv -f -- "$temporary" "$destination"
}

state_matches() {
    local path="$1" expected="$2"
    [[ -f "$path" ]] && [[ "$(cat -- "$path")" == "$expected" ]]
}

hash_stream() {
    sha256sum | awk '{print $1}'
}

utc_timestamp() {
    local epoch="${SOURCE_DATE_EPOCH:-}"
    if [[ -n "$epoch" ]]; then
        date -u -d "@$epoch" +'%Y-%m-%dT%H:%M:%SZ'
    else
        date -u +'%Y-%m-%dT%H:%M:%SZ'
    fi
}

# Deterministic tar: same inputs, same archive bytes.
reproducible_tar() {
    local epoch="${SOURCE_DATE_EPOCH:-$(git -C "$PROJECT_ROOT" log -1 --format=%ct 2>/dev/null || date +%s)}"
    tar --sort=name --mtime="@$epoch" --owner=0 --group=0 --numeric-owner \
        --mode='u+rwX,go+rX,go-w' \
        --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime "$@"
}

# Write SHA256SUMS for every file under a directory (paths relative to it).
write_tree_checksums() {
    local directory="$1" temporary
    temporary="$(mktemp)"
    (
        cd "$directory" || exit 1
        find . -type f ! -name SHA256SUMS -printf '%P\0' | LC_ALL=C sort -z | xargs -0 sha256sum
    ) > "$temporary"
    install -m 0644 "$temporary" "$directory/SHA256SUMS"
    rm -f -- "$temporary"
}

builder_commit() {
    git -C "$PROJECT_ROOT" rev-parse HEAD 2>/dev/null || printf 'unknown'
}

output_artifact_names() {
    printf '%s\n' "$IMAGE_NAME.xz" "$IMAGE_NAME" "$FLASH_KIT_NAME.tar.xz" \
        "$BOOT_FILES_NAME.tar.gz" "$UBOOT_SOURCE_NAME.tar.xz" "$NVIDIA_LICENSE_NAME"
}

# Each build starts from an empty set of artifacts, so SHA256SUMS and the
# output directory describe only that build.
clear_output_artifacts() {
    local name
    while IFS= read -r name; do
        rm -f -- "${OUTPUT_DIR:?}/$name"
    done < <(output_artifact_names)
    rm -f -- "$OUTPUT_DIR/SHA256SUMS"
}

write_output_checksums() {
    local name names=() temporary
    while IFS= read -r name; do
        if [[ -f "$OUTPUT_DIR/$name" ]]; then
            names+=("$name")
        fi
    done < <(output_artifact_names)
    temporary="$(mktemp)"
    (cd "$OUTPUT_DIR" && sha256sum "${names[@]}") > "$temporary"
    install -m 0644 "$temporary" "$OUTPUT_DIR/SHA256SUMS"
    rm -f -- "$temporary"
}
