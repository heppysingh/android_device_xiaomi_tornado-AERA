#!/system/bin/sh
# Mount vendor_dlkm -> modprobe listed modules -> unmount vendor_dlkm

LOGFILE="/tmp/vendor_dlkm_modules.log"
MOUNT_POINT="/vendor_dlkm"
MOD_LIST="/system/etc/vendor_dlkm.modules"
DEP_TMP_DIR="/tmp/dlkm_mod"
MOUNTED_BY_US=0

log_msg() {
    echo "VENDOR_DLKM: $1"
    echo "VENDOR_DLKM: $1" > /dev/kmsg 2>/dev/null
}

exec > "$LOGFILE" 2>&1
chmod 0644 "$LOGFILE" 2>/dev/null || true

cleanup() {
    rm -rf "$DEP_TMP_DIR" 2>/dev/null || true
    if [ "$MOUNTED_BY_US" -eq 1 ]; then
        sync
        if umount "$MOUNT_POINT" 2>/dev/null; then
            log_msg "Unmounted $MOUNT_POINT"
        elif umount -l "$MOUNT_POINT" 2>/dev/null; then
            log_msg "Lazily unmounted $MOUNT_POINT"
        else
            log_msg "WARN: Failed to unmount $MOUNT_POINT"
        fi
        MOUNTED_BY_US=0
    fi
}

trap cleanup EXIT

log_msg "Starting vendor_dlkm module loader"

if [ ! -f "$MOD_LIST" ]; then
    log_msg "ERROR: Module list not found: $MOD_LIST"
    exit 1
fi

# 1. Wait for super block device
i=0
while [ ! -e /dev/block/by-name/super ] && [ ! -e /dev/block/platform/bootdevice/by-name/super ] && [ $i -lt 15 ]; do
    sleep 1
    i=$((i + 1))
done

SLOT=$(getprop ro.boot.slot_suffix)
PART="vendor_dlkm${SLOT}"
DEV=""

find_mapper_dev() {
    if [ -b "/dev/block/mapper/${PART}" ]; then
        DEV="/dev/block/mapper/${PART}"
        return 0
    elif [ -b "/dev/block/mapper/vendor_dlkm" ]; then
        DEV="/dev/block/mapper/vendor_dlkm"
        return 0
    fi
    return 1
}

# 2. Mount vendor_dlkm if not already mounted
if grep -q " ${MOUNT_POINT} " /proc/mounts; then
    log_msg "$MOUNT_POINT already mounted; reusing existing mount"
else
    # Wait briefly in case recovery maps super partitions first
    i=0
    while ! find_mapper_dev && [ $i -lt 5 ]; do
        sleep 1
        i=$((i + 1))
    done

    # Map logical partition via lptools if still unmapped
    if [ -z "$DEV" ]; then
        LPTOOLS=""
        for bin in /system/bin/lptools /sbin/lptools /system/bin/lptools_static /sbin/lptools_static; do
            if [ -x "$bin" ]; then
                LPTOOLS="$bin"
                break
            fi
        done
        if [ -z "$LPTOOLS" ]; then
            LPTOOLS=$(command -v lptools 2>/dev/null || command -v lptools_static 2>/dev/null)
        fi

        if [ -n "$LPTOOLS" ]; then
            log_msg "Mapping $PART via $LPTOOLS"
            "$LPTOOLS" map "$PART" 2>&1 || true
            i=0
            while ! find_mapper_dev && [ $i -lt 3 ]; do
                sleep 1
                i=$((i + 1))
            done
        else
            log_msg "ERROR: lptools not found and $PART is not mapped"
        fi
    fi

    if [ -z "$DEV" ]; then
        log_msg "ERROR: Block device for $PART not found"
        exit 1
    fi

    mkdir -p "$MOUNT_POINT"
    if mount -t erofs -o ro "$DEV" "$MOUNT_POINT" 2>/dev/null; then
        MOUNTED_BY_US=1
        log_msg "Mounted $DEV on $MOUNT_POINT (erofs, ro)"
    elif mount -t ext4 -o ro "$DEV" "$MOUNT_POINT" 2>/dev/null; then
        MOUNTED_BY_US=1
        log_msg "Mounted $DEV on $MOUNT_POINT (ext4, ro)"
    elif mount -o ro "$DEV" "$MOUNT_POINT" 2>/dev/null; then
        MOUNTED_BY_US=1
        log_msg "Mounted $DEV on $MOUNT_POINT (auto, ro)"
    else
        log_msg "ERROR: Failed to mount $DEV on $MOUNT_POINT"
        exit 1
    fi
