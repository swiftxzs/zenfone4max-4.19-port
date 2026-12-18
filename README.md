# ASUS ZenFone 4 Max (X00I / ZC554KL) — Linux 4.19 Kernel Port

Port of the Mi-Thorium **Linux 4.19.325** (`msm-4.19`) kernel tree to the **ASUS ZenFone 4 Max (X00I / ZC554KL, MSM8937 + PMI8950)**.

## Forked Repositories

| Component | Repository | Branch |
|---|---|---|
| Kernel (`kernel_msm-4.19`) | [swiftxzs/kernel_msm-4.19](https://github.com/swiftxzs/kernel_msm-4.19) | `mithorium/a13/master` |
| Board DTS (`xiaomi-msm8937`) | [swiftxzs/kernel_devicetree_xiaomi-msm8937](https://github.com/swiftxzs/kernel_devicetree_xiaomi-msm8937) | `dts/mi8937/4.19/master` |
| Board Techpack (Goodix FP + GT9xx TS) | [swiftxzs/kernel_techpack_xiaomi-msm8937](https://github.com/swiftxzs/kernel_techpack_xiaomi-msm8937) | `techpack/mi8937/4.19/master` |
| Audio Legacy Techpack | [swiftxzs/kernel_techpack_audio-legacy](https://github.com/swiftxzs/kernel_techpack_audio-legacy) | `audio/4.19/mithorium/master` |
| Camera Legacy Techpack | [swiftxzs/kernel_techpack_camera-legacy](https://github.com/swiftxzs/kernel_techpack_camera-legacy) | `camera/LA.UM.8.6.r1-05300-89xx.0/4.19/mithorium` |
| Device Tree (`device/asus/X00I`) | [swiftxzs/android_device_asus_X00I](https://github.com/swiftxzs/android_device_asus_X00I) | `mithorium-4.19` |
| Vendor Blobs (`vendor/asus/X00I`) | [swiftxzs/proprietary_vendor_asus_X00I](https://github.com/swiftxzs/proprietary_vendor_asus_X00I) | `mithorium-4.19` |

### Key Tags
- `phase2-x00i-build-ok` (in `kernel_msm-4.19` and `kernel_devicetree_xiaomi-msm8937`) — Phase 2 build-verified baseline.
- `phase3-prep-pstore` / `phase3-prep-ramoops` — Uncompressed pstore & 3.18-matching `ramoops@b0000000` layout.

## Sync with `repo`

```bash
mkdir zenfone4max-4.19 && cd zenfone4max-4.19
repo init -u https://github.com/swiftxzs/zenfone4max-4.19-port.git -b main --depth=1
repo sync -c --no-clone-bundle --no-tags -j$(nproc)
```

## Documentation & Tooling

- [`docs/PHASE1_REPORT.md`](docs/PHASE1_REPORT.md) — Phase 1 analysis and hardware mapping
- [`docs/PHASE2_REPORT.md`](docs/PHASE2_REPORT.md) — Phase 2 board support and first build verification
- [`docs/PHASE3_PREP_REPORT.md`](docs/PHASE3_PREP_REPORT.md) — Phase 3 pstore/ramoops audit and non-destructive TWRP repack
- [`docs/PORTING_PLAN.md`](docs/PORTING_PLAN.md) — Full Mi-Thorium to X00ID porting & optimization roadmap
- [`tools/repack-x00i-boot.sh`](tools/repack-x00i-boot.sh) — Non-destructive boot/TWRP image repack script using `magiskboot`
