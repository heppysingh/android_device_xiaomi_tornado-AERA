#!/system/bin/sh
# AERA Recovery GPU Bringup for Xiaomi tornado (MT6835 / Arm Mali-G57 MC2)
# Runs synchronously in 'on post-fs' (before 'on boot' launches recovery):
#   1. Maps super logical partitions (vendor_dlkm, vendor, system) if needed
#   2. Loads MT6835 Mali GPU kernel modules from vendor_dlkm -> creates /dev/mali0
#   3. Stages Mali EGL/GLES2 + MTK Gralloc4 allocator/mapper + configs into /tmp/aera_gpu
#   4. Symlinks /vendor/lib64/egl/lib{EGL,GLESv2}_adreno.so -> /tmp/aera_gpu/libGLES_mali.so
#      so AeraGpu's dlopen() resolves Mali cleanly without bloating vendor_boot ramdisk
#   5. Unmounts all temporary mounts cleanly before exiting (always exits 0 for safe fallback)

LOGFILE="/tmp/aera_gpu_bringup.log"
STAGE_DIR="/tmp/aera_gpu"
DLKM_MNT="/tmp/gpu_vendor_dlkm"
VND_MNT="/tmp/gpu_vendor"
SYS_MNT="/tmp/gpu_system"
DEP_TMP_DIR="/tmp/gpu_mod_dep"

DLKM_MOUNTED=0
VND_MOUNTED=0
SYS_MOUNTED=0
MAPPED_PARTS=""
LPTOOLS=""

log_msg() {
    echo "AERA_GPU: $1"
    echo "AERA_GPU: $1" > /dev/kmsg 2>/dev/null || true
}

exec > "$LOGFILE" 2>&1
chmod 0644 "$LOGFILE" 2>/dev/null || true

unmount_safe() {
    mnt="$1"
    if grep -q " ${mnt} " /proc/mounts 2>/dev/null; then
        umount "$mnt" 2>/dev/null || umount -l "$mnt" 2>/dev/null || true
    fi
    rmdir "$mnt" 2>/dev/null || true
}

cleanup() {
    rm -rf "$DEP_TMP_DIR" 2>/dev/null || true
    [ "$DLKM_MOUNTED" -eq 1 ] && unmount_safe "$DLKM_MNT"
    [ "$VND_MOUNTED" -eq 1 ] && unmount_safe "$VND_MNT"
    [ "$SYS_MOUNTED" -eq 1 ] && unmount_safe "$SYS_MNT"
    if [ -n "$LPTOOLS" ] && [ -n "$MAPPED_PARTS" ]; then
        for p in $MAPPED_PARTS; do
            "$LPTOOLS" unmap "$p" 2>/dev/null || true
        done
    fi
}

trap cleanup EXIT

log_msg "Starting MT6835 Mali GPU bringup"
setenforce 0 2>/dev/null || true

# 1. Wait briefly for super block device
i=0
while [ ! -e /dev/block/by-name/super ] && [ ! -e /dev/block/platform/bootdevice/by-name/super ] && [ $i -lt 5 ]; do
    sleep 1
    i=$((i + 1))
done

if [ ! -e /dev/block/by-name/super ] && [ ! -e /dev/block/platform/bootdevice/by-name/super ]; then
    log_msg "WARN: super block device not found; skipping GPU bringup"
    exit 0
fi

# Locate lptools
for bin in /system/bin/lptools /sbin/lptools /system/bin/lptools_static /sbin/lptools_static; do
    if [ -x "$bin" ]; then
        LPTOOLS="$bin"
        break
    fi
done
if [ -z "$LPTOOLS" ]; then
    LPTOOLS=$(command -v lptools 2>/dev/null || command -v lptools_static 2>/dev/null || true)
fi

SLOT=$(getprop ro.boot.slot_suffix)

