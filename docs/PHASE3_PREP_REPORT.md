# Phase 3 Prep — Baseline tags, pstore/ramoops audit, and non-destructive TWRP repack

**Project:** ASUS ZenFone 4 Max — X00I / ZC554KL, MSM8937 + PMI8950  
**Target kernel:** Mi-Thorium `kernel_msm-4.19`, branch `mithorium/a13/master`, Linux **4.19.325**  
**Board DTS repo:** Mi-Thorium `kernel_devicetree_xiaomi-msm8937`, branch `dts/mi8937/4.19/master`  
**3.18 source of truth:** ASUS `android_kernel_asus_msm8937`, `lineage-18.1` (`d6a60bdad63f7b50edcd93ebc7790c1dab7ce09f`), mirror at `C:\Users\sw1ft\X00I-lineage\kernel\asus\msm8937.git`  
**Date:** 2026-12-05  
**Status:** Phase 3 prep complete — **build-verified, no hardware boot yet**. The next action is a temporary `fastboot boot` of a repacked TWRP image. **Do not flash `boot`.**

---

## 0. Result

All three Phase 3 prep steps are done:

1. **Phase 2 baseline committed and tagged** in both repositories as `phase2-x00i-build-ok`, without moving the tags later.
2. **pstore/ramoops audited and corrected** so the 4.19 kernel writes the same on-flash layout and format that the 3.18 X00I TWRP can read:
   - RAM region: `0xB0000000`, 4 MiB.
   - Console zone: 2 MiB at offset `0x0`.
   - pmsg zone: 2 MiB at offset `0x200000`.
   - record and ftrace zones: zero.
   - ECC: off.
   - pstore compression: disabled, matching 3.18.
