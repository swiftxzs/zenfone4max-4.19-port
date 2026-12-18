# Mi-Thorium to ASUS X00ID (`ZC554KL`) Porting & Optimization Plan

## 1. Target & Base Overview

* **Target Device:** ASUS ZenFone 4 Max Pro (`X00ID` / `ZC554KL` / `X00I`)
* **SoC / GPU:** Qualcomm Snapdragon 435 (`MSM8940` / `msm8937` family, Cortex-A53) + Adreno 505
* **Partition Layout:** Treblized (`/system`, `/vendor`)
* **Upstream Base:** **Mi-Thorium** (`me-cafebabe`) — modular `MSM8917`/`MSM8937`/`MSM8940`/`SDM439` platform base supporting Android 11 through Android 17.
* **Reference Repositories:**
  * `Mi-Thorium/kernel_msm-4.19` (CIP LTS `4.19.325`, eBPF backports, ThinLTO, `zstd` ZRAM, OriginSU + SuSFS)
  * `Mi-Thorium/kernel_devicetree_msm-4.19`
  * `Mi-Thorium/android_device_xiaomi_mithorium-common`
  * `Mi-Thorium/proprietary_vendor_xiaomi_mithorium-common` (and `-4.19` blobs, `LA.UM.9.6.3.r1-06200-89xx.0`)
  * `Mi-Thorium/android_hardware_mithorium_common` & `vendor_qcom_opensource_wlan_prima`
  * Legacy `X00I` reference: `asus-msm8937-devs/android_kernel_asus_msm8937-4.9` and stock ASUS `3.18` source.

### Critical Upstream Caveats

1. **Prone to Force-Pushes:** Always fork or pin exact commit SHAs for all `Mi-Thorium` repos instead of tracking branches live.
2. **No Camera HAL1 on Linux `4.19`:** `kernel_techpack_camera-legacy` drops Camera HAL1 on `4.19`.
   * Use **`kernel_msm-4.9`** if easy Camera HAL1 bring-up on Android 12–14 is the top priority.
   * Use **`kernel_msm-4.19`** for maximum security, CIP LTS maintenance, modern eBPF, and Android 15–17 GSI compatibility.

---

## 2. Porting Breakdown for `X00ID`

### Tier 1: Direct Reuse (Low Friction)

