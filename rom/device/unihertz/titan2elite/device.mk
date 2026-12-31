# What depends on the chip and the stock vendor of this model.

# ro.product.first_api_level and ro.board.first_api_level of the stock vendor
PRODUCT_SHIPPING_API_LEVEL := 35
BOARD_SHIPPING_API_LEVEL := 34

# A vendor of API level 34 needs its VNDK and the HIDL services. Stock ships them too.
PRODUCT_EXTRA_VNDK_VERSIONS := 34
PRODUCT_PACKAGES += \
    android.hidl.allocator@1.0-service \
    android.hidl.memory@1.0-impl \
    hwservicemanager \
    wificond

PRODUCT_PACKAGES += \
    Titan2EliteTetheringOverlay

PRODUCT_SOONG_NAMESPACES += \
    device/unihertz/titan2elite

$(call inherit-product, device/unihertz/titan2elite-common/common.mk)
