# Release

How to make a release of Type10 OS, from the source tree to the download page. The complete process has not been tested yet; corrections to this guide are welcome.

`R` is `rom/` of this repository, `T` the source tree, `KEYS` the directory with the [signing keys](build.md#signing-keys), `P=$T/out/target/product/titan2elite`. Build from one commit without local changes. The source has to be public by the time of the release, including the revisions in `rom/type10_manifest.xml`. The tag can be on a later commit if only documents, comments and `scripts/release/` have changed since the build, here and in the projects of `rom/type10_manifest.xml`; the release notes then say so.

## Once

- Keys for apps and image, and [payload keys](build.md#signing-keys) for the APEX files. Encrypted copies in two places, and a test that they can be read back.
- On GitHub: *immutable releases*, *private vulnerability reporting* and *Discussions* on.
- [PRIVACY.md](../PRIVACY.md) must open on GitHub: *Settings* and the setup assistant link to it. A fork sets its own address in `rom/vendor/t2e/t2e.mk` and `rom/vendor/t2e/overlay/setupwizard`.

## 1. Build

1. Sync, patch and install as in [build.md](build.md#steps). The security patch must not be older than that of the last release.
2. Get `Plektra-VERSION-source.tar.gz` from the [release](https://github.com/pkb-rocks/plektra/releases) of the version in `rom/vendor/t2e/fetch-prebuilts.sh`, and compare its SHA-256 with the list there.
3. Build twice, because the licence texts are made from a finished build:

```sh
export VARIANT=user KEYS
$R/build.sh $T installclean      # otherwise files of older builds stay in the image
$R/build.sh $T
$R/../scripts/release/notices.py $T lineage_titan2elite titan2elite Plektra-VERSION-source.tar.gz $T/vendor/t2e/NOTICE.xml.gz
$R/build.sh $T selinux_policy
$R/build.sh $T
```

`notices.py` may name `system/ca-certificates`, `external/chromium-webview` and `build-manifest.xml` as without a text. Anything else needs one: find its licence before you go on. If a new part is under the GPL, LGPL, MPL or EPL, add it to `scripts/release/sources.sh` and to `THIRD-PARTY.md`.

## 2. Check

```sh
VENDOR=... $R/../scripts/bringup/check-user-image.sh $P/system.img | tee check.log
$R/../scripts/test/all.sh
```

The log has to end with `0 warnings` and `PASSED`. It is valid for this one file. Any change of the image means starting again at step 1.

## 3. Try it on a phone

1. Start the image next to the installed system with `scripts/bringup/try-image.sh`.
2. Install it by [install.md](install.md), word for word: as an update from the last release, and after a large change also as a first install.
3. Try by hand: a call in both directions, a text message, mobile data, airplane mode on and off, Bluetooth, GPS, NFC, cameras, fingerprint, an alarm.

Never call an emergency number. List failed and untested items in the release notes in general terms, without dates, names, operators or identifiers.

## 4. Pack

```sh
$R/../scripts/release/pack.sh $T $P/system.img check.log Plektra-VERSION-source.tar.gz release
```

It refuses an image without a clean `check.log`, an image built from other revisions than those in `rom/type10_manifest.xml`, source that differs from the commits in the image, and a ZIP that is too large for GitHub. It fetches some source from Google, so it needs the network. `release/` then holds:

| File | Content |
|---|---|
| `Type10-OS-VERSION-DATE-titan2elite.zip` | `system.img` |
| `sources.tar.zst`, `Plektra-VERSION-source.tar.gz` | Source of the parts whose licence asks for it |
| `build-manifest.xml` | Commit of every Android and LineageOS project in the image |
| `SHA256SUMS` | Checksums of these files |

## 5. Publish

1. Push the commit that was built and, if the tag goes on a later one, that commit too.
2. Write `notes.md`: the tag, build number and SHA-256 that `pack.sh` printed, security patch, firmware tested, whether an update keeps apps and data, what works, and what is still open: known issues and what was not tested, emergency calls included. Nothing in it may identify a person or a phone.
3. Make a draft with every file; `COMMIT` is the commit for the tag. Nothing can be added after publishing:

```sh
gh release create TAG --repo Type10-OS/titan2elite --target COMMIT --draft --prerelease --title "Type10 OS TAG" --notes-file notes.md release/*
```

4. Download the ZIP from the draft, unpack it, and compare both checksums.
5. Publish it as a *pre-release*. Remove the pre-release label once testers have installed it using only the guide and reported no serious faults; the files and the tag stay unchanged.

## Afterwards

- The source archives stay for as long as the image is offered. Withdraw both together.
- An update has the same keys, a new build number and no older security patch, and goes through all steps again.
- Check compatibility with new Unihertz firmware as soon as it is released. The installation guide names the tested versions.
- Bring the installation page of https://type10.org up to date with [install.md](install.md). The README of the site lists what to compare.