3. **Non-destructive repack script prepared and tested** at `~/zenfone4max-4.19-port/tools/repack-x00i-boot.sh`. It replaces only the kernel/DTB components, leaves the TWRP ramdisk untouched, verifies every preserved field, and copies the result to the Windows `out\` folder for `fastboot boot`.

The exact TWRP image drop path is:

```
C:\Users\sw1ft\zenfone4max-4.19-port\incoming\x00i-twrp.img
```

The repacked image lands by default at:

```
C:\Users\sw1ft\zenfone4max-4.19-port\out\x00i-phase3-boot-<UTC>.img
```

---

## 1. Commits and tags

### Kernel repository — `~/zenfone4max-4.19-port/kernel`

| Item | Commit | Annotated tag object |
|---|---|---|
| Phase 2 baseline | `c90938710e5835a2d53ce544d99733bc91c47f39` | `c2aebbecabc825180abb5445327aa06c6c435fc9` |
| Phase 3 prep: uncompressed pstore | `a78d456ae76f9815233fcfc2dd6915781ef1807c` | `36e52f7894e7fa9fc29bda6e4f5097d22018915b` |

- Tags: `phase2-x00i-build-ok`, `phase3-prep-pstore`.
- `a78d456ae` changes only `arch/arm64/configs/vendor/x00i_defconfig` (6 insertions, 1 deletion): it removes `CONFIG_PSTORE_LZ4_COMPRESS=y` and explicitly disables deflate, LZO, LZ4, LZ4HC, 842, and ZSTD pstore compression.
- The kernel working tree is clean. No tag was moved.

### Board DTS repository — `~/zenfone4max-4.19-port/dts-xiaomi-msm8937`

| Item | Commit | Annotated tag object |
|---|---|---|
| Phase 2 baseline | `22bd949e0b71299c77b9d55c4708a884884ae483` | `de04e07c83f167e52e2d6dd9c1885bb7cc23ad8a` |
| Phase 3 prep: 3.18-matching ramoops | `eb61019e1f3013355a1f850ab38440e4d255d50b` | `72f131a55e76a55b8e19c51650381d5fc9f67385` |

- Tags: `phase2-x00i-build-ok`, `phase3-prep-ramoops`.
- `eb61019e` adds the `&reserved_memory` `ramoops@b0000000` node in `x00i/soc.dtsi`.
- The only untracked files are DTB build artifacts (`.x00i.dtb.*`, `x00i.dtb`); no source changes are uncommitted.

The Phase 2 tags intentionally still point at the pre-ramoops/pre-compression baseline. The boot-testable state is the two Phase 3 prep commits plus the rebuilt artifacts below.

---

## 2. pstore / ramoops audit

### 2.1 What the 3.18 X00I kernel actually does

The 3.18 source does **not** use the shared `asus/common/ramoops.dtsi` node at `0x9ff00000`. The runtime layout comes from the early parameter in `fs/pstore/ram.c`:

- `arch/arm64/configs/X00I_defconfig` line 684: `CONFIG_CMDLINE="ramoops_memreserve=4M"`.
- `ramoops_memreserve()` sets:
  - `mem_address = 0xB0000000`
  - `mem_size = 4M`
  - `console_size = size / 2` → 2 MiB
  - `pmsg_size = size / 2` → 2 MiB
  - `record_size = 0`
  - `ftrace_size = 0`
  - `dump_oops = 1`
- It calls `memblock_reserve(0xB0000000, 4M)` and registers the ramoops platform device.
- 3.18 defconfig: `CONFIG_PSTORE=y`, `CONFIG_PSTORE_RAM=y`, `CONFIG_PSTORE_CONSOLE=y`, `CONFIG_PSTORE_PMSG=y`, `CONFIG_PSTORE_LAST_KMSG=y`. The 3.18 pstore Kconfig has **no compression support**, so records are raw.

The `0x9ff00000` DTS node in `import-3.18/arch/arm/boot/dts/qcom/asus/common/ramoops.dtsi` is dead code for this device.

### 2.2 What the 4.19 DTB now says

The final `x00i.dtb` contains:

```dts
ramoops@b0000000 {
    compatible = "ramoops";
    reg = <0x0 0xb0000000 0x0 0x400000>;
    record-size = <0x0>;
    console-size = <0x200000>;
    ftrace-size = <0x0>;
    pmsg-size = <0x200000>;
    ecc-size = <0x0>;
};
```

It is under `&reserved_memory`, so the region is reserved before the driver probes, and contains no `ramoops@9ff00000` node. `reg` evaluates to exactly 4 MiB.

Why the old 3 MiB node was rejected: the 4.19 driver computes `dump_mem_sz = size - console_size - ftrace_size - pmsg_size`; 3 MiB minus 2 MiB console minus 2 MiB pmsg underflows. The corrected 4 MiB region makes `dump_mem_sz` zero, and the driver's `ramoops_init_przs()` returns immediately because `record_size` is zero.

### 2.3 Compression and cross-kernel readability

The 4.19 `.config` used for the final build now has:

```
CONFIG_PSTORE=y
CONFIG_PSTORE_CONSOLE=y
CONFIG_PSTORE_PMSG=y
CONFIG_PSTORE_RAM=y
# CONFIG_PSTORE_FTRACE is not set
# CONFIG_PSTORE_DEFLATE_COMPRESS is not set
# CONFIG_PSTORE_LZO_COMPRESS is not set
# CONFIG_PSTORE_LZ4_COMPRESS is not set
# CONFIG_PSTORE_LZ4HC_COMPRESS is not set
# CONFIG_PSTORE_842_COMPRESS is not set
# CONFIG_PSTORE_ZSTD_COMPRESS is not set
```

This matters because the TWRP/stock 3.18 pstore driver has no decompressor. A mismatched compressed record would be unreadable.

The on-flash structures were also compared directly:

| Check | 3.18 | 4.19 | Result |
|---|---|---|---|
| `struct persistent_ram_buffer` | `sig`, `atomic_t start`, `atomic_t size`, `data[]` | identical | compatible |
| Persistent RAM signature | `0x43474244` (`DBGC`) | identical | compatible |
| Record header | `====<sec>.<usec>-<type>\n`, microseconds | same, `%06lu` zero-pads usec | 3.18 parser accepts it |
| ECC | default off; no `ecc-size` | DTB `ecc-size = <0x0>` | off in both |
| Console zone start | `0xB0000000` | `0xB0000000` | identical |
| pmsg zone start | `0xB0200000` | `0xB0200000` | identical |

So a panic on the 4.19 kernel leaves a buffer that a later 3.18 TWRP/stock kernel can read from the same address, in the same format.

### 2.4 Final pre-boot artifacts

These replace the artifact table in `PHASE2_REPORT.md`; the Phase 2 table is the pre-ramoops/pre-compression build. The DTB is unchanged, but the kernel changed because pstore compression code was removed.

| Artifact | Size (bytes) | SHA-256 |
|---|---:|---|
| `arch/arm64/boot/Image` | 40,747,520 | `86c8d9ba9d140bab012de1b036a819294823361b3c7c6401e926cfde9d88076b` |
| `arch/arm64/boot/Image.gz` | 17,092,963 | `9bcc26d00f6f148a5cc32e7e102fcce8d6de290159cbc085cc80294bcda1e973` |
| `arch/arm64/boot/dts/xiaomi-msm8937/x00i.dtb` | 241,137 | `637bf2ab4163d0705e38c5d454eab4edb990a6b5c84783d318780d69188ce6b6` |
| `arch/arm64/boot/Image.gz-dtb` | 17,334,100 | `057d5f02c5f9ce6aa54d26b8b5c2b2e84c996d7ffcb67485469784d9ef30c929` |

Build:

```bash
cd ~/zenfone4max-4.19-port/kernel
make ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-gnu- -j24 Image.gz-dtb
```

Final build log: exit 0, **0 `warning:` lines, 0 `error:` lines**. `gzip -t Image.gz` passes, the gzip prefix of `Image.gz-dtb` equals `Image.gz`, and the appended DTB is byte-identical to `x00i.dtb`.

---

## 3. Repack tooling

### 3.1 Versions confirmed in WSL 2 (Ubuntu-22.04)

| Tool | Version / source |
|---|---|
| `mkbootimg` | `1:10.0.0+r36-9` (Ubuntu package) |
| `abootimg` | `0.6-1build1` (Ubuntu package) |
| `magiskboot` | extracted from Magisk APK `MAGISK_VER='31.1'`, versionCode `31100` |
| `gzip` | 1.10 |
| `dtc` | kernel in-tree `scripts/dtc/dtc` |

`magiskboot` is at `~/zenfone4max-4.19-port/tools/magiskboot`; the APK is at `~/zenfone4max-4.19-port/tools/magisk.apk`.

### 3.2 Why `magiskboot -n`

Default `magiskboot unpack` on an appended-DTB kernel tries to decompress the combined `Image.gz-dtb` blob and fails with:

```
[boot/compress.rs:297] invalid gzip header
```

`unpack -n` skips all decompression and splits the blob into `kernel` (`Image.gz`) and `kernel_dtb` (`x00i.dtb`). `repack -n` then rebuilds the image without recompressing the ramdisk or kernel. This also keeps the ramdisk byte-identical and avoids changing header sizes.

### 3.3 Script

Path:

```
~/zenfone4max-4.19-port/tools/repack-x00i-boot.sh
```

SHA-256:

```
dc0cfab29c68dbec828b8d592f56909a2ede1cf5ce6d14727f76794a98572d5a
```

What it does:

- Takes a TWRP/stock boot image as **read-only** input; records the SHA-256 before and after and aborts if it changed.
- Unpacks with `magiskboot unpack -n` and rejects non-gzip kernels and vendor_boot (header v3+) images.
- Detects the DTB layout:
  - `kernel_dtb` present → replace `kernel` with `Image.gz` and `kernel_dtb` with `x00i.dtb` (appended-DTB image).
  - `dtb` present → replace `kernel` with `Image.gz` and `dtb` with `x00i.dtb` (header-v2 separate-DTB image).
  - neither → replace `kernel` with `Image.gz-dtb` (kernel-only input).
- Repacks with `magiskboot repack -n`, preserving the ramdisk, second, extra, and recovery_dtbo components byte-for-byte.
- Preserves header version, pagesize, name, cmdline, component sizes, and formats. For v0/v1 it also diffs `abootimg` kernel/ramdisk/tags addresses.
- Preflight checks:
  - `Image.gz`, `Image.gz-dtb`, `x00i.dtb`, `.config`, and in-tree `dtc` exist.
  - gzip integrity and `Image.gz` prefix / `x00i.dtb` suffix.
  - `CONFIG_PSTORE`, `CONFIG_PSTORE_RAM`, `CONFIG_PSTORE_CONSOLE` are enabled.
  - **all** pstore compression algorithms are disabled.
  - DTB has `ramoops@b0000000` with `reg = <0x0 0xb0000000 0x0 0x400000>`, console 2 MiB, pmsg 2 MiB, record 0, ftrace 0, and no `ramoops@9ff00000`.
- Copies the output to the Windows `out\` folder when the Windows drive is available, then prints the exact `fastboot boot` command.

### 3.4 Test matrix

All tests used synthetic boot images built with `mkbootimg` from the final `Image.gz`, `Image.gz-dtb`, and `x00i.dtb`, with a realistic `ramoops_memreserve=4M` cmdline.

| Case | Result |
|---|---|
| v0 + appended DTB | exit 0; `kernel` + `kernel_dtb` verified, ramdisk byte-identical, output byte-identical to input |
| v0 + no split DTB | exit 0; kernel replaced with `Image.gz-dtb`, header/cmdline preserved |
| v2 + separate `dtb` | exit 0; `Image.gz` + `x00i.dtb` verified, output byte-identical to input |
| raw (uncompressed) kernel | exit 1 before repack: `input kernel format is 'raw'`; no output |
| paths with spaces | exit 0 |
| Windows `-o` path with backslashes | exit 0; fastboot command printed with a Windows path |
| default discovery + Windows copy | exit 0; input unchanged, output SHA verified in `out\` |

The scripts' work directories and logs are kept under `~/zenfone4max-4.19-port/out/repack-<UTC>-XXXX/` for diagnosis. The test images were removed after validation.

---

## 4. How to run the Phase 3 boot test

### Step 1 — drop the TWRP image

Copy the known-good X00I TWRP `.img` to:

```
C:\Users\sw1ft\zenfone4max-4.19-port\incoming\x00i-twrp.img
```

The filename is not mandatory, but it is the default the script looks for. If the `incoming\` folder contains exactly one other `*.img`, the script will find it; if it contains multiple, it stops and asks for an explicit path.

### Step 2 — repack

From WSL:

```bash
~/zenfone4max-4.19-port/tools/repack-x00i-boot.sh
```

Or with explicit paths (options must come before the input path):

```bash
~/zenfone4max-4.19-port/tools/repack-x00i-boot.sh \
    -o ~/zenfone4max-4.19-port/out/x00i-test.img \
    /path/to/twrp.img
