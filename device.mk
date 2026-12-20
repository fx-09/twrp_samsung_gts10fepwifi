#
# Copyright (C) 2025 The Android Open Source Project
#
# SPDX-License-Identifier: Apache-2.0
#

LOCAL_PATH := device/samsung/gts10fepwifi

# Enable virtual A/B OTA
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/compression.mk)

# Enable developer GSI keys
$(call inherit-product, $(SRC_TARGET_DIR)/product/developer_gsi_keys.mk)

# Configure emulated_storage.mk
$(call inherit-product, $(SRC_TARGET_DIR)/product/emulated_storage.mk)

AB_OTA_POSTINSTALL_CONFIG += \
    RUN_POSTINSTALL_system=true \
    POSTINSTALL_PATH_system=system/bin/otapreopt_script \
    FILESYSTEM_TYPE_system=erofs \
    POSTINSTALL_OPTIONAL_system=true

# Fastbootd & OTA
PRODUCT_PACKAGES += \
    android.hardware.fastboot@1.0-impl-mock \
    fastbootd \
    otapreopt_script \
    cppreopts.sh \
    update_engine \
    update_verifier \
    update_engine_sideload

# Partitions
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# Recovery additional libraries
TARGET_RECOVERY_DEVICE_MODULES += \
    libion \
    libxml2

RECOVERY_LIBRARY_SOURCE_FILES += \
    $(TARGET_OUT_SHARED_LIBRARIES)/libion.so \
    $(TARGET_OUT_SHARED_LIBRARIES)/libxml2.so

# Shipping API level (Android 15)
PRODUCT_SHIPPING_API_LEVEL := 35

# Soong namespaces
PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH)

# Vendor Boot Platform & Stock Firmware
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/prebuilts/platform/fstab.s5e8855:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/first_stage_ramdisk/fstab.s5e8855 \
    $(LOCAL_PATH)/prebuilts/platform/fstab.s5e8855:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/fstab.s5e8855 \
    $(LOCAL_PATH)/prebuilts/platform/mgfx2.0_mid.bin:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/first_stage_ramdisk/lib/firmware/sgpu/mgfx2.0_mid.bin \
    $(LOCAL_PATH)/prebuilts/platform/mgfx2.0_mid.bin:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/lib/firmware/sgpu/mgfx2.0_mid.bin \
    $(LOCAL_PATH)/prebuilts/firmware/keyboard_abov/A96G166_gts10fep.bin:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/vendor/firmware/keyboard_abov/A96G166_gts10fep.bin \
    $(LOCAL_PATH)/prebuilts/firmware/nt36532e_gts10fep_boe.bin:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/vendor/firmware/nt36532e_gts10fep_boe.bin \
    $(LOCAL_PATH)/prebuilts/firmware/nt36532e_gts10fep_boe_mp.bin:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/vendor/firmware/nt36532e_gts10fep_boe_mp.bin \
    $(LOCAL_PATH)/prebuilts/firmware/nt36532e_gts10fep_csot.bin:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/vendor/firmware/nt36532e_gts10fep_csot.bin \
    $(LOCAL_PATH)/prebuilts/firmware/nt36532e_gts10fep_csot_mp.bin:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/vendor/firmware/nt36532e_gts10fep_csot_mp.bin \
    $(LOCAL_PATH)/prebuilts/firmware/w9021_gts10fep.bin:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/vendor/firmware/w9021_gts10fep.bin
