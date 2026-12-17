#!/usr/bin/env bash
# repack-x00i-boot.sh - non-destructive X00I Phase 3 boot-image repacker
#
# Replaces the kernel in a known-good ASUS X00I TWRP/stock boot image with
# the current 4.19 Image.gz/Image.gz-dtb and x00i.dtb.  The input image is
# read-only and is never modified.  The output is for `fastboot boot`, not
# `fastboot flash`.
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd -- "$SCRIPT_DIR/.." && pwd)
KERNEL_DIR="$ROOT/kernel"
IMAGE_GZ="$KERNEL_DIR/arch/arm64/boot/Image.gz"
IMAGE_GZ_DTB="$KERNEL_DIR/arch/arm64/boot/Image.gz-dtb"
DTB="$KERNEL_DIR/arch/arm64/boot/dts/xiaomi-msm8937/x00i.dtb"
KCONFIG="$KERNEL_DIR/.config"
DTC="$KERNEL_DIR/scripts/dtc/dtc"
MAGISKBOOT="$ROOT/tools/magiskboot"

WIN_USER="${WIN_USER:-sw1ft}"
WIN_ROOT="/mnt/c/Users/$WIN_USER/zenfone4max-4.19-port"
WIN_INCOMING="$WIN_ROOT/incoming"
WIN_OUT="$WIN_ROOT/out"
WSL_INCOMING="$ROOT/incoming"
OUT_ROOT="$ROOT/out"
DEFAULT_INPUT_NAME="x00i-twrp.img"

INPUT=""
OUTPUT=""
FORCE=0
JOB=""

