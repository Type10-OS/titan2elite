# Type10 OS, unofficial LineageOS, for the Unihertz Titan 2 Elite (MT6878)
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit_only.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)
$(call inherit-product, device/unihertz/titan2elite/device.mk)
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

# Shown in the version under About phone: 24-DATE-UNOFFICIAL-Type10-titan2elite
TARGET_UNOFFICIAL_BUILD_ID := Type10

PRODUCT_NAME := lineage_titan2elite
PRODUCT_DEVICE := titan2elite

# The stock names, which are those of the Titan 2. The vendor's teed gives brand and model to the trusted OS, and
# its KeyMint service reads the product name: other names can make existing data unreadable. The name that the user
# sees is device_name in vendor/t2e.
PRODUCT_BRAND := Unihertz
PRODUCT_MANUFACTURER := Unihertz
PRODUCT_MODEL := Titan 2

# Stock V02.00.09
PRODUCT_BUILD_PROP_OVERRIDES += \
    BuildDesc="Titan_2-user 17 CP2A.260605.016 V02.00.09 release-keys" \
    BuildFingerprint=Unihertz/Titan_2/Titan_2:17/CP2A.260605.016/V02.00.09:user/release-keys \
    DeviceName=Titan_2 \
    DeviceProduct=Titan_2
