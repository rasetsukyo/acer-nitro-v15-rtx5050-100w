#!/usr/bin/env bash
# Remove the 100W override UKI, its manual Limine stanza, and (by default) the
# installed pacman hook/helper. Run with sudo.
#   --keep-helper   leave the rebuild helper and pacman hook in place
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo: sudo $0" >&2; exit 1; }

KEEP_HELPER=0
for arg in "$@"; do
  case "$arg" in
    --keep-helper) KEEP_HELPER=1 ;;
    *) echo "usage: sudo $0 [--keep-helper]" >&2; exit 2 ;;
  esac
done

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

if (( KEEP_HELPER == 0 )); then
  rm -f -- /etc/pacman.d/hooks/95-vbios-100w-rebuild.hook
  rm -f -- /usr/local/bin/vbios-100w-rebuild
  rm -rf -- /usr/local/lib/vbios-100w
  rm -rf -- /var/lib/vbios-100w
  echo "Removed the pacman hook, rebuild helper, assets, and build dir."
else
  echo "Kept the pacman hook and rebuild helper."
fi

sync
echo "Removed $DST and its manual Limine stanza (if present)."
echo "Saved a pre-rollback copy at $BK; no other limine.conf changes were touched."
echo "The normal Arch Linux UKI entry is untouched."
