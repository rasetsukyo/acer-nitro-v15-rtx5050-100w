# Local assets (not tracked)

Put **your own** generated files here. They are ignored by git so firmware is not redistributed.

Required for the Linux helper scripts:

```text
assets/payload.bin          # normalized edited VBIOS from your own dump
assets/dsdt-npcf.aml        # 100 W DSDT compiled from your own DSDT
assets/vix-loader/          # git clone of Panchovix/nvidia-linux-vbios-vix-loader at pinned commit fc549fe
```

See `docs/linux.md` and `docs/vbios-edit.md`. Never commit Acer firmware, UKIs, or dumps.
