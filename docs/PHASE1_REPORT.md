# Phase 1 — ASUS ZenFone 4 Max (X00H / X00I) source inventory

**Project:** ASUS ZenFone 4 Max — X00H (ZC520KL) and X00I (ZC554KL), MSM8917/MSM8937  
**Source tree:** `asus-msm8937-devs/android_kernel_asus_msm8937`, branch `lineage-18.1` (Linux 3.18)  
**Target tree:** `Mi-Thorium/kernel_msm-4.19`, branch `mithorium/a13/master` (Linux 4.19)  
**Companion DTS tree:** `Mi-Thorium/kernel_devicetree_xiaomi-msm8937`, branch `dts/mi8937/4.19/master`  
**Status:** Phase 1 only. No kernel, DTS, or defconfig changes have been made.

---

## 0. Verified repository state

| Repo | Ref | Tip commit | Verified |
|---|---|---|---|
| `asus-msm8937-devs/android_kernel_asus_msm8937` | `lineage-18.1` | `d6a60bdad63f7b50edcd93ebc7790c1dab7ce09f` | `git ls-remote`, 2026-12-04 |
| `Mi-Thorium/kernel_msm-4.19` | `mithorium/a13/master` | `b22b61aa0b3cce1df017905750e5399890234c10` | `git ls-remote`, 2026-12-04 |
| `Mi-Thorium/kernel_devicetree_xiaomi-msm8937` | `dts/mi8937/4.19/master` | `eca0b0dadbac0713824c3b42a1238c4e983982ae` | `git ls-remote`, 2026-12-04 |

The local 3.18 mirror at `C:\Users\sw1ft\X00I-lineage\kernel\asus\msm8937.git` is **shallow** (only the tip commit). Its tree/blob objects are usable for `ls-tree` and `show HEAD:<path>`, but `git show <older-sha>` will fail. Use the GitHub `.patch` endpoints below, or unshallow the mirror first.

The ASUS changes are the last ~27 commits on top of a LineageOS/CAF 3.18 base. A few non-ASUS commits are interleaved in that range (`f88851009f` ramoops, `c345cc65c4` pstore revert, `5efa4ffe35` download-mode default, `d2d33085fc` IPA header). Do not port those blindly; check whether 4.19 already has the equivalent.

---

## 1. Corrections to the requested Phase 1 category list

These are important because the original category list does not match the actual 3.18 tree.

1. **DTS is not under `arch/arm64/boot/dts/`.**
   - The ASUS DTS lives in `arch/arm/boot/dts/qcom/` (32-bit DTS directory) even though the kernel builds `ARCH=arm64`.
   - Device trees: `arch/arm/boot/dts/qcom/asus/2017/X00H/`, `.../X00I/`, plus `arch/arm/boot/dts/qcom/asus/common/`.
   - Top-level boards: `msm8917-pmi8940-mtp-X00H.dts`, `msm8937-pmi8940-mtp-X00H.dts`, `msm8917-pmi8950-mtp-X00I.dts`, `msm8937-pmi8950-mtp-X00I.dts`.
   - The 3.18 `arch/arm64/boot/dts/` tree contains stock Qualcomm/MSM boards only, no ASUS content.

2. **`drivers/power/` has no ASUS-specific files.**
   - Battery/charger is board data in DTS (`batterydata-asus1516-5000mah-1st.dtsi` for X00I, `batterydata-asus1526-4120mah-2nd.dtsi` for X00H) plus the standard `qpnp-smbcharger` / `qpnp-fg` drivers.
   - No ASUS `drivers/power/` patch exists in the delta.

3. **`drivers/sensors/` has no ASUS-specific files.**
   - Sensors are stock SSC/IIO; board wiring and sensor selection is in DTS. No ASUS sensor driver was imported.

4. **`drivers/input/fingerprint/` exists only because ASUS added it.**
   - 3.18 adds a new top-level `drivers/input/fingerprint/` directory (`Kconfig`, `Makefile`, `asus/`) and hooks it into `drivers/input/Kconfig` and `drivers/input/Makefile`.
   - 4.19 has **no** `drivers/input/fingerprint/` directory. It must be introduced, or the drivers relocated, before the fingerprint configs can build.

5. **`drivers/leds/` is only two files, and all ASUS hunks are config-gated.**
   - `drivers/leds/leds-qpnp.c` (+158 lines) and `drivers/leds/led-triggers.c` (+23 lines), gated on `CONFIG_MACH_ASUS_2017` / `CONFIG_MACH_ASUS_2018`.
   - X00H/X00I are 2017 devices, so the relevant gate is `CONFIG_MACH_ASUS_2017`.

6. **There is a real defconfig bug in the 3.18 X00I tree.**
   - X00I defconfig sets `CONFIG_FOCALTECH_FP=y`, but the only defined symbol is `CONFIG_FINGERPRINT_FOCALTECH_FT9338` (defined in `drivers/input/fingerprint/asus/X00I/focaltech/Kconfig`).
   - `CONFIG_FOCALTECH_FP` appears nowhere else in the tree. The FocalTech fingerprint driver was therefore **not built** by that defconfig. Fix the symbol in the port (or define an alias), otherwise X00I FocalTech units will have no fingerprint device.

---

## 2. ASUS delta commit inventory

