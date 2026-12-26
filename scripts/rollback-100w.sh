#!/usr/bin/env bash
# Remove the 100W override UKI and its Limine entry. Run with sudo.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo: sudo $0" >&2; exit 1; }
DST="/boot/EFI/Linux/omarchy_linux-100w.efi"
CONF="/boot/limine.conf"
BK=$(ls -1t /boot/limine.conf.pre-vbios100-* 2>/dev/null | head -1 || true)
rm -f "$DST"
if [[ -n "${BK:-}" ]]; then
  cp -a "$BK" "$CONF"
  echo "Restored $CONF from $BK"
else
  python3 - "$CONF" <<'PY'
import re,sys,pathlib
p=pathlib.Path(sys.argv[1]); s=p.read_text()
s=re.sub(r'\n# Manual entry for the 100 W VBIOS override[^\n]*\n/Arch Linux \(RTX 5050 100W VBIOS override\)(?:\n[ \t]+[^\n]*)*\n?', '\n', s)
p.write_text(s)
PY
  echo "Removed override stanza from $CONF"
fi
sync
echo "Rollback complete. The normal Arch Linux UKI entry is untouched."
