# Source and reproduction notes — POC v10

This is a source snapshot for the experimentally tested package, not a supported build system.

## Pinned inputs

- Kodi / eARC PR base: `fcb9eae8e1cbda6327230b70a2942eafcaed74f5` from [Redgrave961/xbmc](https://github.com/Redgrave961/xbmc/commit/fcb9eae8e1cbda6327230b70a2942eafcaed74f5).
- Original FEL converter: [josippapez/dts_restore_plus](https://github.com/josippapez/dts_restore_plus/tree/HEAD/webos25/restore/src), original C blob `b19e12369704bad1b9fb5d021d7e594e6462b5c0`. The modified source and original header are included here.
- SDK: [openlgtv/buildroot-nc4 release 2026.11-webos](https://github.com/openlgtv/buildroot-nc4/releases/tag/2026.11-webos), archive `arm-webos-linux-gnueabi_sdk-buildroot-x86_64.tar.gz`, SHA-256 `6037927d651a0ee7721337af5ee23f015cde5cfac298cd457db9d5f3df6c56f6`.
- Jailer Fix add-on: [mariotaku/kodi.addon.webos-jailer-fix at 4d8c129cb2386a33f97d6a3c4195774c68e699c5](https://github.com/mariotaku/kodi.addon.webos-jailer-fix/tree/4d8c129cb2386a33f97d6a3c4195774c68e699c5).
- webOS CLI: `@webos-tools/cli@3.2.6`.
- Original build: 27 December 2026, Ubuntu 24.04 GitHub-hosted runner, experimental revision `e869a99d58bf66330b5eec24fecb71774f826feb` from the private development repository; both compile and IPK jobs succeeded. No access to that private repository is required to read this source snapshot.

## Files

- `build.sh`, `package.sh`, `probe.py`, `FelProbe.inc`, `felshvc.c`, `felshvc.h`: exact retained v10 source/build files.
- `build/workflow-original.yml`: exact original workflow retained as an inactive reference. It contains additional SDK ABI and symbol-verification adjustments, and the substitutions changing the experimental app ID to `org.zakugif.kodi.felprobe`. It is not placed under `.github/workflows/` to prevent inadvertent compilation.
- `patches/kodi-fel.patch`: generated Kodi diff from the successful build, prior to the additional compile-time ABI and symbol-verification adjustments documented in the workflow. Includes branding diff. Do not apply both this patch and `probe.py` to the same checkout.
- `patches/branding.patch`: branding-only subset from the same package; included for reference, not a second patch to apply.
- `appinfo.json`, `SHA256SUMS`: exact package metadata and checksum from the build.
- The Kodi base repository contains its own dependency build recipes; the workflow applies those recipes and obtains the identified SDK and add-on.

To attempt a new build, copy the reference workflow to `.github/workflows/webos.yml` in a fork, use branch `fel-diagnostic` or adjust the trigger to your own branch, and manually dispatch it without the optional bundle ID. The build was designed for a disposable GitHub-hosted Linux runner (the setup script removes unrelated preinstalled SDKs there). Do **not** run it unchanged on your personal workstation. A reproduction from this public snapshot has not been executed. No automatic builds or maintenance are promised.

## License notices

The base Kodi source and its modifications retain the upstream license. The separate FEL converter files retain their LGPL-2.1-or-later notices. The optional Jailer Fix add-on is licensed under its own upstream GPLv3 license. The original license texts are preserved in [licenses/](licenses/). Refer to the corresponding upstream sources for original copyright notices and third-party dependency licenses. This is not an official Kodi release.
