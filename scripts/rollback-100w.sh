#!/usr/bin/env bash
# Remove the 100W override UKI and its manual Limine stanza. Run with sudo.
# This intentionally edits only that stanza; it does not restore an old limine.conf.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo: sudo $0" >&2; exit 1; }
DST="${VBIOS_100W_UKI:-/boot/EFI/Linux/omarchy_linux-100w.efi}"
CONF="${VBIOS_100W_LIMINE_CONF:-/boot/limine.conf}"
[[ -f "$CONF" ]] || { echo "missing $CONF" >&2; exit 1; }

BK="$CONF.pre-rollback-$(date +%Y%m%d-%H%M%S)"
cp -a "$CONF" "$BK"
rm -f -- "$DST"
python3 - "$CONF" <<'PY'
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
pat = re.compile(
    r'\n?# Manual entry for the 100 W VBIOS override[^\n]*\n'
    r'/Arch Linux \(RTX 5050 100W VBIOS override\)'
    r'(?:\n[ \t]+[^\n]*)*\n?'
)
p.write_text(pat.sub('\n', s))
PY
sync
echo "Removed $DST and its manual Limine stanza (if present)."
echo "Saved a pre-rollback copy at $BK; no other limine.conf changes were touched."
echo "The normal Arch Linux UKI entry is untouched."
