#!/usr/bin/env bash
# Read-only stock VBIOS dump from sysfs. Run as root: sudo ./step1-dump.sh
#
# Note: on the Acer Nitro V 15 ANV15-52 this read can stop at the EFI last-image
# flag (~162,304 bytes). If the result is that small, obtain the full ROM from
# Acer's own VBIOS update package; do not edit a truncated dump.
set -euo pipefail

DEV="${1:-0000:01:00.0}"
ROM="/sys/bus/pci/devices/${DEV}/rom"
RUN_USER="${SUDO_USER:-$USER}"
HOME_DIR="$(getent passwd "$RUN_USER" | cut -d: -f6)"
OUT_DIR="${VBIOS_BACKUP_DIR:-$HOME_DIR/vbios-backup}"
OUT="${VBIOS_STOCK_ROM:-$OUT_DIR/acer-rtx5050-stock.rom}"

if [[ $EUID -ne 0 ]]; then
  echo "ERROR: run with sudo: sudo $0" >&2
  exit 1
fi
[[ -e "$ROM" ]] || { echo "ERROR: $ROM not found" >&2; exit 1; }

mkdir -p "$OUT_DIR"
nvidia-smi >/dev/null 2>&1 || true
echo 1 > "$ROM"
trap 'echo 0 > "$ROM" 2>/dev/null || true' EXIT

TMP="$(mktemp "${OUT}.tmp.XXXXXX")"
if ! cat "$ROM" > "$TMP"; then
  rm -f "$TMP"
  echo "ERROR: reading $ROM failed" >&2
  exit 1
fi
echo 0 > "$ROM" || true
trap - EXIT

SIZE=$(stat -c %s "$TMP")
if [[ "$SIZE" -lt 65536 ]]; then
  rm -f "$TMP"
  echo "ERROR: dump is only ${SIZE} bytes (ROM BAR not readable?)" >&2
  exit 1
fi
if [[ "$(head -c 2 "$TMP" | od -An -tx1 | tr -d ' \n')" != "55aa" ]]; then
  echo "WARNING: first bytes are not 55 aa" >&2
fi
if [[ "$SIZE" -lt 900000 ]]; then
  echo "WARNING: dump is only ${SIZE} bytes and may be truncated at the EFI last-image flag." >&2
  echo "Use the full image from Acer's VBIOS update package if so." >&2
fi

mv "$TMP" "$OUT"
chown "$RUN_USER" "$OUT"
chmod 644 "$OUT"
ls -l "$OUT"
sha256sum "$OUT"
echo "First 16 bytes:"; od -An -tx1 -N16 "$OUT"
echo "OK: stock dump written to $OUT"