All commits below are by Sebastiano Barezzi unless noted. Order is newest → oldest as returned by the GitHub API; the port should apply/read them in dependency order (configs → platform → DTS → drivers).

| SHA | Subject | Files touched (verified) | Port use |
|---|---|---|---|
| `d6a60bdad6` | `arm64: configs: asus: Disable UFS` | defconfig(s) | Low priority; MSM8937 has no UFS. Verify no stale symbol. |
| `33e9cb1efe` | `arm64: configs: asus: Enable LZ4 zram` | defconfig(s) | Config only; 4.19 has `CONFIG_ZRAM` + LZ4. |
| `65e7ee4a1f` | `drivers: video: msm: mdss: Import Asus 2018 changes` | 1 file (`mdss_dsi_panel.c`, +7) | **2018 devices only** (`MACH_ASUS_2018`). Skip for X00H/X00I. |
| `e0f627636d` | `include: uapi: linux: Import Asus changes` | 1 file (`include/uapi/linux/input.h`, +11) | Add GESTURE_* codes; X00H/X00I touch gestures need them. |
| `f425c6ce2e` | `arm64: configs: asus: X00R: Enable AW87339 amplifier` | X00R defconfig | **X00R only**. Skip for X00H/X00I. |
| `f390a5124e` | `sound: Import Asus changes` | 5 files (AW87339 1034 lines, msm8952.c +81, wcd-mbhc-v2.c +15, Kconfig/Makefile) | For X00H/X00I only the small `MACH_ASUS`/`MACH_ASUS_2017` hunks matter. AW87339 is X00R-only. |
| `a4fccf0095` | `drivers: leds: Import Asus changes` | 2 files (`leds-qpnp.c` +158, `led-triggers.c` +23) | Needed for notification LED / PWM blink on X00H/X00I. |
| `a69fec40e1` | `drivers: msm: camera_v2: Fix undeclared variables errors` | camera_v2 files | Phase 7 (camera) only. |
| `535e4d7918` | `drivers: msm: camera_v2: Import Asus changes` | camera_v2 tree | Phase 7 only. |
| `87420190da` | `arm64: configs: asus: Enable fingerprint drivers` | 4 defconfigs | X00H: common/Goodix/CDFinger; X00I: Goodix/FocalTech. Note dead `FOCALTECH_FP` symbol. |
| `f1e02c3f9c` | `drivers: input: fingerprint: asus: Remove wind_device_info dependency` | fingerprint files | Port the cleaned code; 4.19 has no `wind_device_info`. |
| `2a1ea26b30` | `drivers: input: fingerprint: asus: Import drivers` | 59 files | X00I: focaltech + goodix; X00H: cdfinger + goodix + common. |
| `98b8a40b4f` | `arm64: configs: asus: Enable touchscreen drivers` | 4 defconfigs | FT5436/GT9xx/Himax options. |
| `646cc19762` | `drivers: input: touchscreen: asus: Resolve extraneous parentheses warnings` | touchscreen files | Cosmetic; fold into port. |
| `5edd3e5283` | `drivers: input: touchscreen: asus: X00R: Remove hx83102 gestures support` | X00R touch files | X00R only. |
| `f4bde9ca19` | `drivers: input: touchscreen: asus: X00R: Disable USB cable check` | X00R touch files | X00R only. |
| `5675203b42` | `drivers: input: touchscreen: asus: Remove wind_device_info dependency` | touchscreen files | Port cleaned code. |
| `0f2d092272` | `drivers: input: touchscreen: asus: Remove hqsysfs dependency` | touchscreen files | Port cleaned code. |
| `025af49554` | `drivers: input: touchscreen: asus: Import drivers` | 299 files | X00H/X00I subset: FT5436, GT9xx, HX852xES. |
| `fe7a655028` | `drivers: input: touchscreen: Disable conflicting touchscreen drivers` | 2 files (`Kconfig`, `Makefile`) | Removes stock `TOUCHSCREEN_GT9XX`; 4.19 has no stock GT9xx, so skip. |
| `8e95aa49b1` | `arm64: dts: qcom: asus: Import overlayed dts` | 138 files | X00H/X00I DTS trees + top-level boards. |
| `a003c043bd` | `arm64: configs: asus: Enable device-specific platform` | 4 defconfigs | Adds `CONFIG_MACH_ASUS_X00H/X00I/X00P/X00R`. |
| `ed42e43aee` | `arm64: configs: asus: Preserve memory on reboot` | defconfig(s) | Config only; check 4.19 equivalent. |
| `66bfe3c44c` | `arm64: configs: asus: Enable pstore and last_kmsg` | defconfig(s) | Config only; 4.19 has pstore/ramoops, but `PSTORE_LAST_KMSG` may not exist. |
| `baf945da78` | `arm64: configs: asus: Import prima configuration` | defconfig(s) | Phase 6 (Wi-Fi); symbols differ in 4.19 prima repo. |
| `4d4a3dbb06` | `arm64: configs: asus: Initial import` | 4 defconfigs | X00H/X00I defconfig base. |
| `dd5dac2201` | `drivers: platform: asus: Initial setup` | 2 files (`drivers/platform/Kconfig`, new `drivers/platform/asus/Kconfig`) | Defines `MACH_ASUS*` symbols. Must be added to 4.19. |

**Verified import sizes:**

- DTS import: **138 files**.
- Touchscreen import: **299 files**.
- Fingerprint import: **59 files**.

