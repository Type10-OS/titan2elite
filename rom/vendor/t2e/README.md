# vendor/t2e

Additions of Type10 OS for the Titan 2 Elite to LineageOS 24.0. `rom/install-vendor.sh TREE` copies this directory into the source tree and downloads the pinned APKs, which git ignores.

| Path | Contents |
|---|---|
| `input/` | `TitanKey` layout, character map and device configuration; layout of the power and programmable keys; configuration of the display's touchscreen; list that hides the raw keyboard surface from Android; double tap to wake |
| `keyboard/` | Key layout that keeps the printed Alt symbols in every language; *Tall screen* |
| `overlay/` | Display geometry, first-boot settings, second rear lens in the camera app, keys, their functions and their drawing, charging control, refresh rate settings, always-on display, aspect ratio of apps, address of the privacy policy, choice of the calling service, no merging of calls over LTE for some operators |
| `charging/` | Service that stops and resumes charging for LineageOS' charging control |
| `audio/` | Wider call volume range: a script changes a copy of the vendor's table at each start |
| `vibrator/` | Open vibrator service, off by default. See [Open vendor services](#open-vendor-services) |
| `microg/`, `plektra/` | microG Services and Companion; keyboard input method |
| `config/` | Leaves the LineageOS updater and `unrar` out of the image |
| `sepolicy/` | Policy for the daemons, *Tall screen* and the bind mounts |

## Keyboard

Swipe gestures on the keys, key shortcuts, the keyboard backlight and their settings in *Settings > System > Keys & gestures* come from [open-physical-keyboard](https://github.com/Type10-OS/open-physical-keyboard), which is at `packages/apps/OpenPhysicalKeyboard` in the source tree. Its documentation covers their behaviour and the configuration for each phone model. The configuration for this phone is in `t2e.mk` (`ro.opk.*`), `input/`, `overlay/keyboard` and `sepolicy/private/genfs_contexts`:

| | On this phone |
|---|---|
| Side key | The programmable key, code 249 on `mtk-pmic-keys` |
| Fn, Sym | Codes 251 and 253 |
| Key handler | `overlay/lineage` lists it next to LineageOS' own. If it cannot be loaded, `logcat -s WindowManager` says so and all keys stay as they are |
| Own function | [Tall screen](#tall-screen) |
| Surface | `touchPad`, 1080 x 600 units, 16 per millimetre |
| Key light | Levels 11 to 100, and 20 with the darkest display. Below 11 the driver turns the light off |

The stock driver `kb_touchpad` turns the surface off while a key is pressed and for a moment after its release. It then reports a finger that stayed on the keys only once it has been lifted. No setting can change this without another driver.

### Buttons

*Settings > System > Buttons* sets what Home, Back and the *Programmable key* do, unless *Keys & gestures* gives that press a function. `overlay/lineage` lists the keys and holds the defaults of the programmable key; LineageOS has `config_longPressOnHomeBehavior`, `config_doubleTapOnHomeBehavior` and `config_longPressOnBackBehavior` for the others. A changed default applies until the user has picked an action.

`input/mtk-pmic-keys.kl` makes the programmable key Android's assistant key, so apps do not see it, and a press does not keep the display on. By default it does nothing.

### Key layout

Android normally picks a layout by the language of the input method, and its layouts replace whole keys, so the Alt symbols of `TitanKey.kcm` disappear. `keyboard/res/xml/keyboard_layouts.xml` declares a layout for `TitanKey` by vendor and product ID, which wins for every language and leaves `TitanKey.kcm` as it is. The letters of both files have to be the same.

## Display

- **Refresh rate.** `overlay/settings` shows LineageOS' *Peak refresh rate* and *Minimum refresh rate* in *Settings > Display*.
- **HDR.** The vendor's display file sets the brightness for HDR content. HDR photos also need `rom/patches/frameworks/base/0006`.
- **Smart cover.** The switch writes `lid_behavior` in the global settings: with 1, closing the cover turns the display off and locks. `config_lidControlsSleep` in `overlay/framework` sets 1 on the first boot. Opening the cover turns the display on with either value.

### Tap to wake

*Settings > Display > Tap to wake*, off by default.

- **Display off.** The power HAL of the vendor ignores the setting. A patch in `rom/patches/frameworks/base` also sets `sys.t2e.double_tap_to_wake`, and `input/t2e-tap-to-wake.rc` writes that to `fts_gesture_mode` of the display's touch driver (`FT3383.ko`). The driver then keeps the touch controller on while the display is off, and sends `KEY_WAKEUP`. It ignores changes while the display is off.
- **Always-on display.** The driver sends touches and no `KEY_WAKEUP`; SystemUI recognises the two taps. Android's input reader turns a touchscreen off when the display is not in the state `ON`; `input/fts_ts.idc` keeps it on (`touch.enableForInactiveViewport`).
- **In a pocket.** *Prevent accidental wake-up*, on by default, is LineageOS' check of the proximity sensor. LineageOS checks `KEY_WAKEUP` only; a patch in `rom/patches/frameworks/base` adds the typing keys and the two taps in the always-on display. If the sensor does not answer within half a second (`config_proximityCheckTimeout` in `overlay/lineage`), the display turns on anyway. While the phone rings there is no check.
- **In a call.** Because of `touch.enableForInactiveViewport`, Android does not cancel a touch in progress when the proximity sensor turns the display off; by the code it can count as a tap. This is not tested.
- **Battery.** The touch controller stays on with the display off, and the driver keeps the processor awake for 20 seconds after each gesture it recognises. The cost is not measured.

### Always-on display

*Settings > Display > Always-on display*, off by default. It is Android's own implementation, with values in `overlay/framework` and `overlay/systemui`:

- **Low-power state.** With `doze_display_state_supported` Android puts the display into the state `DOZE`, and the driver of the panel (`panel-VTDR6130A.ko`) switches the panel to its low-power mode. Without the value the display stays fully on.
- **No suspended state.** `doze_suspend_display_state_supported` has to stay false: in `DOZE_SUSPEND` the display controller is off, and the picture disappears when Android goes there directly.
- **Redraw.** The display driver switches the panel without sending a picture. A patch in `rom/patches/frameworks/native` redraws the display once after the switch.
- **Battery.** The display driver holds a wake lock in `DOZE`, so the processor idles but does not suspend. The cost is not measured.
- **Brightness.** `config_screenBrightnessDozeFloat` applies until the low-power state begins. There the driver uses one fixed level of the panel. The switch to dim the display (`doze_always_on_dim` in the secure settings, off by default) draws Android's black layer over the picture, with the opacity `config_doze_dim_scrim_opacity`. Notifications are not dimmed, because the layer would take the taps on them.

### Aspect ratio of single apps

*Settings > Apps > Aspect ratio*, for apps that do not fit the display. From its next start the app gets the middle of the display at full height: 16:9, 3:2 or 4:3. The rest stays black. Split screen ignores the choice.

Android has this for displays at least 600 dp wide. `overlay/framework` turns it on, `overlay/settings` lists the ratios, and a patch in `rom/patches/frameworks/base` makes the choice work on this display. `system_server` sets `sys.opk.app_columns` to the first column of the app and the one after its last, so that swipes on the keys start inside the app.

### Tall screen

*Tall screen* is available as a Quick Settings tile, which is not added by default, and as a function that can be assigned to a key. It narrows the whole display to the middle 675 of the 1080 columns, as `wm size 675x1200` does, and sets `persist.opk.display.width`, so that swipes on the keys start inside the picture.

The tile, the key or a restart end it: `TallScreenTile` restores the display before the phone is unlocked. If all fail, use `adb shell wm size reset`.

## Calls over LTE

[open-mediatek-ims](https://github.com/Type10-OS/open-mediatek-ims), in the tree `packages/services/OpenMediatekIms`, takes the place of MediaTek's closed `com.mediatek.ims`, which may not be redistributed. Its README says what works and what does not, also about emergency calls.

- **Choice.** `overlay/telephony` names the service. The feature `android.hardware.telephony.ims` comes from the stock vendor.
- **Operators.** Android allows VoLTE only if the carrier configuration does, and its default is no. `persist.dbg.volte_avail_ovr` in `t2e.mk` allows it with every operator. The user's VoLTE switch works as usual.
- **Conference calls** over LTE are not offered for operators with `allow_hold_call_during_emergency_bool` = false, because Android could not dial an emergency call while calls are being merged. `overlay/carrierconfig` lists them. Conferences over 2G and 3G are not affected.
- **Calls over Wi-Fi** are not possible, so no setting offers them. The image leaves out Android's two services for them, `Iwlan` and `QualifiedNetworksService`.

## Charging limit

*Settings > Battery > Charging control*, off by default. LineageOS decides when to stop, and `t2e-chargingd` writes the switch of MediaTek's charger driver, `/proc/mtk_battery_cmd/current_cmd`.

- **At the limit** the charger's input stays on, so by the driver's source the phone runs from USB power. Stock uses `/sys/charger_sys/charger_sys`, which also cuts the input to 100 mA and so drains the battery.
- **If the service stops,** the phone charges without a limit until the next restart. If it never starts, the page is missing; the patch in `rom/patches/lineage-sdk` keeps Android from waiting for it.
- The limit does not apply while the phone is off. The protection against heat, cold and overvoltage works as before, whatever the setting.

## Open vendor services

A service here replaces a closed one of the vendor while the vendor partition stays as it is. `vibrator/t2e-vibrator.rc` is the pattern:

- Before the class `hal` starts, init stops the vendor's service if the property is 1, and later starts the open one. Both register the same names, so only one is started. Init rejects `override` for a vendor service in these files.
- The open one is `oneshot`. When it ends for any reason, or cannot start, init starts the vendor's until the next restart.
- It implements the version in the vendor's VINTF manifest, whose entry stays valid, and gets no entry of its own. It reports no ID, capability or effect that the vendor's lacks: Android reads them once per start, and the vendor's service may take over later.
- It has its own SELinux domain with the server attribute of that HAL and the nodes it needs.

| Property | Replaces | State |
|---|---|---|
| `persist.t2e.vibrator` | `android.hardware.vibrator-service.mediatek` | Not tested |

`adb shell setprop persist.t2e.vibrator 1` and a restart switch to it; 0 switches back at once.
