# Security

Report vulnerabilities privately on GitHub: *Security* tab, *Report a vulnerability*. Do not open a public issue. Name the release or commit, the firmware and how to reproduce the problem. Leave out phone numbers, the IMEI and the serial number.

Fixes go into the main branch and the next release.

- Problems in LineageOS or Android itself: report them to [LineageOS](https://lineageos.org) or [Google](https://source.android.com/docs/security/overview/updates-resources).
- The kernel, the vendor partition and the firmware are Unihertz's. This project cannot fix them.
- The bootloader has to stay unlocked. Anyone with physical access to the phone can therefore write another system image. This is a known limitation.