The X00H/X00I subsets are much smaller (see §3). Most of the 299 touchscreen files are X00P/X00R/Himax/GT9xx variants; the FT5436 subset alone is ~6.3 MiB.

---

## 3. Exact extraction set — share these first

### Tier 0 — platform, DTS, defconfigs (must come first)

| Path | Files | Size | Note |
|---|---:|---:|---|
| `arch/arm/boot/dts/qcom/asus/common/` | 2 | 1 KiB | Shared ASUS DTS fragments. |
| `arch/arm/boot/dts/qcom/asus/2017/X00H/` | 29 | 69 KiB | X00H board tree (common/msm8917/msm8937). Includes PMI8940 base copy. |
| `arch/arm/boot/dts/qcom/asus/2017/X00I/` | 26 | 60 KiB | X00I board tree. Includes PMI8950 base copy. |
| `arch/arm/boot/dts/qcom/asus/X00H-msm8917.dtsi` | 1 | small | Include wrapper. |
| `arch/arm/boot/dts/qcom/asus/X00H-msm8937.dtsi` | 1 | small | Include wrapper. |
| `arch/arm/boot/dts/qcom/asus/X00I-msm8917.dtsi` | 1 | small | Include wrapper. |
| `arch/arm/boot/dts/qcom/asus/X00I-msm8937.dtsi` | 1 | small | Include wrapper. |
| `arch/arm/boot/dts/qcom/msm8917-pmi8940-mtp-X00H.dts` | 1 | small | Top-level X00H, 8917. |
| `arch/arm/boot/dts/qcom/msm8937-pmi8940-mtp-X00H.dts` | 1 | small | Top-level X00H, 8937. |
| `arch/arm/boot/dts/qcom/msm8917-pmi8950-mtp-X00I.dts` | 1 | small | Top-level X00I, 8917. |
| `arch/arm/boot/dts/qcom/msm8937-pmi8950-mtp-X00I.dts` | 1 | small | Top-level X00I, 8937. |
| `arch/arm64/configs/X00H_defconfig` | 1 | 690 lines | 3.18 defconfig; feature checklist only. |
| `arch/arm64/configs/X00I_defconfig` | 1 | 685 lines | 3.18 defconfig; feature checklist only. |

**Do not port wholesale:** the 2017 trees contain copies of `msm8937.dtsi`, `msm8937-regulator.dtsi`, `msm8937-pinctrl.dtsi`, `msm8937-mdss-panels.dtsi`, etc. Use the 4.19 base DTSI files and merge only ASUS board deltas. The **PMI8940/PMI8950** base files (`msm-pmi8940.dtsi`, `msm-pmi8950.dtsi`) are the exception: 4.19 has no copies, so they will need to be ported or replaced with 4.19 CAF equivalents.

### Tier 1 — touchscreen and fingerprint

| Path | Files | Size | Note |
|---|---:|---:|---|
| `drivers/input/touchscreen/asus/X00I/ft5436/` | 49 | 3,438 KiB | FocalTech FT5436; primary X00I touch. |
| `drivers/input/touchscreen/asus/X00I/gt9xx/` | 7 | 886 KiB | Goodix GT9xx; alternate X00I panel. |
| `drivers/input/touchscreen/asus/X00H/ft5436/` | 47 | 2,900 KiB | FocalTech FT5436; primary X00H touch. |
| `drivers/input/touchscreen/asus/X00H/hx852xes/` | 13 | 485 KiB | Himax HX852xES; X00H variant. |
| `drivers/input/touchscreen/asus/X00H/gt9xx/` | 7 | 897 KiB | Goodix GT9xx; alternate X00H panel. |
| `drivers/input/touchscreen/asus/Kconfig` | 1 | small | Sources X00H/X00I/X00P/X00R; trim to 2017. |
| `drivers/input/touchscreen/asus/X00H/Kconfig` | 1 | small | Per-model selection. |
| `drivers/input/touchscreen/asus/X00I/Kconfig` | 1 | small | Per-model selection. |
| `drivers/input/fingerprint/Kconfig` | 1 | small | Top-level `INPUT_FINGERPRINT` menu. |
| `drivers/input/fingerprint/Makefile` | 1 | small | `obj-$(CONFIG_MACH_ASUS) += asus/`. |
| `drivers/input/fingerprint/asus/Kconfig` | 1 | small | Sources X00H/X00I/X00P. |
| `drivers/input/fingerprint/asus/Makefile` | 1 | small | Per-model objects. |
| `drivers/input/fingerprint/asus/X00I/` | 13 | 68 KiB | `focaltech/` (FT9338 SPI) + `goodix_fp/`. |
| `drivers/input/fingerprint/asus/X00H/` | 15 | 52 KiB | `cdfinger_fp/` + `goodix_fp/` + `common/`. |

**Touchscreen reality check:** 4.19 already has `drivers/input/touchscreen/focaltech_touch/` (`CONFIG_TOUCHSCREEN_FTS`, compatible `"focaltech,fts_ts"`), and its chip table **includes FT5436** (`_FT5436 0x54360402`). The in-tree driver is the first thing to try in Phase 3; the 49-file ASUS FT5436 driver is the fallback. The in-tree driver uses different DT property names (see §5).