find_mapper_dev() {
    base="$1"
    if [ -b "/dev/block/mapper/${base}${SLOT}" ]; then
        echo "/dev/block/mapper/${base}${SLOT}"
        return 0
    elif [ -b "/dev/block/mapper/${base}" ]; then
        echo "/dev/block/mapper/${base}"
        return 0
    fi
    return 1
}

MAPPED_DEV=""
ensure_mapped() {
    base="$1"
    MAPPED_DEV=""
    dev=$(find_mapper_dev "$base")
    if [ -n "$dev" ]; then
        MAPPED_DEV="$dev"
        return 0
    fi
    if [ -z "$LPTOOLS" ]; then
        return 1
    fi
    target="${base}${SLOT}"
    if "$LPTOOLS" map "$target" >/dev/null 2>&1; then
        MAPPED_PARTS="$MAPPED_PARTS $target"
    elif [ -n "$SLOT" ] && "$LPTOOLS" map "$base" >/dev/null 2>&1; then
        MAPPED_PARTS="$MAPPED_PARTS $base"
    fi
    w=0
    while [ $w -lt 2 ]; do
        dev=$(find_mapper_dev "$base")
        if [ -n "$dev" ]; then
            MAPPED_DEV="$dev"
            return 0
        fi
        sleep 1
        w=$((w + 1))
    done
    return 1
}

mount_ro() {
    dev="$1"
    mnt="$2"
    mkdir -p "$mnt"
    mount -t erofs -o ro "$dev" "$mnt" 2>/dev/null || \
    mount -t ext4 -o ro "$dev" "$mnt" 2>/dev/null || \
    mount -o ro "$dev" "$mnt" 2>/dev/null
}

# -----------------------------------------------------------------------------
# 2. Load MT6835 Mali GPU kernel modules from vendor_dlkm
# -----------------------------------------------------------------------------
if ensure_mapped "vendor_dlkm" && mount_ro "$MAPPED_DEV" "$DLKM_MNT"; then
    DLKM_DEV="$MAPPED_DEV"
    DLKM_MOUNTED=1
    log_msg "Mounted $DLKM_DEV at $DLKM_MNT"

    MOD_DIR="${DLKM_MNT}/lib/modules"
    if [ ! -f "${MOD_DIR}/modules.dep" ]; then
        DEP_FILE=$(find "${DLKM_MNT}/lib/modules" -maxdepth 2 -name "modules.dep" 2>/dev/null | head -n 1)
        [ -n "$DEP_FILE" ] && MOD_DIR=$(dirname "$DEP_FILE")
    fi

    PROBE_DIR="$MOD_DIR"
    if [ -f "${MOD_DIR}/modules.dep" ]; then
        rm -rf "$DEP_TMP_DIR"
        mkdir -p "$DEP_TMP_DIR"
        sed -e "s|/vendor_dlkm/lib/modules/|${MOD_DIR}/|g" \
            -e "s|/vendor/lib/modules/|${MOD_DIR}/|g" \
            -e "s|^/lib/modules/|${MOD_DIR}/|g" \
            -e "s| /lib/modules/| ${MOD_DIR}/|g" \
            -e "s|:/lib/modules/|:${MOD_DIR}/|g" \
            "${MOD_DIR}/modules.dep" > "${DEP_TMP_DIR}/modules.dep"
        PROBE_DIR="$DEP_TMP_DIR"
    fi

    # mcupm + fhctl are required fw_devlink suppliers for /soc/gpufreq -> /soc/ged -> /soc/mali@13000000
    GPU_MODULES="gpueb mcupm fhctl mtk_gpu_hal mtk_gpufreq_wrapper mtk_gpufreq_mt6835 mtk_gpu_qos ged mali_mgm_mt6835 mali_prot_alloc_mt6835 mali_kbase_mt6835"
    for mod in $GPU_MODULES; do
        mod_norm=$(printf '%s' "$mod" | tr '-' '_')
        if grep -q "^${mod_norm} " /proc/modules 2>/dev/null; then
            log_msg "Already loaded: $mod"
            continue
        fi
        if [ -f "${PROBE_DIR}/modules.dep" ]; then
            if /system/bin/modprobe -d "$PROBE_DIR" "$mod"; then
                log_msg "Loaded: $mod"
            else
                log_msg "WARN: modprobe failed for $mod"
            fi
        elif [ -f "${MOD_DIR}/${mod}.ko" ]; then
            if insmod "${MOD_DIR}/${mod}.ko"; then
                log_msg "Loaded via insmod: $mod"
            else
                log_msg "WARN: insmod failed for $mod"
            fi
        else
            log_msg "WARN: module not found: $mod"
        fi
    done

    unmount_safe "$DLKM_MNT"
    DLKM_MOUNTED=0
    rm -rf "$DEP_TMP_DIR" 2>/dev/null || true
