# Phase 2 — Base DTS, platform Kconfig, defconfig, and first X00I boot image

**Project:** ASUS ZenFone 4 Max — X00I / ZC554KL, MSM8937 + PMI8950  
**Target kernel:** Mi-Thorium `kernel_msm-4.19`, branch `mithorium/a13/master`, Linux **4.19.325**  
**Board DTS repo:** Mi-Thorium `kernel_devicetree_xiaomi-msm8937`, branch `dts/mi8937/4.19/master`  
**Base DTS repo:** Mi-Thorium `kernel_devicetree_msm-4.19` (`vendor-legacy`)  
**3.18 source of truth:** ASUS `android_kernel_asus_msm8937`, `lineage-18.1` (`d6a60bdad63f7b50edcd93ebc7790c1dab7ce09f`), mirror at `C:\Users\sw1ft\X00I-lineage\kernel\asus\msm8937.git`  
**Date:** 2026-12-05  
**Status:** Phase 2 complete — **build-verified, not yet hardware-booted**. All changes are uncommitted working-tree changes.

---

## 0. Result

Phase 2 delivers a complete, buildable X00I board port foundation:

- ASUS platform Kconfig symbols and a DTB build gate for `CONFIG_MACH_ASUS_X00I`.
- A top-level `x00i.dts` plus modular `x00i/` board fragments in the Xiaomi DTS repo.
- The missing ILI9885 1080x1920 video panel ported from 3.18 into the 4.19 FB-MDSS panel format.
- The ASUS C11P1612 5000 mAh battery profile and board charger/FG tuning.
- FT5436 touch, gen-vkeys, keys, SD card detect, USB PHY, notification LED, and PMI8950 WLED wiring.
- A critical in-tree FocalTech chip-ID table fix without which the FT5436 would not probe on 4.19.
- A clang/LLVM `Image.gz-dtb` build with no compiler warnings or errors, and a byte-identical appended DTB.

### Build command

```bash
cd ~/zenfone4max-4.19-port/kernel
make ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-gnu- -j24 Image.gz-dtb
```

Toolchain used:

| Component | Version |
|---|---|
| Clang | Ubuntu clang 14.0.0-1ubuntu1.1 |
| GNU ld | GNU ld (GNU Binutils for Ubuntu) 2.38 |
| Target triple | `aarch64-linux-gnu-` |
| Kernel | 4.19.325 (`CONFIG_LOCALVERSION="-MiThorium"`) |

### Build artifacts

| Artifact | Size (bytes) | SHA-256 |
|---|---:|---|
| `arch/arm64/boot/Image` | 40,813,056 | `bb53b9feda9429a27157bca4ab4ac5dc62e464ded4304a9751f7784d93acfa73` |
| `arch/arm64/boot/Image.gz` | 17,097,267 | `178c03d49b65bb9542ad985b7991d883dfafe87d47942d26c2a812d1c16880f2` |
| `arch/arm64/boot/dts/xiaomi-msm8937/x00i.dtb` | 240,925 | `837665aee9b553be141eadc0fdab46e41a75f3df92ba6f528e4c26a27851770e` |
| `arch/arm64/boot/Image.gz-dtb` | 17,338,192 | `b8176818ee7557e49d41a8ee3c10aacd7b90ed93b0ae286855b78e08e54ac845` |

Verified:

- `gzip -t arch/arm64/boot/Image.gz` → OK.
- `tail -c <dtb-size> Image.gz-dtb | cmp - x00i.dtb` → **identical**; the appended DTB is the exact board DTB.
- Full `vmlinux` link completed after the FTS chip-table edit; the later DTS comment edit triggered only an incremental DTB rebuild. Both exited 0.
- **0 compiler warnings, 0 errors** in the final build log.
- One pre-existing vendor modpost section-mismatch warning appears on a full `vmlinux` link (`cpr_regulator_init` exported from `.init.text`). It is unrelated to X00I, does not fail the build, and is documented in §8.

> Phase 2 is a build milestone. No hardware boot, display bring-up, touch calibration, charger measurement, or userspace validation has been performed yet. Those are the first tasks of Phase 3.

---

## 1. Verified repository state and workspace layout

All kernel/DTS work lives in WSL 2 Ubuntu-22.04 under `/home/sw1ft/zenfone4max-4.19-port/`, not on NTFS.

| Repo | Ref | Tip used |
|---|---|---|
| Kernel | `mithorium/a13/master` | `b22b61aa0` |
| Xiaomi DTS | `dts/mi8937/4.19/master` | `eca0b0d` |
| Vendor-legacy DTS | `kernel_devicetree_msm-4.19` | `918f25d` |
| `techpack-xiaomi-msm8937` | — | `8bb3e9b` |
| `techpack-camera-legacy` | — | `a724136` |
| `prima` | — | `7fbe512` |
| `kernel_manifest` | — | `377a64a` |

Relevant symlinks inside `kernel/`:

```text
arch/arm64/boot/dts/xiaomi-msm8937 -> ../../../../../dts-xiaomi-msm8937
arch/arm64/boot/dts/vendor-legacy   -> ../../../../../dts-vendor-legacy
scripts/dtc/include-prefixes/qcom   -> ../../../arch/arm64/boot/dts/vendor-legacy/qcom
drivers/staging/prima               -> ../../../prima
techpack/camera-legacy              -> ~/zenfone4max-4.19-port/techpack-camera-legacy
techpack/camera-legacy-m            -> ~/zenfone4max-4.19-port/techpack-camera-legacy-m
```