**Fingerprint reality check:** all fingerprint drivers are vendor SPI/char drivers, not upstream. X00I FocalTech and X00H CDFinger both expose character devices; X00H also has a `common` platform driver (`compatible = "common,fingerprint"` / `"commonfp"`). Preserve `/dev` names and sysfs class names for the Android HAL.

### Tier 2 — LED, UAPI gestures, audio, platform glue

| Item | Source | Note |
|---|---|---|
| LED patch | `a4fccf0095` | `leds-qpnp.c` +158, `led-triggers.c` +23; `qcom,pwm-use-blink` / `qcom,pwm-blink-onms` / `qcom,pwm-blink-offms`. |
| UAPI gestures | `e0f627636d` | `GESTURE_C/E/S/V/W/Z/UP/DOUBLECLICK` = `0x2f0`–`0x2f7`. |
| Audio patch | `f390a5124e` | For X00H/X00I only the `CONFIG_MACH_ASUS` / `CONFIG_MACH_ASUS_2017` hunks in `msm8952.c` (headset key map, `v_hs_max = 1700`). AW87339 is X00R-only. |
| Platform Kconfig | `dd5dac2201` | Adds `MACH_ASUS`, `MACH_ASUS_2017`, `MACH_ASUS_2018`, `MACH_ASUS_X00H/X00I/X00P/X00R`. |
| MDSS patch | `65e7ee4a1f` | `MACH_ASUS_2018` only; skip for X00H/X00I unless a blob needs the exported panel name. |

### Deferred (do not share as Phase 1 priority)

- `535e4d7918` / `a69fec40e1` — camera_v2 import; Phase 7.
- `baf945da78` — prima config; Phase 6.
- `66bfe3c44c` / `ed42e43aee` / `33e9cb1efe` / `d6a60bdad6` — pstore, preserve-memory, zram, UFS configs; platform hardening, after core boot.
- `f425c6ce2e` — X00R AW87339; out of scope for X00H/X00I.

---

## 4. Exact commands

### 4.1 Create the share directory

```powershell
$G   = "C:\Users\sw1ft\X00I-lineage\kernel\asus\msm8937.git"
$OUT = "C:\Users\sw1ft\zenfone4max-4.19-port\share"
New-Item -ItemType Directory -Force -Path "$OUT\patches" | Out-Null
```

### 4.2 Archive the 3.18 sources

DTS (X00H + X00I only, not X00P/X00R):

```powershell
git --git-dir=$G archive --format=zip -o "$OUT\asus-x00h-x00i-dts.zip" HEAD `
  arch/arm/boot/dts/qcom/asus/common `
  arch/arm/boot/dts/qcom/asus/2017/X00H `
  arch/arm/boot/dts/qcom/asus/2017/X00I `
  arch/arm/boot/dts/qcom/asus/X00H-msm8917.dtsi `
  arch/arm/boot/dts/qcom/asus/X00H-msm8937.dtsi `
  arch/arm/boot/dts/qcom/asus/X00I-msm8917.dtsi `
  arch/arm/boot/dts/qcom/asus/X00I-msm8937.dtsi `
  arch/arm/boot/dts/qcom/msm8917-pmi8940-mtp-X00H.dts `
  arch/arm/boot/dts/qcom/msm8937-pmi8940-mtp-X00H.dts `
  arch/arm/boot/dts/qcom/msm8917-pmi8950-mtp-X00I.dts `
  arch/arm/boot/dts/qcom/msm8937-pmi8950-mtp-X00I.dts
```

Defconfigs:

```powershell
git --git-dir=$G archive --format=zip -o "$OUT\asus-x00h-x00i-defconfigs.zip" HEAD `
  arch/arm64/configs/X00H_defconfig `
  arch/arm64/configs/X00I_defconfig
```

Touchscreen:

```powershell
git --git-dir=$G archive --format=zip -o "$OUT\asus-x00h-x00i-touchscreen.zip" HEAD `
  drivers/input/touchscreen/asus/Kconfig `
  drivers/input/touchscreen/asus/X00H `
  drivers/input/touchscreen/asus/X00I
```

Fingerprint:

```powershell
git --git-dir=$G archive --format=zip -o "$OUT\asus-x00h-x00i-fingerprint.zip" HEAD `
  drivers/input/fingerprint
```

Platform glue (reference):

```powershell
git --git-dir=$G archive --format=zip -o "$OUT\asus-platform-glue.zip" HEAD `
  drivers/platform/Kconfig `
  drivers/platform/asus
```

### 4.3 Download the ASUS commit patches

The local mirror is shallow, so download the patches from GitHub:

```powershell
$commits = @(
  "4d4a3dbb06","8e95aa49b1","025af49554","0f2d092272","5675203b42",
  "f4bde9ca19","5edd3e5283","646cc19762","fe7a655028","2a1ea26b30",
  "f1e02c3f9c","a4fccf0095","dd5dac2201","e0f627636d","f390a5124e",
  "65e7ee4a1f","535e4d7918","a69fec40e1","baf945da78","66bfe3c44c",
  "ed42e43aee","a003c043bd","98b8a40b4f","87420190da","f425c6ce2e",
  "33e9cb1efe","d6a60bdad6"
)

