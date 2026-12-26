#!/usr/bin/env bash
# Add a separate Limine entry for the 100 W VBIOS-override UKI.
# Run with sudo. The stock UKI and stock Limine entry are not modified.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo: sudo $0" >&2; exit 1; }

CONF="${VBIOS_100W_LIMINE_CONF:-/boot/limine.conf}"
DST="${VBIOS_100W_UKI:-/boot/EFI/Linux/omarchy_linux-100w.efi}"
SRC="${VBIOS_100W_SRC:-$DST}"
STOCK="${VBIOS_100W_STOCK_UKI:-/boot/EFI/Linux/omarchy_linux.efi}"

[[ -f "$CONF" ]] || { echo "missing $CONF" >&2; exit 1; }
[[ -f "$STOCK" ]] || { echo "stock UKI $STOCK missing, refusing" >&2; exit 1; }
[[ -f "$SRC" ]] || { echo "missing $SRC (run sudo /usr/local/bin/vbios-100w-rebuild first)" >&2; exit 1; }

if [[ -n "${VBIOS_100W_EXPECT_SHA256:-}" ]]; then
  [[ "$(sha256sum "$SRC" | awk '{print $1}')" == "$VBIOS_100W_EXPECT_SHA256" ]] \
    || { echo "UKI checksum mismatch, refusing" >&2; exit 1; }
fi

if [[ "$SRC" != "$DST" ]]; then
  install -D -m 0644 "$SRC" "$DST"
fi

BK=""
if ! grep -q 'RTX 5050 100W VBIOS override' "$CONF"; then
  BK="$CONF.pre-vbios100-$(date +%Y%m%d-%H%M%S)"
  cp -a "$CONF" "$BK"
  printf '\n# Manual entry for the 100 W VBIOS override (stock entry remains untouched)\n/Arch Linux (RTX 5050 100W VBIOS override)\n    comment: Manual VBIOS override entry - stock entry remains default\n    protocol: efi\n    path: boot():/EFI/Linux/omarchy_linux-100w.efi\n' >> "$CONF"
fi
sync
echo "Installed/kept $DST"
if [[ -n "$BK" ]]; then
  echo "limine.conf backup: $BK"
else
  echo "limine.conf already contains the override stanza; no backup needed"
fi
if ! grep -qE '^timeout: *([5-9]|[1-9][0-9]+)' "$CONF"; then
  echo "WARNING: Limine timeout looks short. Run:"
  echo "  sudo sed -i 's/^timeout: .*/timeout: 10/' $CONF"
fi
echo "Reboot and choose 'Arch Linux (RTX 5050 100W VBIOS override)' in the Limine menu."
echo "The normal entry remains unchanged and is still the default."
