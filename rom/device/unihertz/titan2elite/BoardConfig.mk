include device/unihertz/titan2elite-common/BoardConfigCommon.mk

TARGET_BOARD_PLATFORM := mt6878

# Size of the battery picture while the phone is off. The density of the display is set in vendor/t2e.
TARGET_SCREEN_DENSITY := 300

# The stock super partition
BOARD_SUPER_PARTITION_SIZE := 9663676416
BOARD_SUPER_PARTITION_GROUPS := main
BOARD_MAIN_SIZE := 9661579264
BOARD_MAIN_PARTITION_LIST := system
