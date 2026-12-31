# Type10 OS

Open-source Android 17 for the Unihertz Titan 2 Elite, a phone with a physical keyboard. Type10 OS is an unofficial build of LineageOS 24.0 without Google apps. It adds swipe gestures and shortcuts on the keys, and replaces MediaTek's closed calling app with an open one.

## Install

Download the image from the [release page](https://github.com/Type10-OS/titan2elite/releases). Installation needs a Titan 2 Elite with firmware V02.00.09 and a computer with Windows, macOS or Linux:

1. Turn on *OEM unlocking* and *USB debugging* on the phone, and unpack the image and Google's platform-tools on the computer.
2. Unlock the bootloader. This erases the phone.
3. Write the image and restart.

The **[installation guide](docs/install.md)** has the commands, updates, the return to the stock system, and the known limits. Installation is at your own risk.

## What works

- **Phone:** 4G calls with hold, call waiting and conferences (experimental, can depend on the operator), text messages, mobile data
- **Keyboard:** typing with [Plektra](https://github.com/pkb-rocks/plektra), swipe gestures, key shortcuts, backlight
- **Connectivity:** Wi-Fi, hotspot, Bluetooth audio, NFC (antenna at the camera bump)
- **Camera:** front camera, both rear cameras, HDR photos
- **Display and system:** fingerprint reader, always-on display, tap to wake, split screen, aspect ratio per app

This is a pre-release. Most of these features were tested on earlier builds.

[microG](https://microg.org) replaces Google's services. Device registration, push messages and device attestation are off by default. Banking and payment apps may refuse to run.

## Contribute

Open tasks, in no particular order. Questions and plans belong in [Discussions](https://github.com/Type10-OS/titan2elite/discussions).

**Testing**, with a [test report](CONTRIBUTING.md#test-a-pre-release):

- [Installation](docs/install.md) from Windows and macOS, and unlocking with firmware V02.00.09
- GPS, dual SIM, sensors other than the proximity sensor, infrared transmitter, FM receiver, and the open vibrator service, which is off by default
- Handover of an ongoing call from LTE to 3G

**Features:**

- Wi-Fi calling, including emergency calls, and video calls, in [open-mediatek-ims](https://github.com/Type10-OS/open-mediatek-ims)
- eSIM profile management, an FM radio app, over-the-air updates

**Known issues:**

- The camera preview can flash green when it starts or switches cameras, mostly in video mode.
- The NFC chip sometimes resets; NFC then restarts by itself.
- Mobile data can connect without loading pages on some networks: see [Help](docs/install.md#mobile-data-is-on-but-pages-do-not-load).

**Code review:** emergency calls are not verified. The code that handles them in open-mediatek-ims has only been tested against a simulated radio; reviews are welcome. Never call an emergency number for a test.

[CONTRIBUTING.md](CONTRIBUTING.md) covers building, testing and pull requests.

## Approach

The image replaces only the `system` partition. Unihertz's signed `vbmeta` covers the kernel and vendor partitions, and no kernel source from Unihertz is known, so both stay stock. The aim is to replace closed parts one at a time.

The image reports the model "Titan 2" and the build fingerprint of Unihertz's firmware, because the stock vendor software needs them.

## Build and layout

[docs/build.md](docs/build.md) describes how to build a signed image from source. A build needs about 400 GB of disk space and takes many hours.

| Path | Content |
|---|---|
| [docs/install.md](docs/install.md) | Installing a release, updating, returning to stock |
| [docs/build.md](docs/build.md) | Building, signing, checking and installing your own image |
| [docs/fork.md](docs/fork.md) | Changing the system and publishing your own version |
| [docs/release.md](docs/release.md) | Making a release |
| [docs/device.md](docs/device.md) | Hardware, bootloader and firmware facts |
| `rom/` | The LineageOS build: manifest, patches, scripts, [vendor/t2e](rom/vendor/t2e/README.md) with the additions for this phone, and [device](rom/device/unihertz/titan2elite-common/README.md) with the product |
| `scripts/` | Flashing and firmware tools; `bringup/` checks and tries an image, `release/` makes the files of a release, `test/` holds the tests |
| [THIRD-PARTY.md](THIRD-PARTY.md) | Licences and sources of the image |

Two components are kept in separate repositories so that they can be used on other phones: [open-physical-keyboard](https://github.com/Type10-OS/open-physical-keyboard), swipe gestures, key shortcuts and backlight, and [open-mediatek-ims](https://github.com/Type10-OS/open-mediatek-ims), calls over LTE. `rom/type10_manifest.xml` names the versions used here.

Package names, properties and paths use the technical name `t2e`.

## Maintenance

New maintainers and forks are welcome. The build is not tied to specific machines or signing keys: each builder signs with their own. Switching a phone to an image signed with different keys requires erasing its data. See [CONTRIBUTING.md](CONTRIBUTING.md) and, for vulnerabilities, [SECURITY.md](SECURITY.md).

Much of the code and text was written with AI tools.

## Licence

[THIRD-PARTY.md](THIRD-PARTY.md) covers the image: the licences of its parts and where their source is. Each release page has the source archives next to the image. Anyone who redistributes the image must also provide these source archives.

The files of this repository are under the [MIT licence](LICENSE), except these files under [Apache-2.0](LICENSES/Apache-2.0.txt):

| Files | Origin |
|---|---|
| `rom/patches/` | Changes to Android and LineageOS. `frameworks/av/0002` is modelled on a patch by Pierre-Hugues Husson (TrebleDroid) |
| `rom/device/unihertz/titan2elite-common/titan2elite-charger.rc` | Example in Android's documentation, adapted |
| `rom/vendor/t2e/vibrator/` | Derived from Android |

Downloaded at build time and not part of the repository:

| Project | Licence |
|---|---|
| LineageOS | Mostly Apache-2.0; see each project |
| [open-physical-keyboard](https://github.com/Type10-OS/open-physical-keyboard) | MIT; its patches Apache-2.0 |
| [open-mediatek-ims](https://github.com/Type10-OS/open-mediatek-ims) | MIT |
| Plektra | GPL-3.0 |
| microG | Apache-2.0 |

Type10 OS is not affiliated with LineageOS, Unihertz or TYPE10 Media GmbH, nor with MediaTek, Google, microG, TrebleDroid or Plektra, and none of them supports it. Android is a trademark of Google LLC. All names and trademarks belong to their owners and are used only to describe what this project works with.
