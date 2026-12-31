# Product settings of the Titan 2 Elite family.

PRODUCT_USE_DYNAMIC_PARTITIONS := true
PRODUCT_USE_DYNAMIC_PARTITION_SIZE := true

# Only system is built. The stock vbmeta stays; it holds the digests of the other partitions.
PRODUCT_BUILD_SUPER_PARTITION := false
PRODUCT_BUILD_SYSTEM_DLKM_IMAGE := false
PRODUCT_BUILD_VBMETA_IMAGE := false

# Keeps the stock first-stage init from mounting the stock product and system_ext over those of the image.
PRODUCT_PACKAGES += \
    gsi_skip_mount.cfg

# update_verifier marks a started slot as good.
PRODUCT_PACKAGES += \
    update_engine \
    update_verifier

# Lets Messages, Contacts and the SIM toolkit receive broadcasts before they are opened for the first time.
PRODUCT_PACKAGES += \
    initial-package-stopped-states-aosp.xml

# Rescue mode restarts after repeated crashes, but does not send the phone to recovery with an offer to erase it.
# In a trial start through DSU that offer would concern the data of the installed system.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.config.crashrecovery.disable_factory_reset=true

PRODUCT_PACKAGES += \
    Tag \
    titan2elite-charger.rc

PRODUCT_ENABLE_UFFD_GC := true
PRODUCT_MAX_PAGE_SIZE_SUPPORTED := 16384
PRODUCT_NO_BIONIC_PAGE_SIZE_MACRO := true
$(call inherit-product, $(SRC_TARGET_DIR)/product/window_extensions.mk)

# Keeps the overlays of LineageOS as packages in product. Compiled in, they would lose to the stock vendor's.
PRODUCT_ENFORCE_RRO_TARGETS := *

PRODUCT_SOONG_NAMESPACES += \
    device/unihertz/titan2elite-common

# Keyboard, touch surface, display, sound, charging, default apps and policy
$(call inherit-product, vendor/t2e/t2e.mk)