foreach ($c in $commits) {
  Invoke-WebRequest `
    -Uri "https://github.com/asus-msm8937-devs/android_kernel_asus_msm8937/commit/$c.patch" `
    -OutFile "$OUT\patches\$c.patch"
}
```

Optional: unshallow the local mirror instead.

```powershell
git --git-dir=$G remote -v
# If a remote exists:
git --git-dir=$G fetch --unshallow
# If not:
git --git-dir=$G remote add origin https://github.com/asus-msm8937-devs/android_kernel_asus_msm8937.git
git --git-dir=$G fetch --unshallow origin
```

### 4.4 Fetch the 4.19 reference trees

Sparse kernel checkout (only the directories needed for this port):

```powershell
git clone --depth 1 --filter=blob:none --sparse `
  -b mithorium/a13/master `
  https://github.com/Mi-Thorium/kernel_msm-4.19.git `
  kernel_msm-4.19

cd kernel_msm-4.19
git sparse-checkout set `
  arch/arm64/configs `
  arch/arm64/boot/dts/vendor/qcom `
  drivers/input/touchscreen `
  drivers/leds `
  drivers/power `
  include/uapi/linux `
  techpack/audio/asoc `
  techpack/display/msm/dsi

git rev-parse HEAD
```

Expected: `b22b61aa0b3cce1df017905750e5399890234c10`.

DTS reference repo (small, full clone):

```powershell
cd C:\Users\sw1ft\zenfone4max-4.19-port
git clone --depth 1 -b dts/mi8937/4.19/master `
  https://github.com/Mi-Thorium/kernel_devicetree_xiaomi-msm8937.git
cd kernel_devicetree_xiaomi-msm8937
git rev-parse HEAD
```

Expected: `eca0b0dadbac0713824c3b42a1238c4e983982ae`.

### 4.5 Verify the archives

```powershell
Get-ChildItem "$OUT" | Select-Object Name, Length
Get-ChildItem "$OUT\patches" | Measure-Object
```

The DTS zip should contain the ASUS trees and the four top-level boards. If `X00P`/`X00R` paths appear, the archive was created from the wrong path list.

---

## 5. 3.18 → 4.19 mapping and API changes

### 5.1 DTS

| 3.18 | 4.19 | Action |
|---|---|---|
| `arch/arm/boot/dts/qcom/asus/2017/X00H/` | External DTS repo: top-level `x00h.dts` + device dir (e.g. `asus/x00h/`) | Rebase onto the external repo layout; do not copy the 3.18 `msm8937.dtsi` copies. |
| `arch/arm/boot/dts/qcom/asus/2017/X00I/` | External DTS repo: top-level `x00i.dts` + device dir; closest template is `prada` (PMI8950) | Rebase; use `prada/pmi8950.dtsi` as a 4.19 PMI8950 reference. |
| `msm-pmi8940.dtsi` (X00H only) | **No 4.19 PMI8940 base in either repo** | Port from the ASUS 3.18 file or import a 4.19 CAF PMI8940 DTSI. |
| `msm-pmi8950.dtsi` (X00I) | `prada/pmi8950.dtsi`, `wingtech/msm8937/land/pmi8950.dtsi` | Use as reference; merge ASUS board nodes. |
| `arch/arm64/boot/dts/` (requested category) | `arch/arm64/boot/dts/vendor/qcom/` + external DTS repo | The 3.18 ASUS DTS is **not** here. |

**Unresolved include anomaly:** `prada.dts` and `land.dts` include `qcom/msm8937-pmi8950-mtp.dtsi` / `qcom/pmi8950.dtsi`, but those files are present in neither the kernel `arch/arm64/boot/dts/vendor/qcom/` tree nor the external DTS repo `qcom/` path on the verified branches. The 4.19 kernel has `msm8937.dtsi` but no PMI8950/PMI8940 base. Phase 2 must establish the intended base-DTS include source before any X00H/X00I DTS can compile. The ASUS 3.18 `msm-pmi8940.dtsi` / `msm-pmi8950.dtsi` are the most likely seed.

### 5.2 Defconfig

| 3.18 | 4.19 | Action |
|---|---|---|
| `arch/arm64/configs/X00H_defconfig` | `arch/arm64/configs/vendor/msm8937_defconfig` + `arch/arm64/configs/vendor/msm8937-legacy.config` | Merge ASUS options; do not replace the 4.19 defconfig. |
| `arch/arm64/configs/X00I_defconfig` | same | Same; X00I-specific options differ only in touch/fingerprint selection. |
| `CONFIG_ARCH_MSM8940=y` | `CONFIG_ARCH_MSM8937=y` (4.19 defconfig) | Map the SoC symbol; verify `ARCH_MSM8917` selection. |
| `CONFIG_TOUCHSCREEN_FT5436=y` | `CONFIG_TOUCHSCREEN_FTS=y` | In-tree generic FocalTech driver. |
| `CONFIG_TOUCHSCREEN_GT9XX=y` | no equivalent | Port vendor GT9xx or verify mainline `goodix.c`. |
| `CONFIG_TOUCHSCREEN_HIMAX_HX852xES=y` | no equivalent | Port HX852xES if X00H units use it. |
| `CONFIG_FOCALTECH_FP=y` | `CONFIG_FINGERPRINT_FOCALTECH_FT9338=y` | Fix the dead symbol. |
| `CONFIG_MACH_ASUS_*` | absent | Add the platform Kconfig first. |
| `CONFIG_QPNP_SMBCHARGER`, `CONFIG_QPNP_FG` | `vendor/msm8937-legacy.config` | Already enabled by the legacy fragment; verify. |

