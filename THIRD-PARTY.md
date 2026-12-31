# Third-party parts of the image

This file covers the published image, `system` for the Titan 2 Elite. For the files in this repository see [Licence](README.md#licence).

Type10 OS is an unofficial build. The image contains work by others, each part under its own licence. Nothing here limits the rights those licences give you.

## Licence texts

- **On the phone:** *Settings > About phone > Legal information*. *Third-party licences* covers the system and its modules (APEX), *System WebView licenses* the web engine, and Plektra lists its own parts in the app.
- **Here:** [MIT](LICENSE) for the files of this project, [Apache-2.0](LICENSES/Apache-2.0.txt) for most of Android, LineageOS and microG. The source archive holds the texts of the parts under the GPL, LGPL, MPL and EPL.

## Source code

Each release page has these files next to the image. They stay there as long as the image does.

| File | Content |
|---|---|
| `sources.tar.zst` | Complete source of the parts below at the commits used, except where the table names another place |
| `Plektra-26.12-source.tar.gz` | Source of Plektra, from its release |
| `build-manifest.xml` | Commit of every Android and LineageOS project in the image. For one with patches, the commit that `rom/apply-patches.sh` makes. Also in the image, as `/product/etc/build-manifest.xml`; the release notes name any difference |

How to build and install them is in [docs/build.md](docs/build.md) and [docs/install.md](docs/install.md). The projects in `sources.tar.zst` are unchanged; the changes to Android and LineageOS are in `rom/patches/`.

| Part | Licence | Origin |
|---|---|---|
| bash, nano, rsync | GPL-3.0-or-later | LineageOS, `android_external_*` |
| Etar calendar | GPL-3.0 | LineageOS, `android_packages_apps_Etar` |
| Plektra 26.12, unchanged APK | GPL-3.0 | [pkb-rocks/plektra](https://github.com/pkb-rocks/plektra/releases/tag/v26.12) |
| htop, ntfs-3g, e2fsprogs, exfatprogs, gptfdisk | GPL-2.0, some "or later" | LineageOS |
| ethtool, f2fs-tools, erofs-utils, iptables, iproute2, dnsmasq, iputils, bpftool, Android's BPF programs | GPL-2.0, partly with other licences | Android |
| OpenJDK classes and debugger libraries in the Android runtime | GPL-2.0 with Classpath exception | Android and LineageOS: `libcore`, `art`, `external/oj-libjdwp` |
| elfutils, libexif, fec, libfuse, libnl, libsepol | LGPL-2.1 or LGPL-3.0, partly with GPL | Android |
| libexif, libnl and Eigen once more, in the VNDK 34 module: ready-made libraries of Android 14 | LGPL-2.1 and MPL-2.0 | Android, branch `android14-gsi`. In the archive under `vndk-34/` |
| Hyphenation patterns | By language, among them LGPL-2.1 and MPL-1.1 | Android |
| Eigen | MPL-2.0 | Android |
| Cronet, in the tethering module; parts of it | MPL-1.1 and MPL-2.0 | [Android](https://android.googlesource.com/platform/external/cronet), at the commit in `build-manifest.xml` |
| libchrome, one file from NSPR | MPL-1.1, GPL-2.0-or-later or LGPL-2.1-or-later | [Android](https://android.googlesource.com/platform/external/libchrome), at the commit in `build-manifest.xml` |
| JUnit, in `uiautomator` and AvatarPicker | EPL-1.0 | Android |
| dav4jvm, in Seedvault | MPL-2.0 | [bitfireAT/dav4jvm](https://github.com/bitfireAT/dav4jvm), commit `adac14` |
| FFmpeg and parts of Blink, in WebView | LGPL-2.1 | [Chromium 159.0.8154.80](https://chromium.googlesource.com/chromium/src/+/refs/tags/159.0.8154.80), with [LineageOS' patches](https://github.com/LineageOS/android_external_chromium-webview_patches/tree/cdfc8e729874376d938f31d264ac8df0578f258b) |

## Other parts with conditions of their own

| Part | Licence |
|---|---|
| microG Services and Companion 0.3.19.252432 | [Apache-2.0](https://github.com/microg/GmsCore/tree/v0.3.19.252432), copyright microG Project Team. Repacked without compression, code unchanged |
| AAC codecs | Two licences of Fraunhofer, for FDK AAC and for the Extended HE-AAC encoder. They grant no patent licence. The complete source, `external/aac`, is in `sources.tar.zst` |
| DNG SDK | "This product includes DNG technology under license by Adobe Systems Incorporated." |
| Fonts | SIL Open Font License 1.1 or Apache-2.0 |
| Root certificates | Published by their issuers, taken from Android |
| Jellyfin symbol in Twelve | CC BY-SA 4.0, Jellyfin contributors |

[Plasma Mobile Sounds](https://invent.kde.org/devinlin/plasma-mobile-sounds), converted by LineageOS:

| Licence | Sounds |
|---|---|
| [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Arp, Unfamiliar (Shell Raiser); Crunch, Machine, Morning Rush, Progressive (Neyrax); Errand, Spatial, Wubstep, Blip, Pointed (Axel Lopez); Gentle, Wink (Derek Lin) |
| [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) | Elevated, Nightlights, Revelation (nesdood007); Slowly (kde-qnebra) |
| [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) | Glazed, Lightly, Miniature, On The Way, Awaken, Doorbell (Ivan Kiselyov) |

## Not included

The image contains no kernel, no firmware and no program of Unihertz or MediaTek. These stay on the phone as Unihertz delivered them. It contains no Google apps and is not certified by Google.

So that the stock vendor software works, the image reports the model name and the build fingerprint of Unihertz's firmware.

## Names

Android is a trademark of Google LLC. LineageOS, Unihertz, Titan, MediaTek, microG, Plektra and all other names belong to their owners. They are used only to say what the image contains and which phone it is for. None of the owners has approved or supports this build.
