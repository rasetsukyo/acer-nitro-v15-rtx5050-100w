#!/usr/bin/env bash
# Install the 100 W VBIOS-override rebuild script and pacman hook.
# Run with sudo from the repository root. This does NOT modify the stock UKI
# or write to GPU flash.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo: sudo $0" >&2; exit 1; }
install -d -m 0755 /etc/pacman.d/hooks

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
ASSETS_SRC="${VBIOS_100W_ASSETS_SRC:-$REPO_ROOT/assets}"
PAYLOAD_SRC="${VBIOS_100W_PAYLOAD:-$ASSETS_SRC/payload.bin}"
DSDT_SRC="${VBIOS_100W_DSDT:-$ASSETS_SRC/dsdt-npcf.aml}"
LOADER_SRC="${VBIOS_100W_VIX_LOADER:-$ASSETS_SRC/vix-loader}"
REBUILD_SRC="${VBIOS_100W_REBUILD_SRC:-$SCRIPT_DIR/rebuild-100w-uki.sh}"
VIX_COMMIT="${VBIOS_100W_VIX_COMMIT:-fc549fef3aacc57478f1e9740f4457a521b0f51c}"
LIB=/usr/local/lib/vbios-100w

for f in "$PAYLOAD_SRC" "$DSDT_SRC" "$REBUILD_SRC"; do
  [[ -f "$f" ]] || { echo "missing $f" >&2; exit 1; }
done
[[ -f "$LOADER_SRC/nvbios" ]] || { echo "missing $LOADER_SRC/nvbios (clone the upstream linux loader into assets/vix-loader)" >&2; exit 1; }
[[ -d "$LOADER_SRC/.git" ]] || { echo "$LOADER_SRC is not a git checkout; cannot verify the pinned commit" >&2; exit 1; }
ACTUAL_COMMIT="$(git -C "$LOADER_SRC" rev-parse HEAD 2>/dev/null || true)"
if [[ "$ACTUAL_COMMIT" != "$VIX_COMMIT" ]]; then
  echo "vix-loader commit mismatch: got $ACTUAL_COMMIT, expected $VIX_COMMIT" >&2
  echo "Checkout the reviewed commit or set VBIOS_100W_VIX_COMMIT to a reviewed hash." >&2
  exit 1
fi
if [[ -n "$(git -C "$LOADER_SRC" status --porcelain 2>/dev/null)" ]]; then
  echo "vix-loader has local changes or untracked files; refusing to copy it as root code" >&2
  exit 1
fi

install -d -m 0755 "$LIB"
install -m 0644 "$PAYLOAD_SRC" "$LIB/payload.bin"
install -m 0644 "$DSDT_SRC" "$LIB/dsdt-npcf.aml"
rm -rf -- "$LIB/vix-loader"
mkdir -p -- "$LIB/vix-loader"
# Export only the reviewed commit; ignored/untracked files cannot leak into root-run code.
git -C "$LOADER_SRC" archive "$VIX_COMMIT" | tar -x -C "$LIB/vix-loader"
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