The `qcom/...` include prefix is why the board DTS can keep the standard Qualcomm include names while the base DTS physically lives in the separate `vendor-legacy` module.

---

## 2. DTS layout and include chain

The board follows the existing `prada` layout: a top-level `.dts` in the Xiaomi DTS repo and a per-board `x00i/` directory of fragments. The base Qualcomm/PMI8950 DTS comes from `vendor-legacy`, never from the 3.18 tree.

### 2.1 File map

| File | Lines | Purpose |
|---|---:|---|
| `dts-xiaomi-msm8937/x00i.dts` | 23 | Top-level board: base includes, camera delete fragment, board model/board-id/pmic-id |
| `dts-xiaomi-msm8937/x00i/x00i.dtsi` | 7 | Ordered include list for the board fragments |
| `dts-xiaomi-msm8937/x00i/soc.dtsi` | 27 | Secure-region memory map, USB PHY init, MDSS LDO mode, SD card detect |
| `dts-xiaomi-msm8937/x00i/pinctrl.dtsi` | 37 | MDSS VSN/VSP workaround pins, SD command/data drive strength |
| `dts-xiaomi-msm8937/x00i/display.dtsi` | 42 | Panel selection, supplies, MDSS GPIOs, IBB 20 ms override, WLED PFET delete |
| `dts-xiaomi-msm8937/x00i/touchscreen.dtsi` | 50 | FT5436 node and gen-vkeys node |
| `dts-xiaomi-msm8937/x00i/keys.dtsi` | 10 | Removes the stock MTP camera keys |
| `dts-xiaomi-msm8937/x00i/battery.dtsi` | 40 | ASUS battery profile selection, charger and FG tuning |
| `dts-xiaomi-msm8937/x00i/led.dtsi` | 37 | PMI8950 MPP2 green notification LED and PMI8950 PWM |
| `dts-xiaomi-msm8937/x00i/panel/dsi-panel-ili9885-fhd-video.dtsi` | 77 | Ported ILI9885 1080x1920 video panel |
| `dts-xiaomi-msm8937/x00i/batterydata/batterydata-asus1516-5000mah-1st.dtsi` | 68 | ASUS/Huaqin C11P1612 5000 mAh FG profile |

### 2.2 Include chain

```text
x00i.dts
├── qcom/msm8937.dtsi                         (vendor-legacy base SoC)
├── qcom/msm8937-pmi8950-mtp.dtsi             (vendor-legacy MTP + PMI8950 board)
├── common/fragments/delete-msm89x7-camera-sensor-mtp.dtsi
└── x00i/x00i.dtsi
    ├── soc.dtsi
    ├── pinctrl.dtsi
    ├── display.dtsi
    │   └── panel/dsi-panel-ili9885-fhd-video.dtsi
    ├── touchscreen.dtsi
    ├── keys.dtsi
    ├── battery.dtsi
    │   └── batterydata/batterydata-asus1516-5000mah-1st.dtsi
    └── led.dtsi
```

The top-level board identity is:

```dts
/ {
	model = "ASUS ZenFone 4 Max (X00I)";
	compatible = "asus,x00i", "qcom,msm8937-mtp", "qcom,msm8937", "qcom,mtp";
	qcom,board-id = <8 0>;
	qcom,pmic-id = <0x10019 0x010011 0x0 0x0>;
};
```

`board-id = <8 0>` and `pmic-id = <0x10019 0x010011 0x0 0x0>` are taken verbatim from the 3.18 `msm8937-pmi8950-mtp-X00I.dts`.

### 2.3 DTB build gate

`dts-xiaomi-msm8937/Makefile`:

```make
dtb-$(CONFIG_MACH_ASUS_X00I) += x00i.dtb
dtb-$(CONFIG_MACH_XIAOMI_LAND) += land.dtb
...
```

`CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE_NAMES="xiaomi-msm8937/x00i"` selects the board DTB for the appended image.

---

## 3. Platform Kconfig

New file: `kernel/drivers/platform/asus/Kconfig`.

| Symbol | Type | Selects | Meaning |
|---|---|---|---|
| `MACH_ASUS` | bool | — | Top-level ASUS platform support |
| `MACH_ASUS_2017` | bool | `MACH_ASUS` | 2017 ASUS devices |
| `MACH_ASUS_2018` | bool | `MACH_ASUS` | 2018 ASUS devices |
| `MACH_ASUS_X00H` | bool | `MACH_ASUS_2017` | ZenFone 4 Max X00H / ZC520KL (deferred) |
| `MACH_ASUS_X00I` | bool | `MACH_ASUS_2017` | ZenFone 4 Max X00I / ZC554KL |
| `MACH_ASUS_X00P` | bool | `MACH_ASUS_2018` | ZenFone Max M1 X00P |
| `MACH_ASUS_X00R` | bool | `MACH_ASUS_2018` | ZenFone Live L1 X00R |

`kernel/drivers/platform/Kconfig` now sources it:

```diff
 source "drivers/platform/msm/Kconfig"
+
+# ASUS platform/board symbols
+source "drivers/platform/asus/Kconfig"
```

The menu is intentionally structured like the 3.18 ASUS Kconfig so later per-board driver gates (`CONFIG_MACH_ASUS_2017`) can be added without reworking the symbol hierarchy. X00I is the only board enabled in Phase 2.

---

## 4. Defconfig

New file: `kernel/arch/arm64/configs/vendor/x00i_defconfig` — **794 lines**.