Create a thin `device/asus/X00I` tree inheriting from `mithorium-common` (using `Mi-Thorium`'s generic `device/qualcomm/msm8937` or Palm PVG100 `MSM8940` tree as a non-Xiaomi reference):

* Common SEPolicy, VINTF/FCM manifests (`manifest_k4.9.xml` / `manifest_k4.19.xml`), USB `F_FS` MTP/PTP, `libshim` stubs, media VTS fixes, power-off alarm.
* Common QTI blobs: Adreno 505 EGL/GLES/Vulkan 1.1, media codecs, DRM, GPS, Bluetooth, Keymaster/Gatekeeper.
* R/CAF Display, Audio, Media HALs and `prima` WLAN driver.
* `twrp_device_xiaomi_mithorium-common` for recovery/FBE base.

### Tier 2: Board-Level Bring-Up (Medium Effort)

Diff `asus-msm8937-devs/android_kernel_asus_msm8937-4.9` against its base CAF `4.9` tag to isolate `X00I` board drivers and DTS/DTSI, then forward-port:

* **Display Panel DTSI:** 5.5" 720p DSI init commands, timings, and regulator GPIOs.
* **Touchscreen & Keys:** `X00I` touch IC driver, capacitive Back/Recents key mapping, and haptics/vibrator config.
* **Battery & Charging:** 5000 mAh battery / PMIC / SMB charging & OTG reverse-charge drivers + thermal profiles.
* **Audio Routing:** ASUS `mixer_paths_mtp.xml`, `audio_platform_info.xml`, and ACDB calibration blobs on top of Mi-Thorium's Audio HAL.
* **Sensors & LED:** `sensors.conf` / `hals.conf` and notification LED DTS nodes.
* **Modem / RIL:** Retain ASUS stock Pie baseband/modem/TZ firmware; verify `rmt_storage` and `subsystem_state_notifier` with `LA.UM.9.6.3` QMI/RIL.

### Tier 3: Known Blockers (High Effort)

* **Dual Rear Camera (16MP + 5MP Wide) & Front Camera:** Requires porting ASUS sensor/actuator/EEPROM kernel drivers, DTSI bindings, and shimming/patching Pie `mm-camera` blobs for HAL3 if targeting `4.19`.
* **Front Fingerprint Sensor (Home Button):** Mixed hardware (FPC / Goodix / CDFinger) tied to ASUS TrustZone applets. Keep ASUS FP kernel drivers + vendor blobs and port a custom biometrics HIDL/AIDL service.
* **Legacy Partition Sizes:** Keep builds Vanilla (no GApps) or consider retrofitting dynamic partitions if `/system` or `/vendor` overflows.

---

## 3. OS & Lightweight GSI Strategy

Mi-Thorium provides `boot.img` + `vendor.img`. For `/system`, either compile a full ROM (`LineageOS 18.1` / `22.2` / `23.2` / `24.0`) or flash a lightweight **Vanilla (`EXT4`)** GSI:

| GSI | Android Base | Variant / Notes |
| :--- | :--- | :--- |
| **AndyYan `lineage-21-pre-qpr2-td`** *(Recommended)* | Android 14 (LOS 21) | `arm64_bvN` (or `arm64_bvN-vndklite`). Full TrebleDroid patchset + Phh Treble Settings for legacy hardware. |
| **AndyYan `lineage-21-pre-qpr2-light`** | Android 14 (LOS 21) | `gsi_arm64_vN`. Minimal patchset; only use once `vendor.img` works cleanly without TrebleApp/VNDKLite hacks. |
| **TrebleDroid `treble_experimentations`** | Android 15 / 16 | `system-td-arm64-ab-vanilla.img.xz`. Pure bare-bones AOSP. |
| **RestlessOS (`treble_restlessos`)** | Android 17 | De-Googled Vanilla GSI with legacy-kernel BPF tolerance patches. |
| **eyzner `LineageOS-GSI`** | Android 17 (LOS 24.0) | `EXT4` (`arm64_buN4`) with Vanilla + Qualcomm IMS setup toggles. |

> **Filesystem Note:** `CONFIG_EROFS_FS=y` is enabled in `x00i_defconfig`; stick to `EXT4` GSIs unless `fstab` is also updated for EROFS.

---

## 4. Kernel (`boot.img`) Feature & Optimization Roadmap

Anything ported here persists across all GSI swaps:

* **Filesystems:**
  * `EROFS` (`CONFIG_EROFS_FS=y`) + `F2FS` (`CONFIG_F2FS_FS=y`) + `exFAT` (`CONFIG_EXFAT_FS=y`).
* **Memory & CPU:**
  * `zstd` (`CONFIG_CRYPTO_ZSTD=y`) / `lz4` ZRAM + `CONFIG_ZRAM_WRITEBACK=y`, `vm.swappiness` tunable up to 200.
  * `CONFIG_HZ_250=y` and `CONFIG_WQ_POWER_EFFICIENT_DEFAULT=y`.
  * Trim unused non-X00I drivers (`NFC_NQ`, `BTFM_SLIM_WCN3990`, `QPNP_SMB5`, `QPNP_LINEAR_CHARGER`, `QPNP_VM_BMS`).
  * Future: MGLRU backport, ThinLTO, and Cortex-A53 compiler tuning.
* **Networking & Security:**
  * **TCP BBR default (`CONFIG_DEFAULT_BBR=y`) + `fq` / `fq_codel`** packet schedulers.
  * **In-kernel WireGuard** (`CONFIG_WIREGUARD=y`).
  * **`iptables` TTL / HL** targets (`CONFIG_IP_NF_TARGET_TTL=y`, `CONFIG_IP6_NF_TARGET_HL=y`).
  * Future: KernelSU / OriginSU + SuSFS and Baseband Guard.
* **Hardware Utilities:**
  * **USB ConfigFS** HID & Mass Storage support (enabled).
  * Future: Battery charge limiter sysfs hook (80% cap), KCAL RGB calibration.

---

## 5. Vendor (`vendor.img`) Feature & Optimization Roadmap

* **Modernized AIDL HALs:** Replace legacy HIDL HALs with open-source **AIDL** implementations for **Light, Vibrator, Health, USB, Memtrack, and Power** (`libperfmgr` + `powerhint.json`) for Android 15–17+ GSI compatibility.
* **Vendor RRO Overlays (`vendor/overlay`):** Bake in `X00ID`-specific `power_profile.xml` (5000 mAh), auto-brightness lux curves, capacitive/home key behavior, and VoLTE/VoWiFi UI overlays.
* **Debloat & Tuning (`vendor/etc` & `init`):**
  * Strip unused QTI diagnostic/telemetry daemons (`diag_mdlog`, `qti_logkit`, verbose `cnss-daemon` logging) from `init.qcom.rc`.
  * Bake PSI-based `ro.lmk.*` thresholds, ZRAM defaults, and low-RAM Dalvik heap limits into `vendor/build.prop`.
  * Tune `thermal-engine.conf` and `WCNSS_qcom_cfg.ini` (`prima` Wi-Fi power-save/roaming).
* **Audio, Graphics & IMS:**
  * Clean gain staging in `mixer_paths_mtp.xml`.
  * Keep Mi-Thorium's `LA.UM.9.6.3` proprietary Adreno 505 blobs *(skip Mesa Turnip/Freedreno—incompatible with Android `kgsl`/Adreno 505)*.
  * Include QTI IMS vendor blobs + carrier MBN configs for VoLTE on Vanilla GSIs.

---

## 6. Staged Bring-Up Order

1. **Extract `X00I` Diff:** Diff `asus-msm8937-devs` `4.9` kernel against base CAF `4.9` to isolate all `X00I` drivers and DTS files.
2. **Fork & Pin:** Fork `Mi-Thorium` repos at known-good SHAs; scaffold `device/asus/X00I`.
3. **Stage 1 (Core Boot):** Kernel boot (`ramoops` / `pstore`) → Display panel → Touchscreen & capacitive keys. *(Done)*
4. **Stage 2 (Connectivity & Media):** `prima` Wi-Fi → Audio routing → RIL/Modem & VoLTE. *(In progress)*
5. **Stage 3 (Biometrics & Camera):** Fingerprint HAL → Dual Rear & Front Camera.
6. **Stage 4 (Hardening & Polish):** AIDL HALs, `vendor/overlay`, ZRAM/BBR/WireGuard/exFAT, and GSI validation.
