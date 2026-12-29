#
# Copyright (C) 2017-2023 The Android Open Source Project
# Copyright (C) 2014-2023 The Team Win LLC
# Copyright (C) 2024-2026 The OrangeFox Recovery Project
#
# SPDX-License-Identifier: Apache-2.0
#

DEVICE_PATH := device/xiaomi/tornado

# For building with minimal manifest
ALLOW_MISSING_DEPENDENCIES := true

# Build Hacks
BUILD_BROKEN_DUP_RULES := true
BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true
BUILD_BROKEN_NINJA_USES_ENV_VARS += RTIC_MPGEN
BUILD_BROKEN_PLUGIN_VALIDATION := soong-libaosprecovery_defaults soong-libguitwrp_defaults soong-libminuitwrp_defaults soong-vold_defaults
BUILD_BROKEN_USES_BUILD_HOST_SHARED_LIBRARY := true
BUILD_BROKEN_USES_BUILD_HOST_STATIC_LIBRARY := true
BUILD_BROKEN_USES_BUILD_HOST_EXECUTABLE := true
BUILD_BROKEN_USES_BUILD_COPY_HEADERS := true

# Architecture
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 :=
TARGET_CPU_VARIANT := generic
TARGET_CPU_VARIANT_RUNTIME := cortex-a55

TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := $(TARGET_ARCH_VARIANT)
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := $(TARGET_CPU_VARIANT)
TARGET_2ND_CPU_VARIANT_RUNTIME := $(TARGET_CPU_VARIANT)

ENABLE_CPUSETS := true
ENABLE_SCHEDBOOST := true

TARGET_IS_64_BIT := true
TARGET_RECOVERY_NO_APEX := true

# Assertions & Board Name
TARGET_OTA_ASSERT_DEVICE := tornado
TARGET_BOOTLOADER_BOARD_NAME := tornado
TARGET_NO_BOOTLOADER := true
TARGET_USES_UEFI := true

# Platform
TARGET_BOARD_PLATFORM := mt6835
TARGET_BOARD_PLATFORM_GPU := mali-g57

# Kernel
TARGET_KERNEL_ARCH := arm64
TARGET_KERNEL_HEADER_ARCH := arm64

BOARD_VENDOR_CMDLINE := bootopt=64S3,32N2,64N2
BOARD_PAGE_SIZE           := 4096
BOARD_BOOT_HEADER_VERSION := 4
BOARD_KERNEL_BASE         := 0x3fff8000
BOARD_KERNEL_OFFSET       := 0x00008000
BOARD_RAMDISK_OFFSET      := 0x26f08000
BOARD_TAGS_OFFSET         := 0x07c88000
BOARD_DTB_OFFSET          := 0x07c88000

TARGET_PREBUILT_DTB := $(DEVICE_PATH)/prebuilt/dtb
TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilt/kernel
TARGET_NO_KERNEL_OVERRIDE := true

BOARD_MKBOOTIMG_ARGS += \
	--dtb $(TARGET_PREBUILT_DTB) \
	--vendor_cmdline $(BOARD_VENDOR_CMDLINE) \
	--pagesize $(BOARD_PAGE_SIZE) --board "" \
	--kernel_offset $(BOARD_KERNEL_OFFSET) \
	--ramdisk_offset $(BOARD_RAMDISK_OFFSET) \
	--tags_offset $(BOARD_TAGS_OFFSET) \
	--header_version $(BOARD_BOOT_HEADER_VERSION) \
	--dtb_offset $(BOARD_DTB_OFFSET)

BOARD_KERNEL_SEPARATED_DTBO := true
BOARD_RAMDISK_USE_LZ4 := true

# VNDK (Removed in Android 15/16 / fox_16.0)
# BOARD_VNDK_VERSION := current

# AVB
BOARD_AVB_ENABLE := true
BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 3

# Partitions
BOARD_FLASH_BLOCK_SIZE := 262144
BOARD_VENDOR_BOOTIMAGE_PARTITION_SIZE := 67108864

# Dynamic Partitions

AERA_DYNAMIC_FULL_SIZE := 9126805504
BOARD_SUPER_PARTITION_SIZE := 9126805504
BOARD_SUPER_PARTITION_GROUPS := main
BOARD_MAIN_SIZE := 9122611200 # (BOARD_SUPER_PARTITION_SIZE - 4194304) 4MiB
BOARD_MAIN_PARTITION_LIST := system system_ext product vendor vendor_dlkm

TARGET_COPY_OUT_PRODUCT := product
TARGET_COPY_OUT_SYSTEM := system
TARGET_COPY_OUT_SYSTEM_EXT := system_ext
TARGET_COPY_OUT_VENDOR := vendor

BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEM_EXTIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE := f2fs
BOARD_ROOT_EXTRA_FOLDERS += metadata cust vendor_dlkm
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true

# System Properties
TARGET_SYSTEM_PROP += $(DEVICE_PATH)/system.prop

# Init (TARGET_INIT_VENDOR_LIB was removed in AOSP Android 13+; properties handled via debug_boot.sh)
# TARGET_INIT_VENDOR_LIB := //$(DEVICE_PATH):libinit_tornado
# TARGET_RECOVERY_DEVICE_MODULES += libinit_tornado
TARGET_PLATFORM_DEVICE_BASE := /devices/soc/

# Recovery
BOARD_HAS_LARGE_FILESYSTEM := true
BOARD_HAS_NO_SELECT_BUTTON := true
BOARD_SUPPRESS_SECURE_ERASE := true
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/recovery/root/system/etc/recovery.fstab

# vendor_boot recovery ramdisk
TARGET_NO_RECOVERY := true
BOARD_USES_GENERIC_KERNEL_IMAGE := true
BOARD_EXCLUDE_KERNEL_FROM_RECOVERY_IMAGE := true
BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true
BOARD_INCLUDE_RECOVERY_RAMDISK_IN_VENDOR_BOOT := true
BOARD_BUILD_VENDOR_RAMDISK_IMAGE := true

# Crypto & Security
TW_INCLUDE_CRYPTO := true
TW_INCLUDE_CRYPTO_FBE := true
TW_INCLUDE_FBE_METADATA_DECRYPT := true
AERA_USE_FSCRYPT_POLICY := 2
BOARD_USES_METADATA_PARTITION := true

# Mediatek flags
BOARD_USES_MTK_HARDWARE := true
BOARD_HAS_MTK_HARDWARE := true

# Encryption
PLATFORM_VERSION := 99
PLATFORM_VERSION_LAST_STABLE := $(PLATFORM_VERSION)
PLATFORM_SECURITY_PATCH := 2099-12-31
BOOT_SECURITY_PATCH := $(PLATFORM_SECURITY_PATCH)
VENDOR_SECURITY_PATCH := $(PLATFORM_SECURITY_PATCH) 

# Display & Hardware controls
TARGET_RECOVERY_PIXEL_FORMAT := RGBX_8888
RECOVERY_SDCARD_ON_DATA := true
TW_BRIGHTNESS_PATH := "/sys/class/leds/lcd-backlight/brightness"
TW_MAX_BRIGHTNESS := 2047
TW_DEFAULT_BRIGHTNESS := 900
TW_INPUT_BLACKLIST := "hbtp_vm"
TW_CUSTOM_CPU_TEMP_PATH := "/sys/class/thermal/thermal_zone0/temp"
TW_EXCLUDE_APEX := true
TW_BACKUP_EXCLUSIONS := /data/fonts/files
TW_THEME := portrait_hdpi
TW_FRAMERATE := 60
AERA_DEFAULT_LANGUAGE := en
AERA_UI_ADAPTIVE_RESOLUTION := true

# USB OTG
TW_EXCLUDE_DEFAULT_USB_INIT := true
TARGET_USE_CUSTOM_LUN_FILE_PATH := /config/usb_gadget/g1/functions/mass_storage.usb0/lun.%d/file

# Filesystem & Partition tools
AERA_INCLUDE_NTFS_3G := true
TARGET_USES_MKE2FS := true
AERA_INCLUDE_LPDUMP := true
AERA_INCLUDE_LPTOOLS := true
AERA_INCLUDE_RESETPROP := true
AERA_EXCLUDE_NANO := true

# UI & Framebuffer


TW_STATUS_ICONS_ALIGN := center
TW_TIME_ZONE_GUIDE := "IST-5:30"
TW_CUSTOM_CPU_POS := 50
TW_CUSTOM_CLOCK_POS := 300
TW_CUSTOM_BATTERY_POS := 800
TW_NO_SCREEN_BLANK := true
TW_INCLUDE_SCREENSHOT := true
TW_SCREENSHOT_PATH := /sdcard/Pictures/Screenshots
# Debug & Logging
TARGET_USES_LOGD := true
AERA_INCLUDE_LOGCAT := true
TW_EXTRA_LANGUAGES := false
# Haptics & Modules



TW_SUPPORT_INPUT_AIDL_HAPTICS := true
TW_USE_LEGACY_BATTERY_SERVICES := true
TW_LOAD_VENDOR_BOOT_MODULES := true
TW_DEVICE_VERSION := @heppysingh


# -----------------------------------------------------------------------------
# AERA Recovery Project Build Variables
# -----------------------------------------------------------------------------

