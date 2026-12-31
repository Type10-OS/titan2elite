# Device products

The product `lineage_titan2elite` builds `system.img` for the Titan 2 Elite. All other partitions stay stock. How to build it: [docs/build.md](../../../../docs/build.md).

| Path | Contents |
|---|---|
| `titan2elite-common/` | Settings shared by all models: which partitions are built, verified boot, update engine, Bluetooth profiles, charging while the phone is off |
| `titan2elite/` | Titan 2 Elite (MT6878): names, chip, API levels and VNDK of the stock vendor, size of `super`, hotspot interfaces |
| [`vendor/t2e`](../../../vendor/t2e/README.md) | Keyboard, touch surface, display, sound, charging limit, default apps and policy |

## What the stock vendor supplies

These need nothing in the system image: the hardware features in `etc/permissions`, overlays for the always-on component, light sensor, navigation bar and Wi-Fi bands, the Bluetooth audio HAL, heap sizes, LE Audio and storage properties. There are no 32-bit libraries.

Left out on purpose:

- MediaTek's closed app for calls, and Android's services for calls over Wi-Fi: [vendor/t2e](../../../vendor/t2e/README.md#calls-over-lte)
- detection of a pick-up sensor. If the phone lists `android.sensor.pick_up_gesture`, set `config_dozePulsePickup`

## A second model

Add a directory beside `titan2elite` with `AndroidProducts.mk`, `lineage_NAME.mk`, `device.mk` and `BoardConfig.mk`; the directory and the product share `NAME`. `PRODUCT=lineage_NAME` selects it in `rom/build.sh`. All values in `titan2elite/` have to be read from the stock firmware of that model. What turns out to differ moves from the common directory to the models.

`scripts/flash-image.sh` and `scripts/bringup/user_image.py` accept only `lineage_titan2elite` until the new product, its board and its stock names are added there.

These parts of `vendor/t2e` were made for the Titan 2 Elite and have to be checked, and moved to the model if they differ:

- display geometry and density, device name
- keyboard layouts, `overlay/keyboard`, and the properties `ro.opk.*` in `t2e.mk`: touch surface, keys, key light
- the file of the touch driver in `input/t2e-tap-to-wake.rc`
- `/proc/mtk_battery_cmd` of `t2e-chargingd`, the call volume table and the vibrator node
- the calling service, whose README says how to find out whether it fits, and the policy for `agolddaemon`