```

The script prints the input SHA, the output SHA, the Windows output path, and the exact `fastboot boot` command.

### Step 3 — boot it temporarily

Use **only**:

```powershell
fastboot boot "C:\Users\sw1ft\zenfone4max-4.19-port\out\x00i-phase3-boot-<UTC>.img"
```

Do **not** run `fastboot flash boot`. This is a temporary RAM boot for validation. If the bootloader refuses a downloaded image, stop there; do not fall back to flashing without a stock boot backup and explicit confirmation.

### Step 4 — capture evidence

Once TWRP is up:

```bash
adb shell dmesg > dmesg-phase3.txt
adb shell cat /sys/fs/pstore/console-ramoops-0 > console-ramoops-0.txt
adb shell cat /proc/cmdline > cmdline-phase3.txt
adb shell uname -a > uname-phase3.txt
```

Expected:

- `uname -a` shows `4.19.325-MiThorium`.
- `/proc/cmdline` includes the TWRP cmdline, including `ramoops_memreserve=4M` if the original image had it. The 4.19 kernel ignores the parameter; the DTB node drives the layout.
- `/sys/fs/pstore/console-ramoops-0` exists and is readable.
- `dmesg` shows the ramoops probe at `0xB0000000`, 4 MiB, console 2 MiB, pmsg 2 MiB.

### Step 5 — hardware checklist

Validate in this order, before touching the camera:

1. Display and backlight (ILI9885 panel).
2. Touch (FT5436) and capacitive keys.
3. Charger detection, fuel gauge, battery profile.
4. Power/volume keys.
5. microSD card detect and I/O.
6. USB peripheral/ADB and MTP if available.
7. eMMC read/write and partition visibility.
8. Notification LED.
9. Wi-Fi/Bluetooth, sensors, audio, and camera last.

If the display or touch fails, capture `dmesg` before rebooting; the TWRP ramdisk's 3.18 kernel modules will not load under 4.19 (vermagic mismatch), so only built-in drivers can work.

---

## 5. Risks and notes

- **TWRP ramdisk modules:** the repack keeps the TWRP ramdisk untouched. Any `.ko` files shipped for the 3.18 kernel will fail to load under 4.19. Core display, touch, charger/FG, keys, SD, USB, and eMMC are built into the 4.19 kernel, so TWRP should still reach its UI; peripheral modules can fail without blocking the boot test.
- **AVB / verified boot:** repacking invalidates any AVB 1.0 signature. The bootloader must be unlocked; `fastboot boot` may still be refused by a locked or restrictive aboot. The script warns when it detects AVB.
- **No `ramoops_memreserve` in 4.19:** the 4.19 kernel has no such early parameter. A TWRP cmdline carrying `ramoops_memreserve=4M` is harmless; the DTB `ramoops@b0000000` node is authoritative.
- **Header versions:** the script supports boot header v0, v1, and v2. It rejects vendor_boot (v3+) images because X00I is an Android 7/8-era v0/v2 device.
- **Kernel format:** the script deliberately aborts on a raw/non-gzip input kernel rather than guessing. The current output kernel is `Image.gz` / `Image.gz-dtb`.
- **Phase 2 report hashes:** `PHASE2_REPORT.md` documents the pre-Phase-3 build. Use the artifact table in §2.4 of this report for the first hardware boot.

---

## 6. Next action

Drop the X00I TWRP image at:

```
C:\Users\sw1ft\zenfone4max-4.19-port\incoming\x00i-twrp.img
```

Then I will:

1. Run `repack-x00i-boot.sh` and report the input/output SHA-256.
2. Verify the repacked header, kernel blob, DTB, and unchanged ramdisk.
3. Hand over the exact `fastboot boot` command — **no flashing**.
4. Collect `dmesg`, `/proc/cmdline`, and `console-ramoops-0` after boot and begin the hardware checklist.
