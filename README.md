# Acer Nitro V 15 (ANV15-52) RTX 5050 Laptop — 75 W → 100 W

A practical guide and Arch/Limine helper scripts for raising the RTX 5050 Laptop GPU
power ceiling on an **Acer Nitro V 15 ANV15-52** from **75 W to 100 W** without flashing
the GPU SPI flash.

The override uses the upstream [NVIDIA VBIOS Vix Loader](https://github.com/Panchovix/nvidia-linux-vbios-vix-loader)
family, plus a separately patched ACPI DSDT so the platform power budget (`NPCF.ACBT`) allows
100 W. The stock boot entry and stock VBIOS remain untouched.

> **Use at your own risk.** A modified VBIOS can raise power, current, clocks and temperatures
> beyond the laptop's original design. You are responsible for any damage. Do not flash an
> edited VBIOS with nvflash or any SPI tool. Keep a copy of your original ROM and a known-good
> boot entry.

## Tested configuration

| Item | Value |
|---|---|
| Laptop | Acer Nitro V 15 ANV15-52-574M (`Sportage_RTH`, ACRSYS/ACRPRDCT) |
| dGPU | NVIDIA GeForce RTX 5050 Laptop GPU (`10de:2d98`, GB207M, 8 GB) |
| Stock VBIOS | `98.07.29.00.7E` |
| OS | Arch Linux, kernel `7.3.6-arch1-2` |
| NVIDIA driver | `nvidia-open-dkms 620.73.04` (open kernel modules) |
| Boot | Limine 12.11.3, UKI + manual override stanza |
| Secure Boot | Off (the override UKI is unsigned) |
| Platform budget in stock ACPI | 80 W (`NPCF.ACBT = 0x0280`) |

### What was changed

The VBIOS edit changes three fields together, because Dynamic Boost / `nvidia-powerd` derives
the running limit from the platform budget plus base TGP:

| VBIOS field | Stock | Edited |
|---|---:|---:|
| `power_default_w` | 50 W | **75 W** |
| `notebook_base_tgp_w` | 60 W | **75 W** |
| `power_max_w` | 75 W | **100 W** |

The full 921,600-byte ROM differs by only 106 bytes (the 3 fields, object/directory SHA-384,
and additive checksums). Memory, board, display and mux tables were byte-identical.

The DSDT edit raises `NPCF.ACBT` from `0x0280` (80 W) to `0x0320` (100 W). It is embedded only
in the override UKI; the stock firmware and stock boot entry keep the 80 W table.

## Results on the test machine

- With a synthetic compute load: **96.0–96.3 W sustained**, ~2722 MHz, peak GPU temp ~85 °C.
- In Cyberpunk 2077: ~66 W average at 96 % GPU utilisation, ~75 °C GPU, ~77 °C CPU package,
  battery stays `Full` on AC. The game does not saturate the 100 W ceiling.
- `nvidia-smi -q -d POWER` reports **Default 75.00 W / Max 100.00 W**.
- Kernel log shows the loader line `NVRM: vbios_override: GPU 0000:01:00 selected: ...` and
  `ACPI: Table Upgrade: override [DSDT-ACRSYS-ACRPRDCT]`.

A 30-second Cyberpunk 2077 sample is summarized in the [original r/AcerNitro post](https://www.reddit.com/r/AcerNitro/comments/1yry5dh/unlocked_acer_nitro_v_15_rtx_5050_from_75w_to/)
and in the [Linux docs](docs/linux.md) validation notes.

## Repository contents

| Path | Purpose |
|---|---|
| [docs/linux.md](docs/linux.md) | Full Arch/Limine setup: VBIOS extraction/edit, DSDT edit, UKI build, install, rebuild hook, rollback |
| [docs/windows.md](docs/windows.md) | Windows 10/11 path using the upstream Windows VBIOS Vix Loader (VBIOS-only, untested by the author) |
| [docs/vbios-edit.md](docs/vbios-edit.md) | Exact VBIOS fields and verification details |
| [docs/dsdt-patch.md](docs/dsdt-patch.md) | How the Acer DSDT `NPCF.ACBT` patch was made |
| [docs/troubleshooting.md](docs/troubleshooting.md) | Recovery, GSP rejection, Limine, driver updates |
| [docs/benchmark.md](docs/benchmark.md) | Stock vs 100 W benchmark procedure and results template |
| [scripts/](scripts/) | Arch/Limine helper scripts, including automatic rebuild on kernel/NVIDIA updates and a telemetry sampler |
| [assets/](assets/) | Placeholder directory for user-supplied files (never committed) |

**No Acer VBIOS or ACPI firmware is included in this repository.** You must provide your own
stock VBIOS dump and DSDT from your own laptop.

## Quick start (Linux)

1. Read `docs/linux.md` and `docs/vbios-edit.md`.
2. Put your own generated files in `assets/`:
   - `assets/payload.bin` — normalized edited VBIOS chain
   - `assets/dsdt-npcf.aml` — patched 100 W DSDT
   - `assets/vix-loader/` — pinned clone of the upstream Linux loader (`fc549fe`)
3. Install the rebuild helper and automatic pacman hook:
   ```bash
   sudo ./scripts/install-rebuild-hook.sh
   ```
4. Run it manually once:
   ```bash
   sudo /usr/local/bin/vbios-100w-rebuild
   ```
5. Add the separate Limine entry:
   ```bash
   sudo ./scripts/install-100w.sh
   ```
6. Reboot, choose the 100 W entry, and validate:
   ```bash
   ./scripts/validate-100w.sh
   ```
7. Roll back at any time by booting the stock entry, or:
   ```bash
   sudo ./scripts/rollback-100w.sh
   ```
   Rollback removes the override UKI, its Limine stanza, the pacman hook, the rebuild helper,
   and the installed assets. Add `--keep-helper` if you want to keep the rebuild setup.

## Important limitations

- **AC only.** The edited VBIOS leaves the DC/battery D-notifier limits untouched. The 100 W
  profile applies on AC power.
- **Adapter.** Acer's stock adapter for this model is 135 W. A GPU-only 96 W load stayed on
  battery `Full`, but combined CPU + GPU load can exceed 135 W. A compatible 180 W adapter is
  recommended before relying on sustained 100 W under all loads.
- **180 W adapter / EC follow-up.** The EC was not modified. A separate ACTPFix investigation
  suggests the ANV15-52 may need a runtime adapter-profile change at EC offset `0x6D` to use a
  180 W adapter properly. That work is not integrated or verified in this repository, so treat
  180 W adapter behavior as an open follow-up rather than automatic detection. Do not blindly
  modify or flash EC firmware.
- **Thermals.** The VBIOS max operating temperature is 89 °C. On the test machine a 100 W
  synthetic load reached ~85 °C and Cyberpunk stayed near 74 °C. Clean fans and consider PTM7950
  plus putty on the VRM/VRAM if you run sustained loads.
- **Driver dependence.** Both loaders rely on NVIDIA driver behavior. A future driver may reject
  the override; if it does, the card falls back to its stock VBIOS. Keep the stock boot entry.
- **No `nvidia-smi -pl`.** On this laptop the runtime power-limit unlock field stays 0; the
  override works through Dynamic Boost / platform TGP, not the runtime slider.
- **Windows.** The VBIOS edit itself is usable via the upstream Windows loader, but the ACPI
  DSDT override described here is Linux-specific. Windows results on this exact model are
  untested; see `docs/windows.md`.

## Credits

- [Panchovix/nvidia-vbios-vix-editor](https://github.com/Panchovix/nvidia-vbios-vix-editor)
- [Panchovix/nvidia-linux-vbios-vix-loader](https://github.com/Panchovix/nvidia-linux-vbios-vix-loader)
- [Panchovix/nvidia-windows-vbios-vix-loader](https://github.com/Panchovix/nvidia-windows-vbios-vix-loader)
- `@pantsoftime` for the original `vbios_override` work

## License

MIT — see [LICENSE](LICENSE). Not affiliated with or endorsed by NVIDIA or Acer.