else
    log_msg "WARN: Failed to mount vendor_dlkm; Mali kernel modules unavailable"
fi

# Wait briefly for /dev/mali0 and ensure device permissions
w=0
while [ ! -c /dev/mali0 ] && [ $w -lt 4 ]; do
    sleep 1
    w=$((w + 1))
done

if [ ! -c /dev/mali0 ]; then
    log_msg "WARN: /dev/mali0 not present; keeping software renderer fallback"
    ls -la /dev/mali* /sys/bus/platform/drivers/*mali* /sys/bus/platform/drivers/*gpufreq* /sys/bus/platform/drivers/*ged* 2>&1 || true
    cat /sys/kernel/debug/devices_deferred 2>&1 || true
    exit 0
fi

chmod 0666 /dev/mali0 2>/dev/null || true
chown system:graphics /dev/mali0 2>/dev/null || true
chmod 0666 /dev/dri/card0 2>/dev/null || true
chmod 0666 /dev/dma_heap/* 2>/dev/null || true
log_msg "/dev/mali0 ready"

# -----------------------------------------------------------------------------
# 3. Stage Mali EGL/GLES2 + MTK Gralloc4 Allocator/Mapper from vendor partition
# -----------------------------------------------------------------------------
mkdir -p "${STAGE_DIR}/bin" "${STAGE_DIR}/hw" "${STAGE_DIR}/vendor_lib64" "${STAGE_DIR}/sys_lib64"
mkdir -p /vendor/lib64/egl /vendor/lib64/hw /vendor/bin/hw /vendor/etc/gralloc /data/vendor/gpu
chmod 0770 /data/vendor/gpu 2>/dev/null || true

resolve_vendor_path() {
    p="$1"
    if [ -L "$p" ]; then
        target=$(readlink "$p" 2>/dev/null)
        case "$target" in
            /vendor/*) p="${VND_MNT}${target#/vendor}" ;;
            /*)        p="$target" ;;
            *)         p="$(dirname "$p")/$target" ;;
        esac
    fi
    [ -f "$p" ] && echo "$p"
}

copy_vendor_lib() {
    src="$1"
    base=$(basename "$src")
    real=$(resolve_vendor_path "$src")
    [ -n "$real" ] && cp "$real" "${STAGE_DIR}/vendor_lib64/${base}" 2>/dev/null || true
}

if ensure_mapped "vendor" && mount_ro "$MAPPED_DEV" "$VND_MNT"; then
    VND_DEV="$MAPPED_DEV"
    VND_MOUNTED=1
    log_msg "Mounted $VND_DEV at $VND_MNT"

    # Mali unified EGL + GLESv2 driver (resolve /vendor absolute symlinks)
    MALI_SRC=$(resolve_vendor_path "${VND_MNT}/lib64/egl/libGLES_mali.so")
    [ -z "$MALI_SRC" ] && MALI_SRC=$(resolve_vendor_path "${VND_MNT}/lib64/egl/mt6835/libGLES_mali.so")
    [ -n "$MALI_SRC" ] && cp "$MALI_SRC" "${STAGE_DIR}/libGLES_mali.so"

    # Gralloc4 allocator daemon (on MT6835 this is an absolute symlink -> /vendor/bin/hw/mt6835/*.mt6835)
    ALLOC_SRC=$(resolve_vendor_path "${VND_MNT}/bin/hw/android.hardware.graphics.allocator@4.0-service-mediatek")
    [ -z "$ALLOC_SRC" ] && ALLOC_SRC=$(resolve_vendor_path "${VND_MNT}/bin/hw/mt6835/android.hardware.graphics.allocator@4.0-service-mediatek.mt6835")
    if [ -n "$ALLOC_SRC" ]; then
        cp "$ALLOC_SRC" "${STAGE_DIR}/bin/android.hardware.graphics.allocator@4.0-service-mediatek"
        chmod 0755 "${STAGE_DIR}/bin/android.hardware.graphics.allocator@4.0-service-mediatek"
        log_msg "Staged Gralloc4 allocator from $ALLOC_SRC"
    fi

    # Gralloc4 allocator & mapper HAL implementations
    for impl in \
        android.hardware.graphics.allocator@4.0-impl-mediatek.so \
        android.hardware.graphics.mapper@4.0-impl-mediatek.so \
        gralloc.common.so; do
        IMPL_SRC=$(resolve_vendor_path "${VND_MNT}/lib64/hw/${impl}")
        [ -z "$IMPL_SRC" ] && IMPL_SRC=$(resolve_vendor_path "${VND_MNT}/lib64/hw/mt6835/${impl}")
        [ -n "$IMPL_SRC" ] && cp "$IMPL_SRC" "${STAGE_DIR}/hw/${impl}"
    done

    # Mali & Gralloc config files
    if [ -f "${VND_MNT}/etc/mali_platform.config" ]; then
        cp "${VND_MNT}/etc/mali_platform.config" /vendor/etc/mali_platform.config 2>/dev/null || true
    fi
    if [ -d "${VND_MNT}/etc/gralloc" ]; then
        cp -rf "${VND_MNT}/etc/gralloc/"* /vendor/etc/gralloc/ 2>/dev/null || true
    fi

    # Transitive vendor shared library closure for Mali + MTK Gralloc4
    for lib in \
        libged.so \
        libgpu_aux.so \
        libgpud.so \
        libgralloc_extra.so \
        libgralloc_metadata.so \
        libgralloctypes.so \
        libgralloctypes_mtk.so \
        libarm_gralloc_properties_sysprop.so \
        liblibarm_mali_config_sysprops.so \
        libladder.so \
        libaedv.so \
        libdpframework.so \
        libaiselector.so \
        libpq_prot.so \
        libpqtuning.so \
        libpqsharememory.so \
        libpqhdrmetaparser.so \
        libdmabufheap.so \
        libdrm.so \
        libhardware.so \
        libhidlbase.so \
        libhidlmemory.so \
        libhidltransport.so \
        libhwbinder.so \
        libbinder.so \
        libbinder_ndk.so \
        libbinderdebug.so \
        libprocessgroup.so \
        libprocessgroup_shim.so \
        libui.so \
        libion.so \
        liblzma.so \
        libunwindstack.so \
        libutilscallstack.so \
        libbase.so \
        libc++.so \
        libcutils.so \
        libutils.so \
        libz.so; do
        if [ -L "${VND_MNT}/lib64/${lib}" ] || [ -f "${VND_MNT}/lib64/${lib}" ]; then
            copy_vendor_lib "${VND_MNT}/lib64/${lib}"
        elif [ -L "${VND_MNT}/lib64/mt6835/${lib}" ] || [ -f "${VND_MNT}/lib64/mt6835/${lib}" ]; then
            copy_vendor_lib "${VND_MNT}/lib64/mt6835/${lib}"
        fi
    done

    # Versioned HIDL/AIDL vendor libs (compatible across HyperOS & custom ROMs)
    for pattern in \
        "${VND_MNT}/lib64/arm.graphics-"*.so \
        "${VND_MNT}/lib64/mt6835/arm.graphics-"*.so \
        "${VND_MNT}/lib64/android.hardware.common-"*.so \
        "${VND_MNT}/lib64/android.hardware.graphics.allocator"*.so \
        "${VND_MNT}/lib64/android.hardware.graphics.common"*.so \
        "${VND_MNT}/lib64/android.hardware.graphics.mapper"*.so \
        "${VND_MNT}/lib64/android.hidl.memory"*.so \
        "${VND_MNT}/lib64/vendor.mediatek.hardware.mmagent@"*.so \
        "${VND_MNT}/lib64/vendor.mediatek.hardware.mms@"*.so \
        "${VND_MNT}/lib64/vendor.mediatek.hardware.pq@"*.so \
        "${VND_MNT}/lib64/vendor.mediatek.hardware.pq_aidl-"*.so; do
        if [ -L "$pattern" ] || [ -f "$pattern" ]; then
            copy_vendor_lib "$pattern"
        fi
    done

    unmount_safe "$VND_MNT"
    VND_MOUNTED=0
else
    log_msg "WARN: Failed to mount vendor; Mali userspace unavailable"
    exit 0
fi

# -----------------------------------------------------------------------------
# 4. Stage libnativewindow / libui / graphics client runtime from system
# -----------------------------------------------------------------------------
if ensure_mapped "system" && mount_ro "$MAPPED_DEV" "$SYS_MNT"; then
    SYS_DEV="$MAPPED_DEV"
    SYS_MOUNTED=1
    log_msg "Mounted $SYS_DEV at $SYS_MNT"

    SYS_LIB=""
    if [ -d "${SYS_MNT}/system/lib64" ]; then
        SYS_LIB="${SYS_MNT}/system/lib64"
    elif [ -d "${SYS_MNT}/lib64" ]; then
        SYS_LIB="${SYS_MNT}/lib64"
    fi

    if [ -n "$SYS_LIB" ]; then
        for lib in \
            libnativewindow.so \
            libui.so \
            libsync.so \
            libgralloctypes.so \
            libvndksupport.so \
            libapexsupport.so \
            libaconfig_storage_read_api_cc.so; do
            [ -e "${SYS_LIB}/${lib}" ] && cp -L "${SYS_LIB}/${lib}" "${STAGE_DIR}/sys_lib64/${lib}" 2>/dev/null || true
        done
        for pattern in \
            "${SYS_LIB}/android.hardware.graphics.allocator"*.so \
            "${SYS_LIB}/android.hardware.graphics.common"*.so \
            "${SYS_LIB}/android.hardware.graphics.mapper"*.so; do
            if [ -e "$pattern" ]; then
                base=$(basename "$pattern")
                cp -L "$pattern" "${STAGE_DIR}/sys_lib64/${base}" 2>/dev/null || true
            fi
        done
    fi

    unmount_safe "$SYS_MNT"
    SYS_MOUNTED=0
else
    log_msg "WARN: Failed to mount system; relying on ramdisk system libs"
fi

# -----------------------------------------------------------------------------
# 5. Wire symlinks into ramdisk /vendor for AeraGpu & HIDL passthrough mapper
# -----------------------------------------------------------------------------
if [ ! -f "${STAGE_DIR}/libGLES_mali.so" ]; then
    log_msg "WARN: libGLES_mali.so missing after staging; keeping software fallback"
    exit 0
fi

# Passthrough mapper & allocator HAL impls (discovered by libhidlbase in /vendor/lib64/hw)
for impl in "${STAGE_DIR}/hw/"*.so; do
    [ -f "$impl" ] || continue
    base=$(basename "$impl")
    ln -sf "$impl" "/vendor/lib64/hw/${base}"
done

# Allocator service binary
ALLOC_BIN="${STAGE_DIR}/bin/android.hardware.graphics.allocator@4.0-service-mediatek"
if [ -x "$ALLOC_BIN" ]; then
    ln -sf "$ALLOC_BIN" /vendor/bin/hw/android.hardware.graphics.allocator@4.0-service-mediatek
fi

# Expose libnativewindow.so in /vendor/lib64 if recovery doesn't ship it in /system/lib64
if [ ! -e /system/lib64/libnativewindow.so ] && [ -f "${STAGE_DIR}/sys_lib64/libnativewindow.so" ]; then
    ln -sf "${STAGE_DIR}/sys_lib64/libnativewindow.so" /vendor/lib64/libnativewindow.so
fi

# Symlink staged vendor & client dependencies into /vendor/lib64 ONLY when they
# do not already exist in /system/lib64 or /vendor/lib64 (avoids ABI shadowing
# recovery's own libc++-matched AOSP graphics/dmabuf libs in /system/lib64).
for dir in "${STAGE_DIR}/vendor_lib64" "${STAGE_DIR}/sys_lib64"; do
    for f in "${dir}/"*.so; do
        [ -f "$f" ] || continue
        base=$(basename "$f")
        # Never expose ROM-only aconfig runtime into recovery's /vendor/lib64;
        # vendor.gralloc-4-0 still resolves it via STAGE_DIR/sys_lib64 in ALLOC_LD.
        [ "$base" = "libaconfig_storage_read_api_cc.so" ] && continue
        if [ ! -e "/system/lib64/${base}" ] && [ ! -e "/vendor/lib64/${base}" ]; then
            ln -sf "$f" "/vendor/lib64/${base}"
        fi
    done
done

if [ -e /system/lib64/libdmabufheap.so ] && [ -e /system/lib64/libnativewindow.so ] && [ -e /system/lib64/libui.so ]; then
    log_msg "Using recovery-built /system/lib64 graphics/dmabuf runtime (ROM libc++ isolated)"
fi

# Only expose libEGL_adreno.so if Gralloc4 allocator is present AND stays alive.
# Otherwise AHardwareBuffer_allocate() blocks forever in IAllocator::getService().
if [ ! -x "$ALLOC_BIN" ]; then
    log_msg "WARN: Gralloc4 allocator binary missing; skipping EGL symlinks (software fallback)"
    exit 0
fi

ALLOC_LD="${STAGE_DIR}/vendor_lib64:${STAGE_DIR}/hw:${STAGE_DIR}/sys_lib64:/vendor/lib64:/vendor/lib64/hw:/system/lib64"
LD_LIBRARY_PATH="$ALLOC_LD" "$ALLOC_BIN" > "${STAGE_DIR}/alloc_test.log" 2>&1 &
ALLOC_PID=$!
sleep 1
if kill -0 "$ALLOC_PID" 2>/dev/null; then
    log_msg "Gralloc4 allocator smoke-test OK"
    kill "$ALLOC_PID" 2>/dev/null || true
    wait "$ALLOC_PID" 2>/dev/null || true
else
    wait "$ALLOC_PID"
    ALLOC_RC=$?
    log_msg "ERROR: Gralloc4 allocator exited (rc=$ALLOC_RC); keeping software fallback"
    cat "${STAGE_DIR}/alloc_test.log" 2>/dev/null || true
    exit 0
fi

# AERA's aeraui/core/gpu_renderer.cpp dlopens /vendor/lib64/egl/libEGL_adreno.so
# and libGLESv2_adreno.so; Mali exports both EGL and GLES2 from libGLES_mali.so.
ln -sf "${STAGE_DIR}/libGLES_mali.so" /vendor/lib64/egl/libGLES_mali.so
ln -sf "${STAGE_DIR}/libGLES_mali.so" /vendor/lib64/egl/libEGL_adreno.so
ln -sf "${STAGE_DIR}/libGLES_mali.so" /vendor/lib64/egl/libGLESv2_adreno.so

mknod /dev/kgsl-3d0 c $(printf '%d %d' "0x$(stat -c '%t' /dev/mali0)" "0x$(stat -c '%T' /dev/mali0)") && chmod 0666 /dev/kgsl-3d0

setprop vendor.aera.gpu.ready 1
log_msg "MT6835 Mali GPU staging complete (libGLES_mali + Gralloc4 ready)"
exit 0