It is a vendor MSM8937 defconfig with a dedicated X00I/ASUS section and the Mi-Thorium `common.config` options appended. The relevant enabled symbols are:

| Area | Symbols |
|---|---|
| Board / DTB | `CONFIG_MACH_ASUS_X00I=y`, `CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE=y`, `CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE_NAMES="xiaomi-msm8937/x00i"`, `CONFIG_OF_IGNORE_QCOM_VENDOR_DTS=y` |
| Display | `CONFIG_FB_MSM=y`, `CONFIG_FB_MSM_MDSS=y`, `CONFIG_FB_MSM_MDSS_WRITEBACK=y`, `CONFIG_FB_MSM_MDSS_DSI_CTRL_STATUS=y`; `CONFIG_DRM` is **not** set |
| Touch | `CONFIG_INPUT_TOUCHSCREEN=y`, `CONFIG_TOUCHSCREEN_FTS=y`, `CONFIG_TOUCHSCREEN_FTS_DIRECTORY="focaltech_touch"`, `CONFIG_TOUCHSCREEN_GEN_VKEYS=y` |
| Charger / FG | `CONFIG_QPNP_SMBCHARGER=y`, `CONFIG_QPNP_FG=y` |
| Regulators | `CONFIG_REGULATOR_RPM_SMD=y`, `CONFIG_REGULATOR_QPNP_LABIBB=y` |
| LED / haptics | `CONFIG_LEDS_QPNP=y`, `CONFIG_LEDS_QPNP_FLASH=y`, `CONFIG_LEDS_QPNP_WLED=y`, `CONFIG_LEDS_QPNP_HAPTICS=y`, `CONFIG_PWM_QPNP=y` |
| Storage | `CONFIG_MMC=y`, `CONFIG_MMC_BLOCK=y`, `CONFIG_MMC_SDHCI=y`, `CONFIG_MMC_SDHCI_MSM=y` |
| USB | `CONFIG_USB_MSM_OTG=y`, `CONFIG_USB_EHCI_MSM=y`, `CONFIG_USB_GADGET=y`, `CONFIG_USB_CONFIGFS=y` |
| Android plumbing | `CONFIG_ANDROID_VENDOR_HOOKS=y`, `CONFIG_ION_LEGACY=y`, `CONFIG_PSTORE*`, `CONFIG_ZRAM_DEFAULT_COMP_ALGORITHM="lz4"`, `CONFIG_LZ4_*` |
| Wi-Fi (config only) | `CONFIG_PRONTO_WLAN=y` |

Deliberate choices:

- **Legacy FB MDSS, not DRM.** The 4.19 vendor-legacy display stack used by MSM8937 is `CONFIG_FB_MSM`/`FB_MSM_MDSS`. `CONFIG_DRM` stays off, which is why the FTS driver needs the DRM guard described in §6.2.
- **No GT9xx / Himax.** Phase 1 established the X00I unit is FocalTech FT5436. Those drivers are not enabled.
- **No fingerprint, camera sensor, MSM audio card, or device sensors yet.** Those are later phases. `CONFIG_SND_SOC=y` is only the generic ALSA SoC core inherited from the shared vendor config; `CONFIG_SND_SOC_MSM8937` is absent. `CONFIG_SENSORS_SSC=y` is only the SSC time-sync helper, not a device sensor driver. Fingerprint and camera-sensor symbols are not enabled.
- **`CONFIG_BACKLIGHT_CLASS_DEVICE` is off.** The PMI8950 WLED is used through the legacy LED-class trigger path (§5.2), matching the FB-MDSS code path.
- **`CONFIG_MSM_HSUSB_PHY` is not the right symbol here.** The 4.19 MSM8937 USB stack is `USB_MSM_OTG` + `USB_EHCI_MSM`; the controller/PHY init sequence is in the `qcom,hsusb-otg` node.

Regenerate the build config with:

```bash
make ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-gnu- vendor/x00i_defconfig
```

---

## 5. Board DTS detail

### 5.1 Memory map, USB, storage

`soc.dtsi` preserves the 3.18 X00I secure-memory layout:

| Region | 3.18 X00I / 4.19 X00I value | Base MTP value |
|---|---|---|
| `other_ext_mem` | `<0x0 0x84a00000 0x0 0x1e00000>` | `<0x0 0x85b00000 0x0 0xd00000>` |
| `qcom_seecom` | `<0x84a00000 0x1900000>` | `<0x85b00000 0x800000>` |

This keeps the Android firmware’s view of the secure region identical to the 3.18 bootloader contract.

USB:

```dts
&usb_otg {
	qcom,hsusb-otg-phy-init-seq = <0x33 0x80 0x33 0x81
					0x23 0x82 0x30 0x83 0xffffffff>;
};
```

The decompiled DTB contains the same sequence in `usb@78db000` (`compatible = "qcom,hsusb-otg"`), with the base supplies (`hsusb_vdd_dig`, `HSUSB_1p8`, `HSUSB_3p3`, `vbus_otg`) intact.

microSD card detect:

```dts
&sdhc_2 {
	cd-gpios = <&tlmm 67 0x0>;
};
```

Flags are `0x0` (active-high), matching the 3.18 X00I board rather than the 4.19 MTP default `0x1`. `sdhc_2` is `status = "ok"` in the final DTB; `cd-gpios` is `<0x6b 0x43 0x0>` (TLMM phandle + GPIO67 + flags 0).

