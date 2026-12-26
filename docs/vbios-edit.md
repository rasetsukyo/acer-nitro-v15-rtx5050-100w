# VBIOS edit — RTX 5050 Laptop 75 W → 100 W

## Target image

- GPU: NVIDIA GeForce RTX 5050 Laptop GPU
- PCI ID: `10de:2d98` (GB207M)
- Format: `gb20x-object-directory-v3`
- Stock VBIOS: `98.07.29.00.7E`
- Full ROM size: 921,600 bytes

## Why three fields

On laptops, Dynamic Boost (Windows) / `nvidia-powerd` (Linux) derives the running power limit
from the base TGP plus the platform budget. Raising only the maximum ceiling can leave the card
at its previous limit. The tested edit raises all three together:

| Field | Stock | Edited |
|---|---:|---:|
| `power_max_w` | 75 W | **100 W** |
| `power_default_w` | 50 W | **75 W** |
| `notebook_base_tgp_w` | 60 W | **75 W** |

Other audited fields were left unchanged, including:

- `power_min_w = 5 W`
- `runtime_power_limit_unlock = 0`
- NVVDD OCP = 180 A
- Max operating temperature = 89 °C

The edit changes 106 bytes in the full ROM:

- the three TGP values
- object 19 SHA-384
- directory SHA-384
- two additive checksums

Memory and board tables were compared and found identical.

## Editor commands

Use the matching `nvbios` release from
[Panchovix/nvidia-vbios-vix-editor](https://github.com/Panchovix/nvidia-vbios-vix-editor/releases).

```bash
# Inspect fields
./nvbios fields assets/stock.rom

# Edit a copy
./nvbios edit assets/stock.rom assets/edited.rom \
  --set power_default_w=75 \
  --set notebook_base_tgp_w=75 \
  --set power_max_w=100

# Verify the edited image
./nvbios verify assets/edited.rom

# Save the single-chain loader payload
./nvbios normalize assets/edited.rom assets/payload.bin
```

On this exact stock image the normalized payload is 921,600 bytes and has SHA-256:

```text
fc619b84422de4df1ad00f3e601786d45221432c213ddaf1b00f12908541cb9d
```

Stock image SHA-256 for the same package:

```text
06b8ae709fd95c2d5284bb4391d8a2a0297311c4365bc060bf4a02bd073e8c9b
```

## Important notes

- **Never flash an edited VBIOS.** The cryptographic signature no longer matches. Use the
  loader-family in-memory override instead.
- Editing the VBIOS is not enough by itself on the Linux test machine: the ACPI platform budget
  (`NPCF.ACBT`, stock 80 W) also had to be raised to 100 W. See `docs/dsdt-patch.md`.
- The edited VBIOS keeps stock DC/battery D-notifier limits; the 100 W profile is AC-only.
- The laptop's VRM, cooling and adapter were sized for the stock limits. Raise limits at your own
  risk and monitor temperatures.
- Do not redistribute Acer's stock or edited firmware. Generate the files from your own dump.
