# ACPI DSDT patch — raise the platform budget to 100 W

## Why it is needed

The tested Acer Nitro V 15's stock DSDT exposes an AC platform budget of **80 W**
(`NPCF.ACBT = 0x0280`). Linux `nvidia-powerd` reads the NVPCF `_DSM` subfunction 2, where
`TGPA` is derived from `ACBT`. Raising only the VBIOS max limit leaves the platform request
capped around the stock 80 W budget.

The Linux override UKI therefore embeds a patched DSDT with `NPCF.ACBT = 0x0320` (100 W). The
system DSDT and the stock boot entry remain unchanged.

## Stock values on the test machine

- `NPCF.ACBT = 0x0280` (640 × 125 mW = 80 W)
- Six DSDT branches contain this value: `CCOL` 0/1/4/5/6 and the Linux `OSYS` init branch
- `AMAT = 0x0960` (300 W) and `ATPP = 0x0A00` (320 W) are unchanged
- Stock DSDT was the existing 80 W ACPI override on the machine

## How to make the patched AML

```bash
sudo cat /sys/firmware/acpi/tables/DSDT > assets/dsdt-stock.aml
cd assets
iasl -d dsdt-stock.aml
cp dsdt-stock.dsl dsdt-100w.dsl
```

In `dsdt-100w.dsl`, locate every `NPCF` branch and change each `ACBT` value from `0x0280` to
`0x0320`:

```asl
ACBT = 0x0320
```

Do **not** change `AMAT` or `ATPP`, and do not change unrelated `0x0280` values. In the tested
file there are six `ACBT` assignments.

Compile and check:

```bash
iasl -tc dsdt-100w.dsl
cp dsdt-100w.aml dsdt-npcf.aml
```

Expected:

- `iasl` exits with 0 errors
- Six `ACBT` assignments with `0x0320`
- `AMAT=0x0960`, `ATPP=0x0A00` unchanged
- The 100 W AML size is 228,890 bytes (`0x37E1A`) on the tested machine
- SHA-256:
  `4c4d96b2b42fcd2e890e6b06ac8c4cc629f4f4ccacf2602096325873f6eb2ebd`

The hash will only match if your stock DSDT is the same Acer package. Always inspect your own
DSDT; do not use a patched AML from another model or firmware version.

## How the Linux loader uses it

The rebuild script passes the patched file to `mkinitcpio` as an early ACPI table:

```text
add_file_early "$ASSETS/dsdt-npcf.aml" "/kernel/firmware/acpi/"
```

At boot the kernel should log:

```text
ACPI: DSDT ACPI table found in initrd [kernel/firmware/acpi/dsdt-npcf.aml][0x37e1a]
ACPI: Table Upgrade: override [DSDT-ACRSYS-ACRPRDCT]
```

The patched DSDT is only inside the override UKI. Booting the stock entry gives the stock
platform behavior.

## Windows and other operating systems

This DSDT override is a Linux initramfs feature. The repository does not include a Windows ACPI
patch. On Windows the VBIOS-only edit may still be capped by the stock 80 W platform budget; see
`docs/windows.md`.