### 5.2 Display / MDSS

#### Panel port

The 4.19 vendor-legacy tree has **no ILI9885 panel**, so the 3.18 panel was ported from:

```text
import-3.18/arch/arm/boot/dts/qcom/asus/2017/X00I/common/display/
    dsi-panel-ili9885-fhd-video-dj.dtsi
```

to:

```text
dts-xiaomi-msm8937/x00i/panel/dsi-panel-ili9885-fhd-video.dtsi
```

The panel is a 1080x1920, 60 fps, 4-lane DSI video-mode panel. Properties kept from 3.18 include the full init/off command sequences, porch timings, lane map, and the 12-byte `qcom,mdss-dsi-panel-timings` array. 4.19-only parser requirements were added:

- `qcom,mdss-dsi-panel-controller = <&mdss_dsi0>;`
- `qcom,mdss-dsi-panel-destination = "display_1";` (matches 4.19 stock panels)
- `qcom,panel-supply-entries = <&dsi_panel_pwr_supply>;`

The decompiled panel node shows:

```text
qcom,mdss-dsi-panel-width       = <0x438>   /* 1080 */
qcom,mdss-dsi-panel-height      = <0x780>   /* 1920 */
qcom,mdss-dsi-panel-timings     = <0x6f362400 0x666a2a3a 0x2d030400>
qcom,mdss-dsi-t-clk-post        = <0x1e>
qcom,mdss-dsi-t-clk-pre         = <0x38>
qcom,mdss-dsi-bl-pmic-control-type = "bl_ctrl_wled"
qcom,mdss-dsi-reset-sequence    = <0x1 0x14 0x0 0x14 0x1 0x78>
```

#### Panel supplies and IBB timing

The board reuses the vendor panel supply node:

```dts
&dsi_ili9885_fhd_vid {
	qcom,panel-supply-entries = <&dsi_panel_pwr_supply>;
};
```

`dsi_panel_pwr_supply` provides four entries: `vdd`, `vddio`, `lab`, `ibb`. The 3.18 PMI8950 MTP used an IBB post-on delay of **20 ms**; the 4.19 shared `msm8937-mdss-panels.dtsi` node defaults to 10 ms. The board override is:

```dts
&dsi_panel_pwr_supply {
	qcom,panel-supply-entry@3 {
		qcom,supply-post-on-sleep = <20>;
	};
};
```

The decompiled `qcom,panel-supply-entry@3` is the `ibb` entry with `qcom,supply-post-on-sleep = <0x14>`. The base PMI8950 LAB/IBB mode `"lcd"` and `qcom,qpnp-ibb-discharge-resistor = <32>` remain in place.

#### MDSS GPIOs

```dts
qcom,platform-te-gpio          = <&tlmm 24 0>;
qcom,platform-enable-gpio      = <&tlmm 99 0>;
qcom,platform-reset-gpio       = <&tlmm 60 0>;
qcom,platform-bklight-en-gpio  = <&tlmm 98 0>;
```

The 4.19 MDSS driver parses all four (`mdss_dsi.c`), so the X00I values override the stock MTP’s reset 61/backlight 59 without extra code. The pinctrl states are named `mdss_default`/`mdss_sleep`, matching `MDSS_PINCTRL_STATE_DEFAULT`/`SLEEP`.

#### VSN/VSP workaround

The 3.18 board drove panel VSN/VSP enable on GPIO45/GPIO46 via `qcom,platform-vsn-gpio`/`qcom,platform-vsp-gpio`. The 4.19 FB-MDSS driver has no parser for those properties. The pins are therefore kept in the `mdss_dsi_active`/`mdss_dsi_suspend` pinctrl states as a bring-up workaround:

```dts
&mdss_dsi_active {
	mux    { pins = "gpio60", "gpio45", "gpio46", "gpio98", "gpio99"; };
	config { pins = "gpio60", "gpio45", "gpio46", "gpio98", "gpio99"; };
};
```

This is intentional and documented in the DTS. If hardware bring-up shows the pins must be toggled in a specific order, that becomes a small MDSS driver change in Phase 3.

#### WLED / backlight

`CONFIG_LEDS_QPNP_WLED=y` selects the legacy PMI8950 WLED node (`compatible = "qcom,qpnp-wled"`). The board matches 3.18 by deleting the external PFET property:

```dts
#ifndef CONFIG_BACKLIGHT_QCOM_WLED
&wled {
	/delete-property/ qcom,en-ext-pfet-sc-pro;
};
#endif
```

Because `CONFIG_BACKLIGHT_QCOM_WLED` is off, the legacy branch is active and `qcom,en-ext-pfet-sc-pro` is removed from the final DTB (verified count = 0). The WLED LED keeps `linux,default-trigger = "bkl-trigger"`; `mdss_dsi_panel.c` registers the matching simple LED trigger when `CONFIG_BACKLIGHT_CLASS_DEVICE` is off, so brightness flows through the LED trigger path.

### 5.3 Touch

```dts
&i2c_3 {
	status = "okay";

	focaltech@38 {
		compatible = "focaltech,fts_ts";
		reg = <0x38>;
		interrupt-parent = <&tlmm>;
		interrupts = <65 0x2008>;

		vdd-supply = <&pm8937_l10>;
		vcc_i2c-supply = <&pm8937_l5>;

		pinctrl-names = "pmx_ts_active", "pmx_ts_suspend", "pmx_ts_release";
		pinctrl-0 = <&ts_int_active &ts_reset_active>;
		pinctrl-1 = <&ts_int_suspend &ts_reset_suspend>;
		pinctrl-2 = <&ts_release>;

		focaltech,reset-gpio = <&tlmm 64 0x0>;
		focaltech,irq-gpio = <&tlmm 65 0x0>;
		focaltech,display-coords = <0 0 720 1280>;
		focaltech,max-touch-number = <10>;
	};
};
```