**Verified 3.18 vs 3.18-base deltas:** X00H is +37/−60 lines vs `msm8937_defconfig`; X00I is +32/−60. These are 3.18 base deltas, not 4.19 diffs. Use them as a feature checklist, not as a patch.

### 5.3 Touchscreen

| 3.18 | 4.19 | Action |
|---|---|---|
| `drivers/input/touchscreen/asus/X00I/ft5436/` (49 files) | `drivers/input/touchscreen/focaltech_touch/` | Try in-tree driver first. Its chip table includes `_FT5436`. |
| `CONFIG_TOUCHSCREEN_FT5436` | `CONFIG_TOUCHSCREEN_FTS` | Symbol rename. |
| `compatible = "focaltech,ft5436"` | `compatible = "focaltech,fts_ts"` | DTS compatible change. |
| `focaltech,num-max-touches = <10>` | `focaltech,max-touch-number = <10>` | Property rename. |
| `focaltech,button-map = <139 172 158>` | `focaltech,have-key`, `focaltech,key-number`, `focaltech,keys`, key coords | Property translation; verify Android key layout. |
| `focaltech,ignore-id-check` | no direct equivalent | In-tree driver checks ID; FT5436 ID is in the table, so likely fine. |
| `drivers/input/touchscreen/asus/*/gt9xx/` (7 files each) | no vendor GT9xx in 4.19 | Port if a unit uses GT9xx; do not assume all units are FT5436. |
| `drivers/input/touchscreen/asus/X00H/hx852xes/` (13 files) | no HX852xES in 4.19 | Port if the X00H unit uses Himax. |
| `fe7a655028` disables stock GT9XX | 4.19 has no stock GT9XX | Skip this patch. |

The in-tree FocalTech driver also uses `FTS_DRIVER_NAME "fts_ts"`, so its input device name and sysfs paths differ from the ASUS 3.18 driver. If the ASUS Android HAL or `getevent` consumers depend on the old input name, verify and preserve it.

### 5.4 Fingerprint

| 3.18 | 4.19 | Action |
|---|---|---|
| `drivers/input/fingerprint/` (new directory) | absent | Add the directory and hook `drivers/input/Kconfig` / `Makefile`. |
| `CONFIG_INPUT_FINGERPRINT` | absent | Add the menuconfig. |
| `CONFIG_FOCALTECH_FP` (dead) | `CONFIG_FINGERPRINT_FOCALTECH_FT9338` | Fix symbol; verify the driver actually builds. |
| X00I `focaltech/ftsfp_spi.c` + `platform.c` | new SPI driver | `compatible` is `FTSFP_SPIDEV_NAME`; DT has `"focal,fingerprint"` and GPIO 1/2. |
| X00I `goodix_fp/gf_spi.c` | new SPI/char driver | `compatible = "goodix,fingerprint"`; `/dev/goodix_fp`. |
| X00H `cdfinger_fp/cdfingerfp_tz.c` | new platform/char driver | `compatible = "cdfinger,fingerprint"`; `/dev/fpsdev0` via `misc_register`. |
| X00H `common/fingerprint_common.c` | new platform driver | `compatible = "common,fingerprint"` / `"commonfp"`; likely gesture/proximity bridge. |

API notes: `register_chrdev`, `misc_register`, `class_create(owner, name)`, `device_create`, `copy_from_user`, `get_user`/`put_user` are all still available in 4.19. `access_ok()` still takes the `type` argument in 4.19 (the 2-argument form is 5.0+), so do not “fix” that. The main portability work is the vendor code’s use of `do_gettimeofday`/`struct timespec` and any old GPIO/regulator helpers.

### 5.5 LED and UAPI gestures

- `drivers/leds/leds-qpnp.c` exists in 4.19 but is a later QPNP LED driver. The ASUS patch adds MPP2 PWM blink support and the `qcom,pwm-use-blink` / `qcom,pwm-blink-onms` / `qcom,pwm-blink-offms` parsing. Rebase the 158 lines; do not overwrite the 4.19 file.
- `drivers/leds/led-triggers.c` adds 23 lines around `led_trigger_blink_oneshot`; rebase.
- X00H/X00I DTS already contain the blink properties in `msm-pmi8940.dtsi` / `msm-pmi8950.dtsi` (`qcom,led_mpp_2`, 200 ms on / 1800 ms off). These are real board requirements.
- `include/uapi/linux/input.h`: add `GESTURE_C` … `GESTURE_DOUBLECLICK` (`0x2f0`–`0x2f7`). The 3.18 patch guards them with `#ifdef CONFIG_MACH_ASUS_2017`; exported UAPI headers must not depend on kernel config. Move the definitions to an unconditional block or a private header, but preserve the numeric values exactly.

### 5.6 Audio

| 3.18 | 4.19 | Action |
|---|---|---|
| `sound/soc/msm/msm8952.c` | `techpack/audio/asoc/msm8952.c` | Re-apply the 3 small `MACH_ASUS`/`MACH_ASUS_2017` hunks: headset key map (`KEY_VOLUMEUP`, `KEY_VOLUMEDOWN`) and `v_hs_max = 1700`. |
| `sound/soc/codecs/wcd-mbhc-v2.c` | `techpack/audio/asoc/codecs/wcd-mbhc-v2.c` | `CONFIG_AUDIO_PA_FLAG` hunk is X00R-only; skip for X00H/X00I. |
| `sound/soc/msm/aw87339_audio.c` | `techpack/audio/asoc/` (if needed) | X00R-only per defconfig and DTS; no AW87339 references in X00H/X00I DTS. Skip. |
| `CONFIG_SND_SOC_AW87339` / `CONFIG_AUDIO_PA_FLAG` | techpack Kbuild | X00R-only; do not add to the 4.19 defconfig. |

