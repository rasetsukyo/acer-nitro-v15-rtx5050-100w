#!/usr/bin/env bash
# Install the 100 W VBIOS-override rebuild script and pacman hook.
# Run with sudo from the repository root. This does NOT modify the stock UKI
# or write to GPU flash.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo: sudo $0" >&2; exit 1; }

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
ASSETS_SRC="${VBIOS_100W_ASSETS_SRC:-$REPO_ROOT/assets}"
PAYLOAD_SRC="${VBIOS_100W_PAYLOAD:-$ASSETS_SRC/payload.bin}"
DSDT_SRC="${VBIOS_100W_DSDT:-$ASSETS_SRC/dsdt-npcf.aml}"
LOADER_SRC="${VBIOS_100W_VIX_LOADER:-$ASSETS_SRC/vix-loader}"
REBUILD_SRC="${VBIOS_100W_REBUILD_SRC:-$SCRIPT_DIR/rebuild-100w-uki.sh}"
LIB=/usr/local/lib/vbios-100w

for f in "$PAYLOAD_SRC" "$DSDT_SRC" "$REBUILD_SRC"; do
  [[ -f "$f" ]] || { echo "missing $f" >&2; exit 1; }
done
[[ -f "$LOADER_SRC/nvbios" ]] || { echo "missing $LOADER_SRC/nvbios (clone the upstream linux loader into assets/vix-loader)" >&2; exit 1; }

install -d -m 0755 "$LIB"
install -m 0644 "$PAYLOAD_SRC" "$LIB/payload.bin"
install -m 0644 "$DSDT_SRC" "$LIB/dsdt-npcf.aml"
rm -rf "$LIB/vix-loader"
cp -a "$LOADER_SRC" "$LIB/vix-loader"
rm -rf "$LIB/vix-loader/.git"
chmod 0755 "$LIB/vix-loader/nvbios"

install -m 0755 "$REBUILD_SRC" /usr/local/bin/vbios-100w-rebuild

cat > /etc/pacman.d/hooks/95-vbios-100w-rebuild.hook <<'EOF'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = linux
Target = linux-headers
Target = nvidia-open-dkms

[Action]
Description = Rebuilding 100W VBIOS override UKI...
When = PostTransaction
Exec = /usr/local/bin/vbios-100w-rebuild
EOF

echo "Installed /usr/local/bin/vbios-100w-rebuild and /etc/pacman.d/hooks/95-vbios-100w-rebuild.hook"
echo "Assets installed in $LIB"
echo "Run it manually any time with: sudo /usr/local/bin/vbios-100w-rebuild"
echo "Build logs: /var/lib/vbios-100w/"
