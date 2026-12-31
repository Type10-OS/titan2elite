# Additions for the Titan 2 Elite, inherited by device/unihertz/titan2elite-common.

# Swipes on the keys, key light, functions of keys and their settings
$(call inherit-product, packages/apps/OpenPhysicalKeyboard/keyboard.mk)

# Keyboard input, the raw keyboard surface, Tall screen
PRODUCT_PACKAGES += \
    TitanKey.idc \
    TitanKey.kcm \
    TitanKey.kl \
    excluded-input-devices.xml \
    mtk-pmic-keys.kl \
    T2eKeyboard

# Double tap to wake
PRODUCT_PACKAGES += \
    fts_ts.idc \
    t2e-tap-to-wake.rc

# The phone as the keyboard software sees it, see docs/port.md in OpenPhysicalKeyboard
PRODUCT_SYSTEM_EXT_PROPERTIES += \
    ro.opk.input.keyboard=TitanKey \
    ro.opk.input.touchpad=touchPad \
    ro.opk.input.side_keys=mtk-pmic-keys \
    ro.opk.input.touchscreen=fts_ts \
    ro.opk.key.side=249 \
    ro.opk.key.fn=251 \
    ro.opk.key.quiet=253 \
    ro.opk.display.width=1080 \
    ro.opk.display.height=1200 \
    ro.opk.touchpad.height=600 \
    ro.opk.touchpad.units_per_mm=16 \
    ro.opk.backlight.node=/sys/devices/platform/keypad_led/keyled_brightness \
    ro.opk.backlight.min=11 \
    ro.opk.backlight.dimmest=20 \
    ro.opk.backlight.max=100

# Display geometry, desktop mode off, first-boot settings, second rear lens, keys and their functions,
# charging control, refresh rate entries, privacy policy, always-on display, aspect ratio of apps
PRODUCT_PACKAGES += \
    T2eApertureOverlay \
    T2eFrameworkOverlay \
    T2eKeyboardOverlay \
    T2eLineageOverlay \
    T2eLineagePartsOverlay \
    T2eSettingsDefaultsOverlay \
    T2eSettingsOverlay \
    T2eSetupWizardOverlay \
    T2eSystemUiOverlay

# Charging limit: the service behind Battery > Charging control
PRODUCT_PACKAGES += \
    t2e-chargingd

# Stock density; the vendor default (360) is too large for 1080x1200.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.sf.lcd_density=300

# Calls over LTE, with every operator: Android's default is to refuse them unless the carrier configuration says
# otherwise. No video calls: the stock vendor turns them on for its radio service, and OpenMediatekIms has none.
# T2eCarrierConfigOverlay: no offer to merge calls for operators with which OpenMediatekIms refuses it.
PRODUCT_PACKAGES += \
    OpenMediatekIms \
    T2eCarrierConfigOverlay \
    T2eTelephonyOverlay
PRODUCT_PRODUCT_PROPERTIES += \
    persist.dbg.volte_avail_ovr=1 \
    persist.vendor.vilte_support=0

# Privacy policy of Type10 OS. That of LineageOS does not cover this build. A fork puts its own address here and in
# overlay/setupwizard.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.lineagelegal.url=https://github.com/Type10-OS/titan2elite/blob/main/PRIVACY.md

# Wider call volume range
PRODUCT_PACKAGES += \
    t2e-call-volume \
    t2e-call-volume.rc

# Open replacements for closed vendor services, each off until its property is 1
PRODUCT_PACKAGES += \
    t2e-vibrator

# Bluetooth audio through the system HAL instead of the vendor's offload path
PRODUCT_PRODUCT_PROPERTIES += \
    persist.bluetooth.a2dp_offload.disabled=true \
    persist.bluetooth.bluetooth_audio_hal.disabled=false \
    ro.bluetooth.a2dp_offload.supported=false

# 25 media volume steps; no NFC capability request
PRODUCT_PRODUCT_PROPERTIES += \
    ro.config.media_vol_default=8 \
    ro.config.media_vol_steps=25 \
    ro.nfc.get_caps_supported=false

# USB file transfer without kernel AIO
PRODUCT_PRODUCT_PROPERTIES += \
    sys.usb.ffs.aio_compat=true

# Physical keyboard input method
PRODUCT_PACKAGES += \
    Plektra

# microG without an app store. WITH_GMS stays unset: vendor/lineage would then
# also add F-Droid.
PRODUCT_PACKAGES += \
    FakeStore \
    GmsCore

# No over-the-air updater, no unrar
PRODUCT_PACKAGES += \
    t2e-removed-packages

# Licence texts that Android's own notice file leaves out, from scripts/release/notices.py. Settings shows both.
ifneq ($(wildcard vendor/t2e/NOTICE.xml.gz),)
PRODUCT_COPY_FILES += vendor/t2e/NOTICE.xml.gz:$(TARGET_COPY_OUT_PRODUCT)/etc/NOTICE.xml.gz
endif

SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += vendor/t2e/sepolicy/private