# Maintainer & Identity
AERA_MAINTAINER := heppysingh
TARGET_DEVICE_ALT := tornado,2508CRN2BI
AERA_TARGET_DEVICES := tornado,2508CRN2BI

# Target Architecture
TARGET_ARCH := arm64

# Virtual A/B & vendor_boot as recovery
AERA_NO_REFLASH_CURRENT_RECOVERY := 1
AERA_NO_SPLASH_CHANGE := 1

# Size Optimization & Ramdisk Compression (LZ4 is required for MT6835 Little Kernel)
AERA_USE_LZ4_COMPRESSION := 1

# Display, Notch & UI Customization (720x1640 / 720x1600 notch)
AERA_SCREEN_H := 2400
AERA_STATUS_H := 100
AERA_STATUS_INDENT_LEFT := 48
AERA_STATUS_INDENT_RIGHT := 48
AERA_HIDE_NOTCH := 1
AERA_CLOCK_POS := 0
AERA_ALLOW_DISABLE_NAVBAR := 0
AERA_USE_LOCKSCREEN_BUTTON := 1

# Hardware & System Features
AERA_USE_GREEN_LED := 0
AERA_FLASHLIGHT_ENABLE := 1
AERA_FL_PATH1 := /sys/devices/platform/flashlights_ocp8132/torch_brightness
AERA_USE_LEGACY_BATTERY_SERVICES := 1
AERA_FORCE_CASEFOLDING := 1
AERA_FORCE_PREBUILT_KERNEL := 1
AERA_NO_TREBLE_COMPATIBILITY_CHECK := 1
AERA_PATCH_AVB20 := 1
AERA_VAB_ORS_WIPE_DATA_IS_FORMAT := 1
AERA_DEFAULT_TIMEZONE := TAIST-5:30;IST
AERA_FBE_METADATA_MOUNT_IGNORE := 1
# Device mapper c9ntrols
TW_USE_DMCTL := true
TW_INCLUDE_DMCTL := true
# Partition Tools & Backups
AERA_ENABLE_ALL_PARTITION_TOOLS := 1
AERA_QUICK_BACKUP_LIST := /boot;/data;/super;

AERA_INCLUDE_FASTBOOTD := true
AERA_ENABLE_WLAN := 1
# AERA_POST_DECRYPT_MODULES := "thermal_interface.ko soc_temp_lvts.ko mi_thermal_interface.ko pmic_temp.ko board_temp.ko thermal-generic-adc.ko thermal_trace.ko connadp.ko connfem.ko btif_drv.ko wmt_drv.ko wmt_chrdev_wifi.ko mddp.ko wlan_drv_gen4m_6835.ko"
AERA_USE_EXTREME_COMPRESSION := 1
AERA_UI_ADAPTIVE_RESOLUTION := true
BOARD_RECOVERY_IMAGE_PREPARE += rm -rf $(TARGET_RECOVERY_ROOT_OUT)/system/bin/rclone

# Build AOSP graphics/dmabuf/hidlmemory runtime against AERA's own libc++
# so Mali/Gralloc4 dlopen() inside recovery never hits ABI mismatches with
# newer installed ROMs (e.g. Android 16 QPR3 / CP2A libc++ __hash_memory).
TARGET_RECOVERY_DEVICE_MODULES += \
    libion \
    libdmabufheap \
    libnativewindow \
    libui \
    libgralloctypes \
    libhidlmemory \
    android.hidl.memory@1.0 \
    android.hidl.memory.token@1.0 \
    android.hardware.common-V2-ndk \
    android.hardware.graphics.common@1.0 \
    android.hardware.graphics.common@1.1 \
    android.hardware.graphics.common@1.2 \
    android.hardware.graphics.common-V6-ndk \
    android.hardware.graphics.allocator@2.0 \
    android.hardware.graphics.allocator@3.0 \
    android.hardware.graphics.allocator@4.0 \
    android.hardware.graphics.allocator-V2-ndk \
    android.hardware.graphics.mapper@2.0 \
    android.hardware.graphics.mapper@2.1 \
    android.hardware.graphics.mapper@3.0 \
    android.hardware.graphics.mapper@4.0

TW_RECOVERY_ADDITIONAL_RELINK_LIBRARY_FILES += \
    $(TARGET_OUT_SHARED_LIBRARIES)/libion.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/libdmabufheap.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/libnativewindow.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/libui.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/libgralloctypes.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/libhidlmemory.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hidl.memory@1.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hidl.memory.token@1.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.common-V2-ndk.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.common@1.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.common@1.1.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.common@1.2.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.common-V6-ndk.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.allocator@2.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.allocator@3.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.allocator@4.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.allocator-V2-ndk.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.mapper@2.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.mapper@2.1.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.mapper@3.0.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/android.hardware.graphics.mapper@4.0.so
