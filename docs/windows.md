# Windows 10/11 notes

The VBIOS edit itself is platform-neutral. The upstream
[NVIDIA Windows VBIOS Vix Loader](https://github.com/Panchovix/nvidia-windows-vbios-vix-loader)
loads an edited VBIOS in memory through the NVIDIA driver registry key and never flashes the
card.

**Tested status:** the author has not tested this on Windows on the Acer Nitro V 15. The
instructions below follow the upstream loader's documented workflow; treat Windows support as
experimental on this model and keep the stock state recoverable.

## Important difference from Linux

On Linux, the tested 100 W result also required raising the ACPI DSDT platform budget
(`NPCF.ACBT`) from 80 W to 100 W. This repository's Linux UKI embeds that patched DSDT; it is
**not** a Windows ACPI patch.

On Windows, the VBIOS fields can be loaded, but the laptop's ACPI/Dynamic Boost platform budget
may still cap the running limit below 100 W. There is no safe, tested Windows DSDT override in
this repo. If you try it, verify the actual running limit under load and report the result.

## Requirements

From the upstream Windows loader's documentation:

- Windows 10 or 11, 64-bit
- Administrator account
- NVIDIA driver **616.x, 617.x, or 621.x** (616.56 or newer)
- A payload file for this exact GPU model (`10de:2d98`)

Graphics driver updates can recreate the driver registry key and remove the override. Run
`verify` after every driver update.

## 1. Prepare the edited VBIOS

Get your own stock VBIOS with GPU-Z (the small arrow next to the BIOS version → *Save to file…*).
Keep the original file.

Download the matching
[VBIOS Vix Editor](https://github.com/Panchovix/nvidia-vbios-vix-editor/releases) Windows
release and verify it against `SHA256SUMS`.

From an elevated PowerShell:

```powershell
# Inspect the stock fields
.\nvbios.exe fields stock.rom

# Edit the three Dynamic Boost / TGP fields used in this project
.\nvbios.exe edit stock.rom edited.rom `
  --set power_default_w=75 `
  --set notebook_base_tgp_w=75 `
  --set power_max_w=100

.\nvbios.exe verify edited.rom

# If needed to produce a single-chain payload:
.\nvbios.exe normalize edited.rom payload.bin
```

You can also use the GUI (`nvbios-gui.exe`), which validates changes as you type.

Do **not** flash `edited.rom` with nvflash or another SPI tool.

## 2. Load it with the Windows Vix Loader

Download the Windows loader release from
[Panchovix/nvidia-windows-vbios-vix-loader](https://github.com/Panchovix/nvidia-windows-vbios-vix-loader/releases)
and verify its files against `SHA256SUMS`.

Elevated PowerShell:

```powershell
# List NVIDIA GPUs and current override state
.\vbios-loader.exe status

# Show what would be written, without writing
.\vbios-loader.exe load .\payload.bin --gpu 0 --dry-run

# Store the override
.\vbios-loader.exe load .\payload.bin --gpu 0
```

Restart Windows to apply it. Shutdown with Fast Startup on can keep the old driver state; a
normal Restart is the reliable option.

Then verify:

```powershell
.\vbios-loader.exe verify --gpu 0
```

The result `override-active` means the driver loaded the stored image. You can check the passed
power limits with GPU-Z, `nvidia-smi -q -d POWER`, or another monitoring tool. Check the hardware
temperature and battery behavior under load as well.

## 3. Roll back

From an elevated PowerShell:

```powershell
.\vbios-loader.exe unload --gpu 0
```

Restart Windows. If a bad image prevents Windows from starting, use Safe Mode and remove the
override there, following the upstream loader's troubleshooting section.

## Known caveats

- **Untested by this repository's author on ANV15-52.**
- **ACPI/Dynamic Boost cap may remain.** The Linux setup needed the DSDT `ACBT` patch as well as
  the VBIOS change. If Windows only reports 75–80 W under load, that is likely the platform cap,
  not necessarily a failed VBIOS load; check `verify`.
- **Battery/DC limits remain stock.** This edit is intended for AC-powered use.
- **135 W adapter.** A 180 W compatible adapter is recommended for sustained combined CPU + GPU
  loads. A separate ACTPFix investigation suggests a possible EC adapter-profile change at offset
  `0x6D` may be needed on this model for 180 W operation; it is not integrated or verified here.
- **Driver dependence.** Future NVIDIA drivers may reject the registry override. Keep the
  loader's `unload` path and stock files available.
- **No redistribution.** Do not upload Acer's stock VBIOS or ACPI tables to the repository.

If you get a working Windows result on this model, please open an issue with the driver version,
`vbios-loader verify` output, and observed power/temperature under load.