- Bus: `i2c_3` = `i2c@78b7000` (BLSP1 QUP3), the same bus the 3.18 X00I used.
- IRQ/reset: GPIO65 / GPIO64; the 4.19 base `ts_int_active`/`ts_reset_active` states already use those pins.
- Supplies: `vdd = pm8937_l10` (DTB phandle `0xaa`) and `vcc_i2c = pm8937_l5` (DTB phandle `0x99`). These match the 3.18 X00I board; do **not** copy prada’s `pm8937_l6` for `vcc_i2c`.
- The panel is 1080x1920 but touch reports in the 720x1280 Android coordinate space, exactly as in 3.18. Android handles the scaling.

#### FT5436 chip-ID fix (critical)

This was the one functional bug that a pure DTS port would have missed.

The ASUS 3.18 X00I driver lives at `drivers/input/touchscreen/asus/X00I/ft5436/`; its `focaltech_config.h` sets `FTS_CHIP_TYPE _FT5435` and its `focaltech_common.h` uses:

```c
#define FTS_CHIP_TYPE_MAPPING \
	{{0x02, 0x54, 0x22, 0x54, 0x22, 0x00, 0x00, 0x54, 0x2C}}
```

i.e. the FT5436-class controller on this board reports **0x5422** through `FTS_REG_CHIP_ID` / `FTS_REG_CHIP_ID2`. The 4.19 in-tree FocalTech V3.1 driver had a single hardcoded FT3518 entry:

```c
#define FTS_CHIP_TYPE_MAPPING \
	{{0x81, 0x54, 0x52, 0x54, 0x52, 0x00, 0x00, 0x54, 0x5C}}
```

`fts_get_chip_types()` requires both ID bytes to match, and `fts_ts_probe()` treats a mismatch as fatal (`"not focal IC, unregister driver"`). On X00I the probe would therefore fail and touch would never appear.

Fix in `kernel/drivers/input/touchscreen/focaltech_touch/focaltech_common.h`: the ASUS FT5436 entry was added alongside the existing FT3518 entry:

```c
#define FTS_CHIP_TYPE_MAPPING { \
	{0x81, 0x54, 0x52, 0x54, 0x52, 0x00, 0x00, 0x54, 0x5C}, \
	{0x02, 0x54, 0x22, 0x54, 0x22, 0x00, 0x00, 0x54, 0x2C}, \
}
```

`FTS_CHIP_TYPE` itself is intentionally left at `_FT3518`. Its compile-time flags are `FTS_CHIP_IDC = 0` and `FTS_HID_SUPPORTTED = 0`, which is exactly what the 3.18 X00I `_FT5435` config used (non-incell, non-HID). The 4.19 `_FT5436` constant is `0x54360402`, which has the HID bit set and would enable the HID2STD recovery path the X00I firmware does not use. The matched table entry supplies `ids.type = 0x02` for the firmware-upgrade matcher, same family code as 3.18.

Verified in the shipped `vmlinux`: the two 16-byte entries are adjacent at file offsets `0x1c58178` (FT3518) and `0x1c58188` (FT5436).

#### Capacitive Back/Menu keys

The 3.18 X00I used `qcom,gen-vkeys`, not the FTS key parser. The port keeps that decision:

```dts
&soc {
	gen-vkeys {
		compatible = "qcom,gen-vkeys";
		label = "fts_ts";
		qcom,disp-maxx = <720>;
		qcom,disp-maxy = <1280>;
		qcom,panel-maxx = <720>;
		qcom,panel-maxy = <1400>;
		qcom,key-codes = <158 139>;
		qcom,y-offset = <0>;
	};
};
```

- Key codes: `158` = BACK, `139` = MENU.
- `label` must be `fts_ts` because the 4.19 FTS driver names its input device `fts_ts`; Android looks for `/sys/board_properties/virtualkeys.fts_ts`.
- `focaltech,have-key` is deliberately **not** set. The 3.18 X00I FTS driver did not enable its key parser; the capacitive row is synthesized from the y=1280..1400 touch area.
- The gen-vkeys driver only publishes the sysfs property; it does not emit key events itself. Android userspace must consume it. If the target Android build expects a different input name, the keylayout/IDC or the label must be adjusted in Phase 3.

#### FTS voltage note

The FTS driver requests 3.0–3.3 V on `vdd`; `pm8937_l10` is 2.8–3.0 V. This is acceptable and matches prada/ulysse, which use the same `pm8937_l10` rail. `regulator_check_voltage()` clamps the request to the rail maximum (3.0 V). No DTS change was made.

### 5.4 Keys

- Volume-up: TLMM GPIO91, active-low, `KEY_VOLUMEUP` (115). The final DTB has one `gpio_keys` child (`vol_up`) with `gpios = <0x6b 0x5b 0x1>`.
- Power: PM8937 PON `pon_1`, `linux,code = <116>` (`KEY_POWER`).
- Volume-down: PM8937 PON `pon_2`, `linux,code = <114>` (`KEY_VOLUMEDOWN`).
- The stock MTP camera focus/snapshot descendants are deleted in `keys.dtsi`; the final DTB has no `camera_focus`/`camera_snapshot` nodes.
- No GPIO volume-down key was invented; the PMIC PON block is the authoritative path.

