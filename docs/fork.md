# Make your own version

Forks of Type10 OS are welcome and need no permission. This page lists the files to change for a version under another name. [build.md](build.md) explains how to build the system, [release.md](release.md) how to publish it.

## Change the system

| To change | Edit |
|---|---|
| Apps that are included | `PRODUCT_PACKAGES` in `rom/vendor/t2e/t2e.mk`. The versions of Plektra and microG are in `rom/vendor/t2e/fetch-prebuilts.sh` |
| Apps of LineageOS that are left out | `rom/vendor/t2e/config/removed-packages` |
| Settings after the first start | `rom/vendor/t2e/overlay/settings-defaults` |
| Other defaults of Android | The other folders in `rom/vendor/t2e/overlay` |
| Keys that can be assigned a function, and the keyboard diagram in the settings | `rom/vendor/t2e/overlay/keyboard` |
| Key layouts | `rom/vendor/t2e/input`, and the properties `ro.opk.*` in `rom/vendor/t2e/t2e.mk` |
| Android itself | `rom/patches`, with one folder for each project of the source tree |

## Before you publish it

- **Name.** Put your own in `TARGET_UNOFFICIAL_BUILD_ID` in `rom/device/unihertz/titan2elite/lineage_titan2elite.mk`, and in the file name that `scripts/release/pack.sh` and `scripts/test/test_release.py` use.
- **Signing keys.** [Make your own](build.md#signing-keys). A phone accepts an update only with the same keys, so moving to your version erases it once.
- **Privacy page.** Adapt [PRIVACY.md](../PRIVACY.md), and set its address in `rom/vendor/t2e/t2e.mk` and `rom/vendor/t2e/overlay/setupwizard`.
- **The other two projects.** If you also change the keyboard software or the calling service, enter your repositories in `rom/type10_manifest.xml`.
- **Documents and report forms.** Replace the name and the links.
- **Licences.** Keep all copyright and licence notices, and publish the source archives next to each image. [THIRD-PARTY.md](../THIRD-PARTY.md) has the list.
- **GitHub.** Issues are off in a new fork, and Discussions too. Turn them on if you want reports, because the documents link to both.

Some values must stay as they are once an image is in use: see [What must never change](build.md#what-must-never-change).