The X00H/X00I audio work is therefore much smaller than the commit suggests: 3 headset/ADC hunks, not the 1034-line amplifier driver.

### 5.7 Display / MDSS

- 3.18: `drivers/video/msm/mdss/mdss_dsi_panel.c`.
- 4.19: `techpack/display/msm/dsi/dsi_panel.c` and `dsi_parser.c` (verified present).
- The ASUS `65e7ee4a1f` patch only adds `caPanelName` under `CONFIG_MACH_ASUS_2018` (X00P/X00R). **Skip it for X00H/X00I.**
- Panel DTS property differences (verified between an ASUS 3.18 panel and a 4.19 Xiaomi panel):
  - 3.18-only: `qcom,mdss-dsi-lane-map`, `qcom,mdss-dsi-panel-max-error-count`, `qcom,mdss-dsi-panel-status-command-mode`, `qcom,mdss-dsi-post-init-delay`, `qcom,mdss-dsi-tx-eot-append`.
  - 4.19-only: `qcom,mdss-dsi-init-last`, `qcom,mdss-dsi-panel-ce-*`, `qcom,mdss-dsi-panel-cool-command`, `qcom,mdss-dsi-panel-destination`, `qcom,mdss-dsi-panel-gamma-command-state`, `qcom,mdss-dsi-panel-nature-command`, `qcom,mdss-dsi-panel-status-command-state`, `qcom,mdss-dsi-panel-warm-command`.
  - Verify every property against `techpack/display/msm/dsi/dsi_parser.c`; unknown properties are silently ignored, which can produce a blank panel rather than a compile error.
- Panel nodes: X00I uses `dsi_ili9885_fhd_vid` on MSM8937 and `dsi_ili9881c_fhd_vid` on MSM8917; X00H has the same ILI variants plus HX8394F/NT35521 720p panels in its common DTS. Confirm the actual panel on the unit before choosing the default.

### 5.8 Power / charger / sensors

- No ASUS driver files in `drivers/power/` or `drivers/sensors/`.
- Battery data is DTS-only:
  - X00I: `batterydata-asus1516-5000mah-1st.dtsi`.
  - X00H: `batterydata-asus1526-4120mah-2nd.dtsi`.
- 4.19 uses the same QPNP SMB charger/FG drivers, but the `power_supply` API is the 4.19 `power_supply_desc`/`get_property` generation. The 4.19 drivers are already adapted; the port only needs to keep the DTS properties compatible.
- Enable `CONFIG_QPNP_SMBCHARGER` and `CONFIG_QPNP_FG` via `vendor/msm8937-legacy.config` (verified present in the 4.19 layout).
- Sensors: stock SSC/IIO; board wiring is in DTS. No ASUS driver commit.

### 5.9 Camera / Wi-Fi / pstore

- **Camera:** 3.18 `drivers/media/platform/msm/camera_v2`; 4.19 `techpack/camera`. The ASUS camera_v2 import is 3.18-specific. Defer to Phase 7; use 4.19 techpack and add only the ASUS sensor/EEPROM/actuator drivers that are actually missing.
- **Wi-Fi/BT:** 3.18 prima config (`baf945da78`); 4.19 uses `vendor_qcom_opensource_wlan_prima`. Symbols differ (`CONFIG_PRONTO_WLAN` vs `CONFIG_WCNSS_CORE_PRONTO`, `CONFIG_PRIMA_WLAN_*`). Defer to Phase 6.
- **pstore/zram/UFS:** config-only commits. 4.19 has pstore/ramoops and zram. `CONFIG_PSTORE_LAST_KMSG` and `CONFIG_MSM_PRESERVE_MEM` may not exist in 4.19; check before enabling. UFS is irrelevant on MSM8937; verify the “disable UFS” symbol does not cause a Kconfig warning.

---

## 6. 3.18 → 4.19 API checklist

These are the changes to watch when the vendor drivers are compiled against 4.19:

| 3.18 API | 4.19 replacement / status | Where it appears |
|---|---|---|
| `do_gettimeofday()` | `ktime_get_real_ts64()` / `ktime_get_boottime_ts64()` | 9 hits in ASUS touch firmware/test code (`focaltech_upgrade_test.c`, `gt9xx_update.c`, `himax_common.c`). Test-only paths; can be stubbed. |
| `struct timespec` | `struct timespec64` | `hx852xes/himax_debug.c`. |
| `setup_timer()` / `init_timer()` | `timer_setup()` | No hits in the ASUS touch/fingerprint subset, but check camera/audio when porting. |
| `class_create()` | Still `class_create(owner, name)` in 4.19 | Fingerprint drivers. |
| `register_chrdev()` / `misc_register()` | Still available | Fingerprint char devices. |
| `copy_from_user()` / `get_user()` / `put_user()` | Unchanged | Fingerprint ioctl paths. |
| `access_ok()` | Still 3-argument in 4.19 (2-argument form is 5.0+) | Do not change unless the driver was written for 3.18 with a different pattern. |
| `gpio_request()` / `of_get_named_gpio()` | Still available; `devm_gpiod_get*` preferred for new code | Touch/fingerprint reset/IRQ GPIOs. |
| `power_supply` registration | 4.19 uses `power_supply_desc` / `get_property`; no ASUS driver code to port | Battery/charger DTS only. |
| `strlcpy()` | Still available in 4.19 | MDSS panel name, misc. |
| `sysfs_create_group()` | Unchanged | LED blink attributes. |

