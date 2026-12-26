#!/usr/bin/env bash
# Rebuild the RTX 5050 100 W VBIOS-override initramfs + UKI.
# Safe to run as root (pacman hook) or as a normal user (with VBIOS_100W_* overrides).
#
# Env overrides (mainly for testing):
#   VBIOS_100W_WORK           build directory            (default /var/lib/vbios-100w)
#   VBIOS_100W_ASSETS         payload/DSDT/vix-loader    (default /usr/local/lib/vbios-100w)
#   VBIOS_100W_OUT            final UKI path             (default /boot/EFI/Linux/omarchy_linux-100w.efi)
#   VBIOS_100W_PRH_PATCH_DIR  optional local NVIDIA open-module patch directory
#                             (auto: /usr/local/share/nvidia-prh-patch if present; "none" disables)
# Arg 1: kernel version to build for (default: newest installed kernel in /usr/lib/modules).
set -euo pipefail

WORK="${VBIOS_100W_WORK:-/var/lib/vbios-100w}"
ASSETS="${VBIOS_100W_ASSETS:-/usr/local/lib/vbios-100w}"
OUT="${VBIOS_100W_OUT:-/boot/EFI/Linux/omarchy_linux-100w.efi}"
PRH_DIR="${VBIOS_100W_PRH_PATCH_DIR:-}"
if [[ "$PRH_DIR" == "none" ]]; then
  PRH_DIR=""
elif [[ -z "$PRH_DIR" && -d /usr/local/share/nvidia-prh-patch ]]; then
  PRH_DIR=/usr/local/share/nvidia-prh-patch
fi
KVER="${1:-}"

