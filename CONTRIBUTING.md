# Contributing

Test reports, ideas and pull requests are welcome. So are forks and new maintainers. The [README](README.md#contribute) lists the open tasks.

## Test a pre-release

Installation reports from Windows and macOS are especially useful: they show whether the [installation guide](docs/install.md) is correct on these systems, and which USB driver Windows needs for the bootloader. Results from daily use help too, including reports that something works.

Installation erases the phone. A spare Titan 2 Elite is recommended for testing.

1. Follow the installation guide and note anything that is unclear or wrong.
2. Try what the [README](README.md#contribute) lists under *Testing*, and what you use every day. For calls, use a second phone of your own.
3. Report with the form *Test report*, one per release and phone. Use *Bug report* for a single fault that you can describe, after a look at the open issues. Questions and experiences belong in [Discussions](https://github.com/Type10-OS/titan2elite/discussions).

Never call an emergency number for a test. Android's test emergency number mode is no substitute: the modem dials.

Issues and Discussions are public. Leave out phone numbers, names, your address, the IMEI and the serial number, and never attach a complete log or an Android bug report. The output of `adb` and `fastboot` can also contain the serial number.

## Build and test

- [docs/build.md](docs/build.md) describes the build. A full build needs a powerful computer, but many changes can be made without one.
- `scripts/test/all.sh` has to pass. It needs neither a phone nor a source tree, but Linux with `bubblewrap`, `e2fsprogs`, `git`, `openssl`, `python3`, `rsync`, `unzip`, `zip` and `zstd`. `shellcheck` is used if installed.
- For a change of the image, also run `scripts/bringup/check-user-image.sh` on it, and try it with `scripts/bringup/try-image.sh` before flashing.
- Say in the pull request what you tested, on which firmware, and what you did not test.
- The keyboard software and the calling service have [repositories of their own](README.md#build-and-layout), with their own tests.

## Rules

- One subject per commit. The message says why.
- Plain, short English in documents, comments and on the screen.
- Prefer the way Android or LineageOS already does something. Remove code rather than add it.
- Submit only work that you have the right to license. Contributions are under the MIT licence, except for the files listed under *Licence* in the [README](README.md#licence), which keep the licence given there.
- No files or excerpts from Unihertz's or MediaTek's firmware. Facts such as names, sizes and key codes are fine.
- No code or text of projects that state no licence.
- No logs or recorded data, no identifiers of a phone or a person, no signing keys. Tests use small invented values.

## Help from AI tools

If an AI tool wrote part of a change, say so in the pull request. The submitter must understand the change and is responsible for it.

Fixes that are useful beyond this phone belong in LineageOS. Its [rules for AI tools](https://github.com/LineageOS/charter/blob/main/ai-coding-assistants.md) require a review by you and the line `Assisted-by: LLM` in the commit message.
