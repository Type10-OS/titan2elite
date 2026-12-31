# Board settings of the Titan 2 Elite family. Only system is built; every other partition stays stock.

TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_VARIANT := generic

TARGET_NO_BOOTLOADER := true
TARGET_NO_KERNEL := true
TARGET_NO_RECOVERY := true

# product and system_ext are folders of system: the stock vbmeta fixes the contents of their partitions.
TARGET_COPY_OUT_PRODUCT := system/product
TARGET_COPY_OUT_SYSTEM_EXT := system/system_ext
# The vendor is stock. BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE stays unset: LineageOS then puts the types of its
# HALs into the policy of system_ext.
TARGET_COPY_OUT_VENDOR := vendor
BOARD_USES_METADATA_PARTITION := true
# Only for the link from /system/lib/modules to the modules in the stock system_dlkm.
TARGET_COPY_OUT_SYSTEM_DLKM := system_dlkm
BOARD_SYSTEM_DLKMIMAGE_FILE_SYSTEM_TYPE := erofs

BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEMIMAGE_PARTITION_RESERVED_SIZE := 33554432
TARGET_USERIMAGES_SPARSE_EXT_DISABLED := true
TARGET_USERIMAGES_USE_F2FS := true

# The stock fstab accepts a verity footer with an unknown key on system while the phone is unlocked.
# vendor/lineage-priv/keys/keys.mk sets AVB_CUSTOM_*; without it the public test key is used.
BOARD_AVB_ENABLE := true
BOARD_AVB_SYSTEM_KEY_PATH := $(or $(AVB_CUSTOM_KEY_PATH),external/avb/test/data/testkey_rsa2048.pem)
BOARD_AVB_SYSTEM_ALGORITHM := $(or $(AVB_CUSTOM_ALGORITHM),SHA256_RSA2048)
BOARD_AVB_SYSTEM_ROLLBACK_INDEX := $(PLATFORM_SECURITY_PATCH_TIMESTAMP)
BOARD_AVB_SYSTEM_ROLLBACK_INDEX_LOCATION := 1
BOARD_AVB_SYSTEM_ADD_HASHTREE_FOOTER_ARGS += --hash_algorithm sha256

# Two slots, but no update package yet.
AB_OTA_UPDATER := true
AB_OTA_PARTITIONS := system
TARGET_SKIP_OTA_PACKAGE := true

TARGET_PRODUCT_PROP += device/unihertz/titan2elite-common/product.prop