### 5.5 Battery, charger, fuel gauge

Battery profile: ASUS/Huaqin **C11P1612**, 5000 mAh, from:

```text
import-3.18/arch/arm/boot/dts/qcom/asus/2017/X00I/common/
    batterydata-asus1516-5000mah-1st.dtsi
```

The `mtp_batterydata` node deletes the stock itech/ascent profiles and includes the ASUS profile. Key values in the final DTB:

| Property | Value |
|---|---|
| `qcom,nom-batt-capacity-mah` | 5000 |
| `qcom,max-voltage-uv` | 4,400,000 |
| `qcom,batt-id-kohm` | 51 |
| `qcom,battery-type` | `C11P1612-O-01-0001-14.2016.1703.120` |
| `qcom,checksum` | `0x3CDD` |
| FG GUI version | `PMI8950GUI - 2.0.0.16` |

Charger (`&qpnp_smbcharger`):

```dts
/delete-property/ qcom,parallel-usb-min-current-ma;
/delete-property/ qcom,parallel-usb-9v-min-current-ma;
/delete-property/ qcom,parallel-allowed-lowering-ma;

qcom,float-voltage-mv = <4380>;
qcom,float-voltage-comp = <16>;
qcom,fastchg-current-ma = <2000>;
qcom,fastchg-current-comp = <1200>;
qcom,resume-delta-mv = <100>;
qcom,dc-psy-type = "Mains";
qcom,dc-psy-ma = <2000>;
qcom,thermal-mitigation = <2000 1500 1000 800>;
```

The base PMI8950 node provides `io-channels = <&pmi8950_vadc VADC_VCHG_SNS_LEGACY>` with `io-channel-names = "vchg_sns"`; the final DTB shows `<0x92 0x3>`. The 3.18-only `qcom,mpp1-vadc`/`qcom,vchg_sns-vadc`/`qcom,vchg-adc-channel-id` properties are not parsed by 4.19 and were not carried over.

Fuel gauge (`&qpnp_fg`):

```dts
qcom,resume-soc = <98>;
qcom,fg-iterm-ma = <200>;
qcom,fg-chg-iterm-ma = <150>;
qcom,fg-cc-cv-threshold-mv = <4370>;
qcom,vbat-estimate-diff-mv = <240>;
qcom,ext-sense-type;
qcom,hold-soc-while-full;
qcom,warm-bat-decidegc = <599>;
qcom,cool-bat-decidegc = <1>;
qcom,hot-bat-decidegc = <600>;
qcom,cold-bat-decidegc = <0>;
qcom,fg-cutoff-voltage-mv = <3400>;
qcom,irq-volt-empty-mv = <3350>;
```

All of these are parsed by the 4.19 `qpnp-fg` driver.

### 5.6 Notification LED

The X00I notification LED is **PMI8950 MPP2**, driven by LPG/PWM channel 0:

```dts
&spmi_bus {
	qcom,pmi8950@2 {
		qcom,leds@a100 {
			qcom,led_mpp_2 {
				label = "mpp";
				linux,name = "green";
				linux,default-trigger = "none";
				qcom,default-state = "off";
				qcom,max-current = <40>;
				qcom,current-setting = <5>;
				qcom,id = <6>;

				qcom,mode = "pwm";
				qcom,pwm-channel = <0>;
				pwms = <&pmi8950_pwm 0 0>;
				pwm-names = "green";
				qcom,source-sel = <8>;
				qcom,pwm-us = <1000>;
				qcom,mode-ctrl = <0x60>;
				qcom,pwm-use-blink;
				qcom,pwm-blink-onms = <200>;
				qcom,pwm-blink-offms = <1800>;
			};
		};
	};
};

&pmi8950_pwm {
	status = "okay";
	qcom,dtest-line = <1>;
	qcom,dtest-output = <1>;
};
```

The final DTB has `qcom,leds@a100`, `linux,name = "green"`, max current `0x28` (40 mA), and the blink timing values. The 4.19 `leds-qpnp` driver currently ignores the ASUS `qcom,pwm-use-blink`/blink-onms/blink-offms properties without failing probe; real blink behavior is the Phase 3 LED patch. PM8937 MPP2 is `pa_therm1` (a different PMIC), so there is no conflict with PMI8950 MPP2.

### 5.7 Pinctrl and SD tuning

`pinctrl.dtsi` keeps the 3.18 SD command/data drive strength at 10 mA:

```dts
&sdc2_cmd_on  { config { drive-strength = <10>; }; };
&sdc2_data_on { config { drive-strength = <10>; }; };
```

The MDSS VSN/VSP workaround pins are described in §5.2.

**Deferred:** the 3.18 X00I pinctrl also remapped the primary MI2S word-select (`pri_tlmm_ws_act`/`pri_tlmm_ws_sus`) to GPIO50. The MSM8937 audio card is not enabled in the Phase 2 defconfig, so that remap is deliberately left for the audio phase rather than silently changing the shared MI2S pin.

---

## 6. Kernel changes outside the board DTS

Phase 2 required a small set of build/API fixes. They are intentionally minimal and are all listed here so they can be reviewed with the DTS.

### 6.1 FocalTech chip table

`drivers/input/touchscreen/focaltech_touch/focaltech_common.h` — added the ASUS FT5436 `0x5422` ID entry (§5.3). This is the only functional driver change required for touch probe.

