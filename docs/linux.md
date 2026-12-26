# Linux setup — Arch Linux + Limine

This is the path actually tested on the Acer Nitro V 15 ANV15-52. It builds a **second UKI**
containing patched NVIDIA open modules, the edited VBIOS payload, and the 100 W DSDT. The stock
UKI, stock Limine default entry and system firmware remain untouched.

The helper scripts are written for an Arch-style system using `mkinitcpio`, `ukify`,
`nvidia-open-dkms`, and Limine. Other distros can adapt the concepts, but will need their own
boot-image tooling.

## 0. Requirements

- Arch Linux (the tested setup)
- `nvidia-open-dkms` with open kernel modules, matching installed kernel headers
- `mkinitcpio`, `ukify`, `depmod`, `python3`, `git`, `patch`, `make`
- `acpica` for `iasl`
- Limine with UKI support and enough free space on `/boot`
- **Secure Boot off**, or a signing flow you already control (the built UKI is unsigned by default)
- `sudo` access

```bash
sudo pacman -S --needed base-devel git python3 acpica nvidia-open-dkms linux-headers
# If ukify is not already installed:
sudo pacman -S --needed systemd-ukify
```

Check the GPU and current VBIOS first:

```bash
nvidia-smi --query-gpu=name,pci.bus_id,driver_version,vbios_version --format=csv
lspci -nn -d 10de:
```

The test machine is `10de:2d98`, VBIOS `98.07.29.00.7E`.

## 1. Obtain the stock VBIOS

On this laptop the sysfs ROM read is **truncated at 162,304 bytes** because the kernel stops at
the EFI last-image flag. Do not build from that truncated file.

The tested method was to extract the full 921,600-byte image from Acer's official
`Update_VBIOS_X2.exe`. For the exact `98.07.29.00.7E` package used here, the full image starts at
offset `0x1685234`:

```bash
# Example for the exact Acer package used by this project. Verify the result yourself.
dd if=Update_VBIOS_X2.exe of=assets/stock.rom bs=1 skip=$((0x1685234)) count=921600 status=progress
ls -l assets/stock.rom
head -c 2 assets/stock.rom | od -An -tx1   # should show 55 aa
sha256sum assets/stock.rom
```

The expected stock SHA-256 for this exact version is:

```text
06b8ae709fd95c2d5284bb4391d8a2a0297311c4365bc060bf4a02bd073e8c9b
```

If your file/hash differs, stop and confirm you have the right VBIOS version for your laptop.
Do not use a ROM from a different model or revision.

## 2. Edit the VBIOS to 100 W

Follow `docs/vbios-edit.md` for the detailed commands. The short version:

```bash
# Example: use the matching nvbios editor release from
# https://github.com/Panchovix/nvidia-vbios-vix-editor/releases
assets/stock.rom -> assets/edited.rom

./nvbios edit assets/stock.rom assets/edited.rom \
  --set power_default_w=75 \
  --set notebook_base_tgp_w=75 \
  --set power_max_w=100

./nvbios verify assets/edited.rom
./nvbios normalize assets/edited.rom assets/payload.bin
```

For this exact stock image, the edited full ROM's SHA-256 was:

```text
fc619b84422de4df1ad00f3e601786d45221432c213ddaf1b00f12908541cb9d
```

Your edited hash will only match if your start image is the same package. Verify the fields with
`./nvbios fields assets/edited.rom` rather than relying on the hash alone.

**Never flash the edited image.** The loader uses it in memory only.

## 3. Prepare the 100 W DSDT

The stock Acer DSDT has an AC platform budget (`NPCF.ACBT`) of 80 W. The VBIOS edit alone will
be capped near that platform budget, so the tested setup raises it to 100 W. See
`docs/dsdt-patch.md` for the full explanation.

```bash
sudo cat /sys/firmware/acpi/tables/DSDT > assets/dsdt-stock.aml
cd assets
iasl -d dsdt-stock.aml
cp dsdt-stock.dsl dsdt-100w.dsl
# Edit dsdt-100w.dsl: change the six NPCF ACBT 0x0280 values to 0x0320.
# Leave AMAT 0x0960 and ATPP 0x0A00 unchanged.
iasl -tc dsdt-100w.dsl
cp dsdt-100w.aml dsdt-npcf.aml
cd ..
```

Validation for the tested machine:

- `NPCF.ACBT` appears with `0x0320` six times
- `AMAT=0x0960` and `ATPP=0x0A00` are unchanged
- `iasl` reports 0 errors
- The patched AML SHA-256 was
  `4c4d96b2b42fcd2e890e6b06ac8c4cc629f4f4ccacf2602096325873f6eb2ebd`
  (only compare this if your stock DSDT matches the same Acer package)

This AML is embedded **only** in the override UKI. The system DSDT and stock UKI stay at the
stock 80 W table.

## 4. Get the upstream Linux loader

Clone the loader into the `assets` directory expected by the scripts:

```bash
git clone https://github.com/Panchovix/nvidia-linux-vbios-vix-loader assets/vix-loader
git -C assets/vix-loader checkout fc549fef3aacc57478f1e9740f4457a521b0f51c
```

The scripts call `assets/vix-loader/nvbios`. The install helper verifies that the checkout is at
the reviewed commit above before copying it to `/usr/local/lib/vbios-100w`, because the pacman
hook later runs that code as root. To update later, review a newer upstream commit and pass its
hash through `VBIOS_100W_VIX_COMMIT`. Check the checkout works:

```bash
python3 assets/vix-loader/nvbios --version
```

## 5. Install the rebuild helper and pacman hook

Place these three generated files in `assets/` first:

- `assets/payload.bin`
- `assets/dsdt-npcf.aml`
- `assets/vix-loader/`

Then install the helper (this does not modify the stock UKI or flash anything):

```bash
sudo ./scripts/install-rebuild-hook.sh
```

This installs:

| Path | Role |
|---|---|
| `/usr/local/bin/vbios-100w-rebuild` | Rebuilds the override UKI |
| `/usr/local/lib/vbios-100w/` | payload, DSDT, vix-loader copy |
| `/etc/pacman.d/hooks/95-vbios-100w-rebuild.hook` | Rebuilds after `linux`, `linux-headers`, or `nvidia-open-dkms` updates |
| `/var/lib/vbios-100w/` | Build work dir and logs |

The script builds in `/var/lib/vbios-100w/` and atomically installs:

```text
/boot/EFI/Linux/omarchy_linux-100w.efi
```

That default path matches the test machine's UKI layout. For another layout, edit the `OUT`
default in `/usr/local/bin/vbios-100w-rebuild` or set `VBIOS_100W_OUT` (the pacman hook does
not pass custom environment variables).

## 6. Build the first override UKI

```bash
sudo /usr/local/bin/vbios-100w-rebuild
```

Logs to inspect on failure:

- `/var/lib/vbios-100w/modules-build.log`
- `/var/lib/vbios-100w/initramfs-build.log`
- `/var/lib/vbios-100w/ukify.log`

The rebuild fails safely: if a kernel or NVIDIA driver no longer accepts the loader patch, the
existing override UKI is not replaced. Boot the normal entry until the loader supports the new
driver.

## 7. Add the separate Limine entry

```bash
sudo ./scripts/install-100w.sh
```

The script:

- backs up `/boot/limine.conf`
- appends a separate manual stanza for `omarchy_linux-100w.efi`
- leaves the stock entry and stock UKI untouched

Check the Limine timeout. The test machine's Limine config had a 1-second menu timeout, which
makes the menu effectively invisible:

```bash
sudo sed -i 's/^timeout: .*/timeout: 10/' /boot/limine.conf
```

You can also reboot once with:

```bash
systemctl reboot --boot-loader-menu=15
```

## 8. Reboot and validate

Choose **“Arch Linux (RTX 5050 100W VBIOS override)”** in the Limine menu. Then:

```bash
./scripts/validate-100w.sh
```

Expected indicators on this machine:

- `nvidia-smi -q -d POWER` shows **Default 75.00 W / Max 100.00 W**
- `journalctl -k -b` shows `NVRM: vbios_override: GPU 0000:01:00 selected: ...`
- `journalctl -k -b` shows `ACPI: Table Upgrade: override [DSDT-ACRSYS-ACRPRDCT]`
- `nvidia-powerd` is active

Note: the module parameter listing may not show `vbios` parameters even when the override is
active. Use the kernel log and `nvidia-smi` limits instead.

## 9. Automatic rebuilds after updates

The pacman hook runs after `linux`, `linux-headers`, or `nvidia-open-dkms` transactions and
rebuilds the pinned override UKI for the newest installed kernel. The stock UKI always uses the
new kernel normally.

If the build fails, boot the stock entry. Update the upstream vix-loader and repeat the build.

### Optional local NVIDIA module patches

The rebuild script can apply extra patches to the NVIDIA open-module source after the VBIOS
loader patch. It auto-detects `/usr/local/share/nvidia-prh-patch/*.patch` when that directory
exists, or uses the directory given in `VBIOS_100W_PRH_PATCH_DIR`. Set
`VBIOS_100W_PRH_PATCH_DIR=none` to disable this step. These patches are local additions, not part
of the upstream loader; if one fails to apply the build stops without replacing the existing UKI.

## 10. Roll back

Boot the normal stock entry and/or run:

```bash
sudo ./scripts/rollback-100w.sh
```

This removes `/boot/EFI/Linux/omarchy_linux-100w.efi`, deletes only the manual override stanza
from `/boot/limine.conf`, and uninstalls the pacman hook, rebuild helper, installed assets and
build directory. It leaves later Limine config changes and the stock entry intact, and saves a
pre-rollback copy of `limine.conf` without restoring it automatically. Use
`sudo ./scripts/rollback-100w.sh --keep-helper` if you want to keep the rebuild setup installed.

## Adapter, thermals and AC-only notes

- The 100 W profile is AC-only; the DC/battery D-notifier limits were not changed.
- Acer's stock adapter is 135 W. A GPU-only test at 96 W kept the battery at `Full`, but combined
  CPU + GPU load can exceed 135 W; a compatible 180 W adapter is recommended.
- The VBIOS max operating temperature is 89 °C. Watch the unlabeled Acer EC external sensor
  (`acer` hwmon `temp3`) as well as GPU/CPU package temperatures during long loads.
- The EC was not modified. A separate ACTPFix investigation suggests the ANV15-52 may require a
  runtime adapter-profile change at EC offset `0x6D` to use a 180 W adapter correctly. This is not
  integrated or verified here; treat 180 W automatic detection as an open follow-up. Do not
  modify or flash EC firmware based on this note.