fi

# 3. Locate modules directory inside /vendor_dlkm
MOD_DIR="${MOUNT_POINT}/lib/modules"
if [ ! -f "${MOD_DIR}/modules.dep" ]; then
    DEP_FILE=$(find "${MOUNT_POINT}/lib/modules" -maxdepth 2 -name "modules.dep" 2>/dev/null | head -n 1)
    if [ -n "$DEP_FILE" ]; then
        MOD_DIR=$(dirname "$DEP_FILE")
    fi
fi

if [ ! -d "$MOD_DIR" ]; then
    log_msg "ERROR: Modules directory not found under $MOUNT_POINT"
    exit 1
fi

log_msg "Using module directory: $MOD_DIR"

# Rewrite hardcoded /vendor/lib/modules/ or /lib/modules/ paths in modules.dep
# so Android modprobe resolves files directly inside $MOD_DIR without needing /vendor/lib/modules
PROBE_DIR="$MOD_DIR"
if [ -f "${MOD_DIR}/modules.dep" ]; then
    if grep -qE '(^|[[:space:]:])(/vendor)?/lib/modules/' "${MOD_DIR}/modules.dep"; then
        rm -rf "$DEP_TMP_DIR"
        mkdir -p "$DEP_TMP_DIR"
        sed -e "s|/vendor/lib/modules/|${MOD_DIR}/|g" \
            -e "s|^/lib/modules/|${MOD_DIR}/|g" \
            -e "s| /lib/modules/| ${MOD_DIR}/|g" \
            -e "s|:/lib/modules/|:${MOD_DIR}/|g" \
            "${MOD_DIR}/modules.dep" > "${DEP_TMP_DIR}/modules.dep"
        PROBE_DIR="$DEP_TMP_DIR"
        log_msg "Rewrote modules.dep paths into $DEP_TMP_DIR"
    fi
fi

# Ensure ramdisk prerequisites are loaded before vendor_dlkm thermal/touch modules
for dep in scp lct_tp xiaomi_tp; do
    if [ -f "/lib/modules/${dep}.ko" ] && ! grep -q "^${dep} " /proc/modules; then
        /system/bin/modprobe -d /lib/modules "$dep" 2>&1 || true
    fi
done

# 4. Modprobe each listed module
while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    line=$(printf '%s' "$line" | tr -d '\r')
    set -- $line
    mod="$1"
    [ -z "$mod" ] && continue

    mod_name="${mod%.ko}"
    mod_norm=$(printf '%s' "$mod_name" | tr '-' '_')

    if grep -q "^${mod_norm} " /proc/modules; then
        log_msg "Already loaded: $mod_name"
        continue
    fi

    if [ -f "${PROBE_DIR}/modules.dep" ]; then
        if /system/bin/modprobe -d "$PROBE_DIR" "$mod_name"; then
            log_msg "Loaded: $mod_name"
        else
            log_msg "WARN: modprobe failed for $mod_name"
        fi
    elif [ -f "${MOD_DIR}/${mod_name}.ko" ]; then
        if insmod "${MOD_DIR}/${mod_name}.ko"; then
            log_msg "Loaded via insmod: $mod_name"
        else
            log_msg "WARN: insmod failed for $mod_name"
        fi
    else
        log_msg "Skip missing module: $mod_name"
    fi
done < "$MOD_LIST"

# 5. Unmount cleanly (trap also safeguards early exits) and signal completion
cleanup
setprop vendor.dlkm.modules.loaded 1
log_msg "Completed vendor_dlkm module loading"
exit 0