### 6.2 FocalTech DRM guard

`drivers/input/touchscreen/focaltech_touch/focaltech_core.c` — `fts_ts_check_dt()` walked the DRM panel graph and returned `-ENODEV` when no DRM panel was found. This tree uses legacy FB-MDSS (`CONFIG_DRM=n`), so touch probe would fail before reaching the chip. The function is now:

```c
static int fts_ts_check_dt(struct device_node *np)
{
#if defined(CONFIG_DRM)
	... existing DRM panel lookup ...
#else
	/* Legacy FB MDSS: no DRM panel to match, boot straight away. */
	return 0;
#endif
}
```

### 6.3 Build fixes

| File | Change | Why |
|---|---|---|
| `arch/arm64/boot/Makefile` | `DTB_OBJS := $(shell find -L ...)` | The Xiaomi/vendor DTS trees are symlinked into `arch/arm64/boot/dts/`; plain `find` skipped them, so `Image.gz-dtb` was identical to `Image.gz` and contained no DTB |
| `drivers/platform/Kconfig` | source `drivers/platform/asus/Kconfig` | Registers the ASUS board symbols |
| `drivers/clk/qcom/Makefile` | `CFLAGS_clk-debug.o := -I$(src)` | `clk-debug.c` includes a local trace header; 4.19 kbuild does not add `$(src)` for it |
| `lib/fault-inject.c` | statement-style `WRITE_ONCE` | Clang rejects the value-returning `if (!WRITE_ONCE(...))` form used by the vendor tree |
| `drivers/media/platform/msm/camera_v2/Makefile` | `subdir-ccflags-y` with all camera header paths | 3.18 had a global include path; 4.19 scopes `ccflags-y` per directory, so cross-directory camera headers failed |
| `drivers/media/platform/msm/camera_v2/isp/Makefile` | added `-I .../camera_v2/isp` | ISP-local header resolution after the scoping change |
| `drivers/media/platform/msm/camera_v2/common/cam_smmu_api.c` | `#include "msm_camera_tz_util.h"` | Header is in the same `common/` directory; angle-bracket include relied on the old global path |
| `drivers/platform/msm/ipa/ipa_v2/Makefile` | `CFLAGS_ipa.o := -I$(src)` | `ipa_trace.h` is local and `define_trace.h` includes it as `./ipa_trace.h` |
| `arch/arm64/configs/vendor/x00i_defconfig` | `CONFIG_ANDROID_VENDOR_HOOKS=y` | 4.19 BPF/memory code references `__tracepoint_android_vh_*` unconditionally; without vendor hooks the `vmlinux` link fails |

The camera fixes are included now because the vendor camera_v2 objects are part of the full `Image.gz-dtb` build even though X00I camera sensors are not yet enabled. They are mechanical kbuild fixes, not camera bring-up.

---

## 7. Verification performed

### 7.1 Build

- Full tree build with the command in §0: **exit 0**.
- Full build after the FTS mapping: **exit 0**. The later DTS comment edit triggered only an incremental DTB rebuild: **exit 0**.
- `grep -c "warning:"` → 0; `grep -c "error:"` → 0 in the final build log.
- `Image`, `Image.gz`, `x00i.dtb`, `Image.gz-dtb` produced with the sizes and checksums in §0.
- `gzip -t Image.gz` → OK.
- Appended DTB compared byte-for-byte with `x00i.dtb` → identical.
- FTS mapping table confirmed in `vmlinux` (both entries adjacent).

### 7.2 Decompiled DTB checks

The DTB was decompiled with the in-tree `scripts/dtc/dtc` and inspected. All of the following were confirmed:

| Check | Verified value |
|---|---|
| Model / compatible | `ASUS ZenFone 4 Max (X00I)`, `asus,x00i`,`qcom,msm8937-mtp`,`qcom,msm8937`,`qcom,mtp` |
| Board / PMIC ID | `<0x8 0x0>` / `<0x10019 0x10011 0x0 0x0>` |
| Secure memory | `other_ext_mem = <0x0 0x84a00000 0x0 0x1e00000>`; `qseecom = <0x84a00000 0x1900000>` |
| Panel | `ili9885 fhd video mode dsi panel`, 1080x1920, 12-byte timings, t-clk 0x1e/0x38 |
| Panel supplies | `qcom,panel-supply-entries = <&dsi_panel_pwr_supply>`; IBB entry@3 `post-on-sleep = <0x14>` |
| MDSS GPIOs | TE 24, enable 99, reset 60, backlight 98 |
| MDSS pinctrl | `mdss_default`/`mdss_sleep`; GPIO60/45/46/98/99 in active/suspend |
| Touch | `focaltech,fts_ts` @0x38 on i2c_3; IRQ 65; reset 64; `vdd = pm8937_l10` (0xaa); `vcc_i2c = pm8937_l5` (0x99) |
| Touch coords | `<0 0 720 1280>`, max touches 10 |
| gen-vkeys | label `fts_ts`, 720x1280 display / 720x1400 panel, codes `<158 139>` |
| Keys | vol-up GPIO91; PON1 code 116; PON2 code 114; no camera keys |
| SD card | `cd-gpios = <&tlmm 67 0x0>`; `sdhc_2` status `ok` |
| Charger | float 4380 mV, comp 16, fastchg 2000 mA, comp 1200, resume 100, thermal `<2000 1500 1000 800>` |
| FG / battery | 5000 mAh, 4.4 V profile, C11P1612 type/checksum; FG tuning present |
| LED | PMI8950 MPP2, `green`, 40 mA, PWM channel 0, blink 200/1800 ms |
| WLED | legacy `qcom,qpnp-wled`; `qcom,en-ext-pfet-sc-pro` absent |
| USB | `qcom,hsusb-otg-phy-init-seq` present; supplies intact |