log() { printf '[vbios-100w] %s\n' "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

# Resolve and validate the build directory before any recursive delete. This script
# runs as root, and VBIOS_100W_WORK can be overridden by the caller.
[[ -n "$WORK" ]] || die "VBIOS_100W_WORK is empty"
[[ "$WORK" == /* ]] || die "VBIOS_100W_WORK must be an absolute path: $WORK"
WORK="$(realpath -m -- "$WORK")" || die "cannot resolve VBIOS_100W_WORK"
case "$WORK" in
  /|/bin|/boot|/dev|/etc|/home|/lib|/lib64|/opt|/proc|/root|/run|/sbin|/srv|/sys|/tmp|/usr|/var)
    die "refusing protected build directory: $WORK" ;;
esac
if (( $(awk -F/ '{print NF-1}' <<<"$WORK") < 2 )); then
  die "refusing too-shallow build directory: $WORK"
fi
WORK_MARKER="$WORK/.vbios-100w-workdir"
if [[ "$WORK" != "/var/lib/vbios-100w" && -d "$WORK" && ! -e "$WORK_MARKER" ]]; then
  die "refusing to delete existing custom work directory without marker: $WORK (remove it manually or use the default /var/lib/vbios-100w)"
fi

# Pick the kernel to build for (passed by the hook or newest installed).
if [[ -z "$KVER" ]]; then
  KVER="$(for k in /usr/lib/modules/*/; do
            k="${k%/}"; k="${k##*/}"
            [[ -f "/usr/lib/modules/$k/vmlinuz" && -e "/usr/lib/modules/$k/build" ]] && echo "$k"
          done | sort -V | tail -1)"
fi
[[ -n "$KVER" ]] || die "no installed kernel found"
[[ -f "/usr/lib/modules/$KVER/vmlinuz" ]] || die "missing /usr/lib/modules/$KVER/vmlinuz"
[[ -e "/usr/lib/modules/$KVER/build" ]] || die "linux headers missing for $KVER (build dir absent)"

# Locate the installed NVIDIA open driver source for the package version.
DRV="$(pacman -Q nvidia-open-dkms 2>/dev/null | awk '{print $2}' | cut -d- -f1 || true)"
if [[ -z "$DRV" || ! -d "/usr/src/nvidia-$DRV" ]]; then
  DRV="$(for d in /usr/src/nvidia-*/; do [[ -f "${d}dkms.conf" ]] && basename "${d%/}" | sed 's/^nvidia-//'; done | sort -V | tail -1)"
fi
[[ -n "$DRV" && -d "/usr/src/nvidia-$DRV" ]] || die "NVIDIA open source tree not found"
SRC="/usr/src/nvidia-$DRV"

[[ -f "$ASSETS/payload.bin" ]] || die "missing $ASSETS/payload.bin"
[[ -f "$ASSETS/dsdt-npcf.aml" ]] || die "missing $ASSETS/dsdt-npcf.aml"
[[ -f "$ASSETS/vix-loader/nvbios" ]] || die "missing $ASSETS/vix-loader/nvbios"
[[ -x "$(command -v ukify)" ]] || die "ukify not found"
[[ -x "$(command -v mkinitcpio)" ]] || die "mkinitcpio not found"
[[ -x "$(command -v depmod)" ]] || die "depmod not found"

log "kernel=$KVER driver=$DRV"
log "workdir=$WORK"
rm -rf -- "$WORK"
mkdir -p -- "$WORK"
: > "$WORK_MARKER"

# 1. Prepare the NVIDIA source with the VBIOS-override patch.
log "preparing NVIDIA $DRV source"
python3 "$ASSETS/vix-loader/nvbios" driver prepare --source "$SRC" --destination "$WORK/nvidia-vix-src" >/dev/null

# 2. Apply optional local NVIDIA open-module patches on top.
# These are not part of the upstream loader. They are auto-detected only when
# /usr/local/share/nvidia-prh-patch exists, or can be explicitly configured with
# VBIOS_100W_PRH_PATCH_DIR; set it to "none" to disable this step.
if [[ -n "$PRH_DIR" ]]; then
  log "local NVIDIA patch directory: $PRH_DIR"
  for p in "$PRH_DIR"/*.patch; do
    [[ -e "$p" ]] || continue
    if patch -p1 --dry-run -d "$WORK/nvidia-vix-src" < "$p" >/dev/null 2>&1; then
      patch -p1 -d "$WORK/nvidia-vix-src" < "$p" >/dev/null
      log "applied $(basename "$p")"
    elif patch -p1 -R --dry-run -d "$WORK/nvidia-vix-src" < "$p" >/dev/null 2>&1; then
      log "already applied $(basename "$p")"
    else
      die "local NVIDIA patch does not apply: $p"
    fi
  done
else
  log "no local NVIDIA patch directory configured"
fi

# 3. Build the four kernel modules for KVER.
log "building modules for $KVER"
make -C "$WORK/nvidia-vix-src" -j"$(nproc)" \
  IGNORE_PREEMPT_RT_PRESENCE=1 NV_EXCLUDE_BUILD_MODULES='' \
  KERNEL_UNAME="$KVER" modules >"$WORK/modules-build.log" 2>&1 || {
    tail -n 30 "$WORK/modules-build.log" >&2
    die "module build failed (see $WORK/modules-build.log)"
  }
MODDIR="$WORK/nvidia-vix-src/kernel-open"
for m in nvidia nvidia-modeset nvidia-drm nvidia-uvm; do
  [[ -f "$MODDIR/$m.ko" ]] || die "missing built module $m.ko"
done

# 4. Stage a private module tree: stock NVIDIA modules removed, patched ones added.
log "staging module tree"
rm -rf -- "$WORK/modroot" "$WORK/hooks" "$WORK/files" "$WORK/override-initramfs.img"
mkdir -p "$WORK/modroot/lib/modules"
cp -a "/lib/modules/$KVER" "$WORK/modroot/lib/modules/"
find "$WORK/modroot/lib/modules/$KVER" -type f -name 'nvidia*.ko*' -delete
VBMOD="$WORK/modroot/lib/modules/$KVER/updates/vbios-override"
mkdir -p "$VBMOD"
for m in nvidia nvidia-modeset nvidia-drm nvidia-uvm; do
  cp "$MODDIR/$m.ko" "$VBMOD/$m.ko"
done
depmod -a -b "$WORK/modroot" "$KVER"

# 5. Firmware payload + activation configuration.
PAYLOAD="$ASSETS/payload.bin"
PSHA="$(sha256sum "$PAYLOAD" | awk '{print $1}')"
PNAME="0000:01:00.0-${PSHA:0:16}.bin"
PSIZE="$(stat -c %s "$PAYLOAD")"
FW_REL="usr/lib/firmware/nvidia/$DRV/vbios-override/$PNAME"
install -D -m 0644 "$PAYLOAD" "$WORK/files/$FW_REL"
mkdir -p "$WORK/files/etc/modprobe.d" "$WORK/files/etc/cmdline.d" "$WORK/files/etc/modules-load.d"
cat > "$WORK/files/etc/modprobe.d/zz-vbios-override-test.conf" <<EOF
# NVIDIA VBIOS override: included only in the separate initramfs.
options nvidia NVreg_RegistryDwords="RmLinuxVbiosOverrideDisable=0" NVreg_RegistryDwordsPerDevice="pci=0000:01:00.0;RmLinuxVbiosOverride=2;RmLinuxVbiosOverrideSize=$PSIZE" NVreg_RegistryBinaryFilePerDevice="pci=0000:01:00.0;RmLinuxVbiosOverrideImage=$DRV/vbios-override/$PNAME"
EOF
printf 'rd.driver.pre=nvidia\n' > "$WORK/files/etc/cmdline.d/20-force_drivers.conf"
printf 'nvidia\n' > "$WORK/files/etc/modules-load.d/vbios-override.conf"

# 6. mkinitcpio config + custom hook.
{
  cat /etc/mkinitcpio.conf
  for f in /etc/mkinitcpio.conf.d/*.conf; do
    [[ -e "$f" ]] || continue
    echo
    echo "# --- $f"
    cat "$f"
  done
  echo
  echo "# vbios-override build additions"
  echo 'MODULES+=(nvidia nvidia_modeset nvidia_drm nvidia_uvm)'
  echo 'MODULES_DECOMPRESS=no'
} > "$WORK/mkinitcpio.conf"

cp -a /usr/lib/initcpio "$WORK/hooks"
mkdir -p "$WORK/hooks/install" "$WORK/hooks/hooks"
cat > "$WORK/hooks/hooks/vbios_override" <<'EOF'
run_earlyhook() {
    modprobe nvidia
}
EOF
cat > "$WORK/hooks/install/vbios_override" <<EOF
build() {
    add_runscript
    add_file "$WORK/files/etc/modprobe.d/zz-vbios-override-test.conf" "/etc/modprobe.d/zz-vbios-override-test.conf" 644
    add_file "$WORK/files/etc/cmdline.d/20-force_drivers.conf" "/etc/cmdline.d/20-force_drivers.conf" 644
    add_file "$WORK/files/etc/modules-load.d/vbios-override.conf" "/etc/modules-load.d/vbios-override.conf" 644
    add_file "$WORK/files/$FW_REL" "/usr/lib/firmware/nvidia/$DRV/vbios-override/$PNAME" 644
    add_file "$VBMOD/nvidia.ko" "/usr/lib/modules/$KVER/updates/vbios-override/nvidia.ko" 644
    add_file "$VBMOD/nvidia-modeset.ko" "/usr/lib/modules/$KVER/updates/vbios-override/nvidia-modeset.ko" 644
    add_file "$VBMOD/nvidia-drm.ko" "/usr/lib/modules/$KVER/updates/vbios-override/nvidia-drm.ko" 644
    add_file "$VBMOD/nvidia-uvm.ko" "/usr/lib/modules/$KVER/updates/vbios-override/nvidia-uvm.ko" 644
    add_file_early "$ASSETS/dsdt-npcf.aml" "/kernel/firmware/acpi/"
}
help() { echo "Force early NVIDIA loading with per-GPU VBIOS override and 100W DSDT."; }
EOF

# 7. Build initramfs (unprivileged; root is only needed to install the final UKI).
log "building initramfs"
mkinitcpio -r "$WORK/modroot" -D "$WORK/hooks" -c "$WORK/mkinitcpio.conf" \
  -A vbios_override -k "$KVER" -g "$WORK/override-initramfs.img" \
  >"$WORK/initramfs-build.log" 2>&1 || {
    tail -n 30 "$WORK/initramfs-build.log" >&2
    die "mkinitcpio failed (see $WORK/initramfs-build.log)"
  }

# 8. Build the UKI.
log "building UKI"
tr -d '\0' < /proc/cmdline > "$WORK/cmdline.txt"
ukify build \
  --linux="/usr/lib/modules/$KVER/vmlinuz" \
  --uname="$KVER" \
  --cmdline="@$WORK/cmdline.txt" \
  --os-release=@/etc/os-release \
  --initrd="$WORK/override-initramfs.img" \
  --output="$WORK/omarchy_linux-100w.efi" \
  >"$WORK/ukify.log" 2>&1 || { cat "$WORK/ukify.log" >&2; die "ukify failed"; }

# 9. Publish atomically (build artifacts stay in $WORK for inspection).
if [[ "$OUT" == "$WORK/omarchy_linux-100w.efi" ]]; then
  : # already written there by ukify
elif [[ "$OUT" == /boot/* ]]; then
  install -d "$(dirname "$OUT")"
  tmp="$(dirname "$OUT")/.$(basename "$OUT").new"
  install -m 0644 "$WORK/omarchy_linux-100w.efi" "$tmp"
  mv -f "$tmp" "$OUT"
else
  install -D -m 0644 "$WORK/omarchy_linux-100w.efi" "$OUT"
fi

log "done: kernel=$KVER driver=$DRV -> $OUT"
sha256sum "$OUT" | awk '{print "[vbios-100w] sha256=" $1}' >&2