usage() {
  cat <<EOF
Usage: tools/repack-x00i-boot.sh [options] [input.img]

Repack a known-good ASUS X00I TWRP (or stock) boot image with the current
4.19 Image.gz/Image.gz-dtb.  The input is read-only and is never modified.
The output is intended for \`fastboot boot\`, not \`fastboot flash\`.

Options:
  -o, --output PATH   output image (default: out/x00i-phase3-boot-<UTC>.img)
  -f, --force         overwrite an existing output image
  -h, --help          show this help

Default input search:
  $WIN_INCOMING/$DEFAULT_INPUT_NAME
  $WSL_INCOMING/$DEFAULT_INPUT_NAME
  or the only *.img in either incoming directory

Windows drop folder:
  C:\\Users\\$WIN_USER\\zenfone4max-4.19-port\\incoming\\
WSL drop folder:
  $WSL_INCOMING/

The repacked image is also copied to:
  C:\\Users\\$WIN_USER\\zenfone4max-4.19-port\\out\\
when the Windows drive is available.
EOF
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

note() {
  printf '\n==> %s\n' "$*"
}

warn() {
  printf 'WARNING: %s\n' "$*" >&2
}

cleanup() {
  local rc=$?
  if ((rc != 0)) && [[ -n "${JOB:-}" ]]; then
    printf '\nFAILED (exit %d). Work/logs kept at: %s\n' "$rc" "$JOB" >&2
  fi
}
trap cleanup EXIT

# ---- arguments ------------------------------------------------------------
while (($#)); do
  case "$1" in
    -o|--output)
      (($# >= 2)) || die "$1 needs a path"
      OUTPUT=$2
      shift 2
      ;;
    -f|--force)
      FORCE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      break
      ;;
  esac
done
if (($# > 1)); then
  die "only one input image may be specified"
fi
if (($# == 1)); then
  INPUT=$1
fi

# ---- input selection ------------------------------------------------------
if [[ -n "$INPUT" ]]; then
  if [[ "$INPUT" =~ ^[A-Za-z]:[\\/] ]]; then
    INPUT=$(wslpath -u "$INPUT" 2>/dev/null) || die "cannot translate Windows path: $INPUT"
  fi
else
  candidates=()
  for candidate in "$WIN_INCOMING/$DEFAULT_INPUT_NAME" "$WSL_INCOMING/$DEFAULT_INPUT_NAME"; do
    if [[ -f "$candidate" ]]; then
      candidates+=("$candidate")
    fi
  done
  if ((${#candidates[@]} == 0)); then
    for dir in "$WIN_INCOMING" "$WSL_INCOMING"; do
      [[ -d "$dir" ]] || continue
      while IFS= read -r -d '' f; do
        candidates+=("$f")
      done < <(find "$dir" -maxdepth 1 -type f -name '*.img' -print0 2>/dev/null | sort -z)
    done
  fi
  if ((${#candidates[@]} > 1)); then
    mapfile -t candidates < <(
      for f in "${candidates[@]}"; do realpath -- "$f"; done | sort -u
    )
  fi
  if ((${#candidates[@]} == 0)); then
    usage
    die "no input image found; drop the X00I TWRP image at $WIN_INCOMING/$DEFAULT_INPUT_NAME or $WSL_INCOMING/$DEFAULT_INPUT_NAME"
  fi
  if ((${#candidates[@]} > 1)); then
    printf 'Multiple candidate images found:\n' >&2
    printf '  %s\n' "${candidates[@]}" >&2
    die "pass the desired image path explicitly"
  fi
  INPUT=${candidates[0]}
fi

[[ -f "$INPUT" ]] || die "input image not found: $INPUT"
[[ -r "$INPUT" ]] || die "input image is not readable: $INPUT"
INPUT=$(realpath -- "$INPUT")
INPUT_SIZE=$(stat -c %s -- "$INPUT")
((INPUT_SIZE > 0)) || die "input image is empty: $INPUT"
INPUT_SHA_BEFORE=$(sha256sum -- "$INPUT" | awk '{print $1}')

# ---- output selection -----------------------------------------------------
if [[ -n "$OUTPUT" && "$OUTPUT" =~ ^[A-Za-z]:[\\/] ]]; then
  OUTPUT=$(wslpath -u "$OUTPUT" 2>/dev/null) || die "cannot translate Windows path: $OUTPUT"
fi
if [[ -z "$OUTPUT" ]]; then
  OUTPUT="$OUT_ROOT/x00i-phase3-boot-$(date -u +%Y%m%dT%H%M%SZ).img"
elif [[ "$OUTPUT" != /* ]]; then
  OUTPUT="$ROOT/$OUTPUT"
fi
OUTPUT=$(realpath -m -- "$OUTPUT")
[[ "$OUTPUT" != "$INPUT" ]] || die "output must not be the input image"
if [[ -e "$OUTPUT" && $FORCE -eq 0 ]]; then
  die "output already exists: $OUTPUT (use --force)"
fi

# ---- preflight ------------------------------------------------------------
note "Preflight"
[[ -x "$MAGISKBOOT" ]] || die "magiskboot is missing or not executable: $MAGISKBOOT"
[[ -f "$IMAGE_GZ" ]] || die "missing kernel image: $IMAGE_GZ"
[[ -f "$IMAGE_GZ_DTB" ]] || die "missing kernel image: $IMAGE_GZ_DTB"
[[ -f "$DTB" ]] || die "missing DTB: $DTB"
[[ -f "$KCONFIG" ]] || die "missing kernel config: $KCONFIG"
[[ -x "$DTC" ]] || die "missing in-tree dtc: $DTC"
command -v gzip >/dev/null 2>&1 || die "gzip is not installed"

grep -qx 'CONFIG_PSTORE=y' "$KCONFIG" || die "$KCONFIG: CONFIG_PSTORE is not enabled"
grep -qx 'CONFIG_PSTORE_RAM=y' "$KCONFIG" || die "$KCONFIG: CONFIG_PSTORE_RAM is not enabled"
grep -qx 'CONFIG_PSTORE_CONSOLE=y' "$KCONFIG" || die "$KCONFIG: CONFIG_PSTORE_CONSOLE is not enabled"
if grep -Eqx 'CONFIG_PSTORE_(DEFLATE|LZO|LZ4|LZ4HC|842|ZSTD)_COMPRESS=y' "$KCONFIG" \
   || grep -qx 'CONFIG_PSTORE_COMPRESS=y' "$KCONFIG"; then
  die "$KCONFIG: pstore compression is enabled; the 3.18 TWRP cannot decode compressed console records"
fi
if ! grep -qx 'CONFIG_PSTORE_PMSG=y' "$KCONFIG"; then
  warn "$KCONFIG: CONFIG_PSTORE_PMSG is not enabled; pmsg-ramoops-0 will be absent (console-ramoops-0 is unaffected)"
fi

if ! gzip -t "$IMAGE_GZ"; then
  die "$IMAGE_GZ is not a valid gzip file"
fi
cmp -n "$(stat -c %s "$IMAGE_GZ")" "$IMAGE_GZ" "$IMAGE_GZ_DTB" \
  || die "$IMAGE_GZ_DTB does not start with $IMAGE_GZ"
tail -c "$(stat -c %s "$DTB")" "$IMAGE_GZ_DTB" | cmp - "$DTB" \
  || die "$IMAGE_GZ_DTB does not end with $DTB"

mkdir -p "$OUT_ROOT" "$WSL_INCOMING"
if [[ -d "/mnt/c/Users/$WIN_USER" ]]; then
  mkdir -p "$WIN_INCOMING" "$WIN_OUT" 2>/dev/null || warn "could not create the Windows drop/output folders"
fi
JOB=$(mktemp -d "$OUT_ROOT/repack-$(date -u +%Y%m%dT%H%M%SZ)-XXXX") \
  || die "could not create a work directory under $OUT_ROOT"
mkdir -p "$JOB/work" "$JOB/check" "$JOB/aboot-in" "$JOB/aboot-out" "$JOB/logs"
exec > >(tee -a "$JOB/run.log") 2>&1

if [[ -d "$WIN_INCOMING" && ! -f "$WIN_INCOMING/README.txt" ]]; then
  cat > "$WIN_INCOMING/README.txt" <<'EOF'
X00I Phase 3 boot-image drop folder

Place the known-good X00I TWRP (or stock) boot image here as:

  x00i-twrp.img

Then run from WSL:

  ~/zenfone4max-4.19-port/tools/repack-x00i-boot.sh

The input image is never modified.  The repacked image is written to
../out/ for `fastboot boot` (never `fastboot flash boot`).
EOF
fi
if [[ -d "$WSL_INCOMING" && ! -f "$WSL_INCOMING/README.txt" ]]; then
  cat > "$WSL_INCOMING/README.txt" <<'EOF'
X00I Phase 3 boot-image drop folder

Place the known-good X00I TWRP (or stock) boot image here as:

  x00i-twrp.img

Then run:

  ~/zenfone4max-4.19-port/tools/repack-x00i-boot.sh

The input image is never modified.  The repacked image is written to
../out/ for `fastboot boot` (never `fastboot flash boot`).
EOF
fi

note "Pstore preflight"
echo "pstore: PSTORE=y, PSTORE_RAM=y, PSTORE_CONSOLE=y; compression disabled"
"$DTC" -I dtb -O dts "$DTB" > "$JOB/logs/x00i.dts" 2> "$JOB/logs/dtc.log" \
  || die "could not decompile $DTB"
grep -q 'ramoops@b0000000' "$JOB/logs/x00i.dts" \
  || die "$DTB has no ramoops@b0000000 node; rebuild after the Phase 3 ramoops DTS change"
grep -q 'reg = <0x0 0xb0000000 0x0 0x400000>;' "$JOB/logs/x00i.dts" \
  || die "$DTB ramoops address/size is not 0xB0000000/4 MiB"
grep -q 'console-size = <0x200000>;' "$JOB/logs/x00i.dts" \
  || die "$DTB ramoops console-size is not 2 MiB"
grep -q 'pmsg-size = <0x200000>;' "$JOB/logs/x00i.dts" \
  || die "$DTB ramoops pmsg-size is not 2 MiB"
grep -q 'record-size = <0x0>;' "$JOB/logs/x00i.dts" \
  || die "$DTB ramoops record-size is not zero"
grep -q 'ftrace-size = <0x0>;' "$JOB/logs/x00i.dts" \
  || die "$DTB ramoops ftrace-size is not zero"
if grep -q 'ramoops@9ff00000' "$JOB/logs/x00i.dts"; then
  die "$DTB still has the unused 0x9ff00000 ramoops node; rebuild"
fi
echo "ramoops: 0xB0000000 + 4 MiB, console 2 MiB @0, pmsg 2 MiB @0x200000"
echo "DTB: $DTB ($(stat -c %s "$DTB") bytes)"

# ---- unpack ---------------------------------------------------------------
note "Unpacking input image (raw; no decompression)"
UNPACK_RC=0
( cd "$JOB/work" && "$MAGISKBOOT" unpack -n "$INPUT" ) > "$JOB/logs/unpack.log" 2>&1 || UNPACK_RC=$?
case "$UNPACK_RC" in
  0) ;;
  3) cat "$JOB/logs/unpack.log" >&2; die "input is a vendor_boot image (header v3+); X00I boot images must use v0-v2 headers" ;;
  *) cat "$JOB/logs/unpack.log" >&2; die "magiskboot unpack failed (exit $UNPACK_RC)" ;;
esac
cat "$JOB/logs/unpack.log"
[[ -f "$JOB/work/kernel" ]] || die "unpack produced no kernel component"

HEADER_VER=$(sed -n 's/^HEADER_VER *\[\(.*\)\]$/\1/p' "$JOB/logs/unpack.log" | head -n1)
KERNEL_FMT=$(sed -n 's/^KERNEL_FMT *\[\(.*\)\]$/\1/p' "$JOB/logs/unpack.log" | head -n1)
RAMDISK_FMT=$(sed -n 's/^RAMDISK_FMT *\[\(.*\)\]$/\1/p' "$JOB/logs/unpack.log" | head -n1)
IN_CMDLINE=$(sed -n 's/^CMDLINE *\[\(.*\)\]$/\1/p' "$JOB/logs/unpack.log" | head -n1)
[[ -n "$HEADER_VER" ]] || die "could not parse HEADER_VER"
case "$HEADER_VER" in
  0|1|2) ;;
  *) die "unsupported boot header version $HEADER_VER (vendor_boot images are not supported)" ;;
esac
[[ "$KERNEL_FMT" == "gzip" ]] || die "input kernel format is '$KERNEL_FMT'; X00I boot images must use a gzip kernel"
[[ "$(od -An -tx1 -N2 "$JOB/work/kernel" | tr -d ' \n')" == "1f8b" ]] \
  || die "input kernel does not have a gzip magic"
if [[ -n "$RAMDISK_FMT" ]]; then
  echo "kernel format: gzip; ramdisk format: $RAMDISK_FMT"
fi
echo "header version: $HEADER_VER"
echo "input cmdline: $IN_CMDLINE"
if [[ "$IN_CMDLINE" =~ ramoops_memreserve=([0-9]+[KkMmGg]) ]]; then
  echo "TWRP ramoops_memreserve: ${BASH_REMATCH[1]}"
  if [[ "${BASH_REMATCH[1]}" != "4M" ]]; then
    warn "expected ramoops_memreserve=4M for the 3.18 X00I layout; check the TWRP kernel config"
  fi
else
  echo "input cmdline does not advertise ramoops_memreserve; the TWRP kernel may carry it in its built-in CONFIG_CMDLINE"
fi

if "$MAGISKBOOT" verify "$INPUT" >/dev/null 2>&1; then
  warn "input image is AVB 1.0 signed; repacking invalidates the signature and fastboot boot may need an unlocked bootloader"
fi

# ---- choose component layout ---------------------------------------------
if [[ -s "$JOB/work/kernel_dtb" && -s "$JOB/work/dtb" ]]; then
  die "ambiguous input image: both kernel_dtb and dtb components exist"
elif [[ -s "$JOB/work/kernel_dtb" ]]; then
  BRANCH="appended"
  note "Appended DTB layout: replacing kernel + kernel_dtb"
  cp -- "$IMAGE_GZ" "$JOB/work/kernel"
  cp -- "$DTB" "$JOB/work/kernel_dtb"
elif [[ -s "$JOB/work/dtb" ]]; then
  BRANCH="separate"
  note "Separate DTB layout: replacing kernel + dtb"
  cp -- "$IMAGE_GZ" "$JOB/work/kernel"
  cp -- "$DTB" "$JOB/work/dtb"
else
  BRANCH="none"
  note "No split DTB layout: replacing kernel with Image.gz-dtb"
  cp -- "$IMAGE_GZ_DTB" "$JOB/work/kernel"
fi
rm -f -- "$JOB/work/header"

# ---- repack ---------------------------------------------------------------
note "Repacking (raw components; no recompression)"
( cd "$JOB/work" && "$MAGISKBOOT" repack -n "$INPUT" "$JOB/out.img" ) > "$JOB/logs/repack.log" 2>&1 \
  || { cat "$JOB/logs/repack.log" >&2; die "magiskboot repack failed"; }
cat "$JOB/logs/repack.log"
[[ -f "$JOB/out.img" ]] || die "repack produced no output image"

# ---- verify ---------------------------------------------------------------
note "Verifying repacked image"
( cd "$JOB/check" && "$MAGISKBOOT" unpack -n "$JOB/out.img" ) > "$JOB/logs/check-unpack.log" 2>&1 \
  || { cat "$JOB/logs/check-unpack.log" >&2; die "could not unpack the repacked image"; }
[[ -f "$JOB/check/kernel" ]] || die "repacked image has no kernel component"

if [[ -s "$JOB/check/kernel_dtb" ]]; then
  cat -- "$JOB/check/kernel" "$JOB/check/kernel_dtb" | cmp - "$IMAGE_GZ_DTB" \
    || die "repacked output kernel + kernel_dtb is not $IMAGE_GZ_DTB"
  echo "kernel blob: Image.gz-dtb (gzip + x00i.dtb) verified"
elif [[ -s "$JOB/check/dtb" ]]; then
  cmp -- "$JOB/check/kernel" "$IMAGE_GZ" \
    || die "repacked output kernel is not $IMAGE_GZ"
  cmp -- "$JOB/check/dtb" "$DTB" \
    || die "repacked output dtb is not $DTB"
  echo "kernel blob: Image.gz verified; separate dtb: x00i.dtb verified"
else
  cmp -- "$JOB/check/kernel" "$IMAGE_GZ_DTB" \
    || die "repacked output kernel is not $IMAGE_GZ_DTB"
  echo "kernel blob: Image.gz-dtb verified"
fi

if [[ -f "$JOB/work/ramdisk.cpio" ]]; then
  cmp -- "$JOB/check/ramdisk.cpio" "$JOB/work/ramdisk.cpio" \
    || die "repacked ramdisk is not byte-identical to the input ramdisk"
  echo "ramdisk: byte-identical to input"
fi
for component in second extra recovery_dtbo; do
  if [[ -f "$JOB/work/$component" ]]; then
    cmp -- "$JOB/check/$component" "$JOB/work/$component" \
      || die "$component changed during repack"
    echo "$component: byte-identical to input"
  fi
done

field() {
  local key=$1 file=$2
  sed -n "s/^$key *\[\(.*\)\]$/\1/p" "$file" | head -n1
}
for key in HEADER_VER PAGESIZE NAME CMDLINE RAMDISK_SZ SECOND_SZ EXTRA_SZ KERNEL_FMT RAMDISK_FMT; do
  in_val=$(field "$key" "$JOB/logs/unpack.log")
  out_val=$(field "$key" "$JOB/logs/check-unpack.log")
  [[ "$in_val" == "$out_val" ]] \
    || die "$key changed in the repacked image: '$in_val' -> '$out_val'"
done
echo "header fields preserved (version, pagesize, name, cmdline, sizes, formats)"

case "$BRANCH" in
  appended|none)
    out_kernel_sz=$(field KERNEL_SZ "$JOB/logs/check-unpack.log")
    expected_kernel_sz=$(stat -c %s "$IMAGE_GZ_DTB")
    [[ "$out_kernel_sz" == "$expected_kernel_sz" ]] \
      || die "repacked KERNEL_SZ $out_kernel_sz is not Image.gz-dtb size $expected_kernel_sz"
    ;;
  separate)
    out_kernel_sz=$(field KERNEL_SZ "$JOB/logs/check-unpack.log")
    expected_kernel_sz=$(stat -c %s "$IMAGE_GZ")
    [[ "$out_kernel_sz" == "$expected_kernel_sz" ]] \
      || die "repacked KERNEL_SZ $out_kernel_sz is not Image.gz size $expected_kernel_sz"
    ;;
esac
if [[ -s "$JOB/check/kernel_dtb" ]]; then
  kdtb_sz=$(field KERNEL_DTB_SZ "$JOB/logs/check-unpack.log")
  expected_dtb_sz=$(stat -c %s "$DTB")
  [[ "$kdtb_sz" == "$expected_dtb_sz" ]] \
    || die "repacked KERNEL_DTB_SZ $kdtb_sz is not x00i.dtb size $expected_dtb_sz"
elif [[ -s "$JOB/check/dtb" ]]; then
  dtb_sz=$(field DTB_SZ "$JOB/logs/check-unpack.log")
  expected_dtb_sz=$(stat -c %s "$DTB")
  [[ "$dtb_sz" == "$expected_dtb_sz" ]] \
    || die "repacked DTB_SZ $dtb_sz is not x00i.dtb size $expected_dtb_sz"
fi

if command -v abootimg >/dev/null 2>&1 && [[ "$HEADER_VER" != "2" ]]; then
  if ( cd "$JOB/aboot-in" && abootimg -x "$INPUT" >/dev/null 2>&1 ) \
     && ( cd "$JOB/aboot-out" && abootimg -x "$JOB/out.img" >/dev/null 2>&1 ); then
    grep -v '^bootsize' "$JOB/aboot-in/bootimg.cfg" > "$JOB/aboot-in/normalized.cfg"
    grep -v '^bootsize' "$JOB/aboot-out/bootimg.cfg" > "$JOB/aboot-out/normalized.cfg"
    if ! diff -u "$JOB/aboot-in/normalized.cfg" "$JOB/aboot-out/normalized.cfg" > "$JOB/logs/header.diff"; then
      cat "$JOB/logs/header.diff" >&2
      die "boot header addresses/cmdline changed; see $JOB/logs/header.diff"
    fi
    echo "boot header addresses and cmdline: preserved"
  else
    warn "abootimg could not parse the input/output image; skipped address comparison"
  fi
fi

INPUT_SHA_AFTER=$(sha256sum -- "$INPUT" | awk '{print $1}')
[[ "$INPUT_SHA_BEFORE" == "$INPUT_SHA_AFTER" ]] \
  || die "input image changed during repacking!"
echo "input image unchanged: $INPUT_SHA_BEFORE"

# ---- install output -------------------------------------------------------
note "Installing output"
mkdir -p -- "$(dirname -- "$OUTPUT")"
mv -- "$JOB/out.img" "$OUTPUT"
OUTPUT_SIZE=$(stat -c %s -- "$OUTPUT")
OUTPUT_SHA=$(sha256sum -- "$OUTPUT" | awk '{print $1}')
if ((OUTPUT_SIZE > 32 * 1024 * 1024)); then
  warn "output is $((OUTPUT_SIZE / 1024 / 1024)) MiB; check the fastboot/bootloader limit"
fi

WIN_OUTPUT=""
if [[ "$OUTPUT" == /mnt/c/* ]]; then
  WIN_OUTPUT="$OUTPUT"
elif [[ -d "$WIN_OUT" && -w "$WIN_OUT" ]]; then
  WIN_OUTPUT="$WIN_OUT/$(basename -- "$OUTPUT")"
  if [[ -e "$WIN_OUTPUT" && $FORCE -eq 0 ]]; then
    die "Windows output already exists: $WIN_OUTPUT (use --force)"
  fi
  cp -f -- "$OUTPUT" "$WIN_OUTPUT"
fi

# ---- summary --------------------------------------------------------------
note "Done"
printf 'Input (unchanged): %s\n' "$INPUT"
printf 'Output (WSL):      %s\n' "$OUTPUT"
if [[ -n "$WIN_OUTPUT" ]]; then
  printf 'Output (Windows):  %s\n' "$WIN_OUTPUT"
fi
printf 'Size:              %s bytes\n' "$OUTPUT_SIZE"
printf 'SHA-256:           %s\n' "$OUTPUT_SHA"
printf 'Work/logs:         %s\n' "$JOB"
printf '\nNon-destructive test command (does not flash boot):\n'
if [[ -n "$WIN_OUTPUT" ]]; then
  win_path=$(wslpath -w -- "$WIN_OUTPUT" 2>/dev/null || printf '%s' "$WIN_OUTPUT")
else
  win_path=$(wslpath -w -- "$OUTPUT" 2>/dev/null || printf '%s' "$OUTPUT")
  warn "no Windows copy was made; fastboot may not accept the WSL UNC path; copy the image to a Windows drive first"
fi
printf '  fastboot boot "%s"\n' "$win_path"
printf '\nAfter it boots, capture the kernel log and pstore:\n'
printf '  adb shell dmesg > dmesg-phase3.txt\n'
printf '  adb shell cat /sys/fs/pstore/console-ramoops-0 > console-ramoops-0.txt\n'
printf '\nThe 3.18 TWRP pstore layout is 0xB0000000/4 MiB (2 MiB console + 2 MiB pmsg).\n'
printf 'Do not run `fastboot flash boot` until the temporary boot is validated.\n'