### 7.3 Known DTC warnings

Decompiling a full vendor DTB produces the usual Qualcomm unit-address/`#gpio-cells`/graph-port warnings from the base DTS. They are present in the base `msm8937-pmi8950-mtp.dtsi` and are not introduced by the X00I fragments. The board DTS build itself completes without new errors.

---

## 8. Known warnings, risks, and deliberate deferrals

### Build warning

The full `vmlinux` link emits one `modpost` section-mismatch warning:

```text
WARNING: vmlinux.o(___ksymtab+cpr_regulator_init+0x0): Section mismatch in
reference from the variable __ksymtab_cpr_regulator_init to the function
.init.text:cpr_regulator_init()
```

This is a pre-existing vendor CPR-regulator issue: the symbol is exported and annotated `__init`. It is unrelated to any X00I change, does not fail the build, and is not a compiler `-Werror` regression. It can be fixed later by dropping the export or the `__init` annotation.

### Functional risks to validate on hardware

1. **No boot test yet.** Everything below is static/build verification. First Phase 3 action is to flash `Image.gz-dtb` and capture `dmesg`.
2. **FT5436 ID.** The mapping assumes the controller reports `0x5422`, which is the ASUS 3.18 X00I mapping for this controller. If a unit reports a different ID, its entry must be added. The driver’s compile-time `FTS_CHIP_TYPE` remains `_FT3518` deliberately (non-incell/non-HID flags match the X00I 3.18 config).
3. **Backlight path.** `CONFIG_BACKLIGHT_CLASS_DEVICE` is off; brightness uses the legacy `bkl-trigger` LED path. Confirm the panel actually lights and dims on hardware.
4. **VSN/VSP.** GPIO45/46 are currently only muxed/configured in pinctrl, because 4.19 has no `qcom,platform-vsn-gpio`/`vsp-gpio` parser. If the panel needs an explicit enable order, a small MDSS driver change is required.
5. **Touch keys.** gen-vkeys only publishes `/sys/board_properties/virtualkeys.fts_ts`; Android userspace must consume it. The label is `fts_ts` because that is the 4.19 FTS input name.
6. **LED blink.** The notification LED node is wired, but ASUS blink properties are ignored until the Phase 3 `leds-qpnp` patch.
7. **Audio WS remap.** The 3.18 `pri_tlmm_ws_act`/`sus` GPIO50 remap is deferred while the MSM audio card is disabled.
8. **Firmware upgrade.** The FTS sysfs upgrade path is present but untested; the chip-table entry supplies the `0x02` family type for its matcher.
9. **Camera.** The CCI camera/actuator/eeprom nodes are deleted by the board fragment; the flash node remains inert. Camera bring-up is a later phase.
10. **Wi-Fi/BT/sensors/fingerprint.** `CONFIG_PRONTO_WLAN=y` is present, but no Wi-Fi/BT firmware or calibration validation was done. Device sensor drivers and fingerprint are not enabled in Phase 2.

### Repository hygiene

No changes are committed. The kernel has 10 modified files plus the new `x00i_defconfig` and `drivers/platform/asus/` directory. The Xiaomi DTS repo has the modified `Makefile`, new `x00i.dts`, and the `x00i/` tree; its `x00i.dtb` and `.x00i.dtb.*` build intermediates are untracked and must not be committed.

---

## 9. Phase 3 starting point

1. Flash `Image.gz-dtb` and boot with the X00I bootloader; capture the full kernel log.
2. Confirm the panel probes (`ili9885 fhd video mode dsi panel`), backlight responds, and MDSS does not stall on the VSN/VSP pins.
3. Confirm the FT5436 probes (`get ic information, chip id = 0x5422`), touch coordinates map correctly, and `/sys/board_properties/virtualkeys.fts_ts` is present.
4. Confirm charger detection, float voltage, fast-charge current, FG profile selection (`C11P1612`), and battery capacity.
5. Confirm volume-up, PON power/volume-down, microSD card detect on GPIO67, USB peripheral/host, and eMMC.
6. Then proceed in the agreed order: LED blink patch, audio (including GPIO50 WS), sensors, fingerprint, Wi-Fi/BT, camera.

---

## 10. Sign-off

Phase 2 is complete as a build milestone:

- [x] Board DTS lives in the Xiaomi DTS repo; base DTS comes from `vendor-legacy`.
- [x] Platform Kconfig symbols and DTB gate added.
- [x] Minimal X00I defconfig created and regenerated.
- [x] ILI9885 panel, panel supplies, IBB 20 ms timing, MDSS GPIOs and pinctrl ported.
- [x] FT5436 touch, supplies, gen-vkeys, and the critical chip-ID table entry in place.
- [x] Keys, SD card detect, USB PHY, charger/FG, battery profile, notification LED wired.
- [x] Clang/LLVM `Image.gz-dtb` build exits 0 with no compiler warnings/errors.
- [x] Appended DTB byte-identical; DTB contents verified by decompilation.
- [ ] Hardware boot and peripheral validation — **Phase 3**.

**Phase 2 report status: ready for review.**