---

## 7. Phase 2 prerequisites (do not start yet)

Before any DTS or driver compiles, Phase 2 must settle these:

1. **Add `CONFIG_MACH_ASUS*` to 4.19.** `dd5dac2201` only adds `drivers/platform/asus/Kconfig`; 4.19 has no such file and no `MACH_ASUS` symbol. Without it, every `#ifdef CONFIG_MACH_ASUS_2017` block in the LED/audio/touch code is dead, and the DTS Makefile cannot select the boards.
2. **Resolve the PMI8940/PMI8950 base DTS.** 4.19 has no PMI8940/PMI8950 base in the kernel qcom dir, and the external DTS repo’s `prada.dts` includes `qcom/msm8937-pmi8950-mtp.dtsi`, which is absent on the verified branches. Decide whether to port the ASUS 3.18 `msm-pmi8940.dtsi`/`msm-pmi8950.dtsi` or import a 4.19 CAF base.
3. **Choose the DTS layout.** External repo top-level `x00h.dts`/`x00i.dts` + per-device directory, or a new `asus/` directory. Match the existing `prada`/`wingtech` conventions.
4. **Merge defconfig, don’t replace.** Start from `vendor/msm8937_defconfig` + `vendor/msm8937-legacy.config`; add ASUS touch/fingerprint/LED/audio options. Verify `CONFIG_TOUCHSCREEN_FTS`, `CONFIG_QPNP_SMBCHARGER`, `CONFIG_QPNP_FG`, `CONFIG_LEDS_QPNP*`.
5. **Pick the first boot target.** X00I MSM8937 with ILI9885 + FT5436 is the best initial target: it has the closest 4.19 template (`prada`, PMI8950) and the in-tree FocalTech driver supports FT5436. X00H adds PMI8940 and Himax/CDFinger variables.

---

## 8. Open questions / risks

1. **Which exact unit is the first target?** X00I/ZC554KL MSM8937 vs MSM8917, and X00H/ZC520KL MSM8937 vs MSM8917. Panel and touch controller differ by SKU. Confirm from the stock bootloader cmdline / `mdss_dsi_panel` name / teardown.
2. **Touch controller per unit.** DTS includes FT5436, GT9xx, and (X00H) HX852xES nodes. Only one is populated. The in-tree FocalTech driver covers FT5436, but GT9xx/Himax need vendor ports. Do not enable all three simultaneously.
3. **Fingerprint per unit.** X00I DTS has both Goodix and FocalTech nodes on GPIO 1/2; X00H has Goodix, CDFinger, and the common bridge. The 3.18 X00I defconfig did not actually build FocalTech due to the dead symbol. Determine the populated sensor before enabling.
4. **PMI base DTS is missing in 4.19.** This is the largest Phase 2 unknown. The ASUS 3.18 `msm-pmi8940.dtsi`/`msm-pmi8950.dtsi` are the fallback, but they must be rebased to 4.19 SPMI/regulator bindings.
5. **Panel property mismatch.** 4.19 `dsi_parser.c` silently ignores unknown `qcom,mdss-dsi-*` properties. A “successful” DTS compile can still yield a blank panel. Diff every panel node against a working 4.19 panel (`prada`/`land`) and check `dsi_parser.c`.
6. **UAPI gesture guard.** Do not ship `#ifdef CONFIG_MACH_ASUS_2017` in an exported UAPI header. Preserve the numeric values but make them unconditional or private.
7. **Input device names / sysfs paths.** The in-tree FocalTech driver uses `fts_ts`, not the ASUS 3.18 name. If the Android HAL or `getevent` scripts depend on the old name, preserve it explicitly.

---

## 9. Phase 1 sign-off

Phase 1 is complete when the following are true:

- [x] Exact 3.18 source tip and 4.19 target tips recorded.
- [x] ASUS delta commits enumerated with subjects and touched files.
- [x] X00H/X00I DTS, defconfigs, touchscreen, fingerprint, LED/UAPI, audio, and platform-glue paths identified with file counts.
- [x] Requested category mismatches corrected (DTS path, no `drivers/power/` or `drivers/sensors/` ASUS files, fingerprint directory absent in 4.19).
- [x] 3.18 → 4.19 path/API mismatches flagged (PMI base, defconfig layout, FocalTech DT properties, dead `FOCALTECH_FP`, LED/UAPI gating, techpack audio/display paths, power_supply API).
- [x] Exact extraction commands provided.
- [ ] User confirms the priority set and authorizes Phase 2.

**Next action:** share the Tier 0 + Tier 1 archives first (DTS, defconfigs, touchscreen, fingerprint), plus the LED/UAPI/audio/platform patches. Then confirm the first boot target and the PMI base-DTS source before Phase 2 begins.
