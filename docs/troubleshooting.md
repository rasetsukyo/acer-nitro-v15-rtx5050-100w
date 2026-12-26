# Troubleshooting and recovery

## The Limine menu disappears too fast

The test machine's `/boot/limine.conf` had a 1-second timeout. Set it to 10 seconds:

```bash
sudo sed -i 's/^timeout: .*/timeout: 10/' /boot/limine.conf
```

Or select the menu for one boot:

```bash
systemctl reboot --boot-loader-menu=15
```

## How do I know the override loaded?

After boot:

```bash
nvidia-smi -q -d POWER | grep -E 'Default Power Limit|Max Power Limit'
sudo journalctl -k -b | grep -E 'vbios_override|Table Upgrade|dsdt-npcf'
```

Expected on the test machine:

```text
NVRM: vbios_override: GPU 0000:01:00 selected: 921600 bytes from offset 0x0 staged for GSP
ACPI: Table Upgrade: override [DSDT-ACRSYS-ACRPRDCT]
```

The default/max limits should report 75.00 W / 100.00 W.

A missing `/sys/module/nvidia/parameters/*vbios*` entry does **not** prove the override failed;
use the kernel log and power limits instead.

## GSP rejected the image / card still at stock limit

The kernel will log that the image was rejected and the card falls back to its stock VBIOS.

- Confirm the payload is the normalized single-chain file for `10de:2d98`.
- Confirm the registry/firmware filename configured in the initramfs matches the payload.
- Confirm the VBIOS payload passes `nvbios verify`.
- Check the kernel and driver version; the loader patch may need an update.

If it fails, boot the normal stock entry and keep using 75 W.

## The override UKI does not boot

1. Boot the stock entry (the normal Arch entry is untouched).
2. Use the Limine menu; the stock entry should still be the default.
3. If you need to remove the custom entry without restoring an old config, use the rollback
   script. It edits only the override stanza:

   ```bash
   sudo ./scripts/rollback-100w.sh
   ```

4. For manual emergency recovery from an older pre-install backup:

   ```bash
   sudo ls -lt /boot/limine.conf.pre-vbios100-* | head
   sudo cp -a /boot/limine.conf.pre-vbios100-YYYYMMDD-HHMMSS /boot/limine.conf
   ```

## The pacman hook build fails after an update

The hook is designed to fail without replacing the existing override UKI.

- Read the logs in `/var/lib/vbios-100w/`:
  - `modules-build.log`
  - `initramfs-build.log`
  - `ukify.log`
- Boot the stock entry and update the upstream `nvidia-linux-vbios-vix-loader` checkout.
- Run `sudo /usr/local/bin/vbios-100w-rebuild` manually after updating.

## `nvidia-smi -pl` does not work

On this laptop the VBIOS field `runtime_power_limit_unlock` is 0; the runtime slider is not the
mechanism used by this modification. The 100 W limit is requested through the VBIOS fields plus
the ACPI platform budget and is picked up by `nvidia-powerd` / Dynamic Boost.

## Battery drains while gaming

The VBIOS DC limits were not changed. A 135 W Acer adapter may be insufficient for full CPU +
GPU load even if a GPU-only stress test holds the battery at `Full`. Use a compatible 180 W
adapter and check `/sys/class/power_supply/BAT1/power_now` and battery status under load.

Do not modify the EC firmware. A separate ACTPFix investigation suggests the ANV15-52 may need a
runtime adapter-profile change at EC offset `0x6D` to use a 180 W adapter properly; that work is
not integrated or verified in this repository.

## Secure Boot

The generated override UKI is unsigned. With Secure Boot enabled, booting it will fail unless
you sign it with your own keys. Disable Secure Boot or sign the UKI using your normal signing
flow.

## Unrelated: Reddit post and test data

The original write-up was posted to r/AcerNitro:
<https://www.reddit.com/r/AcerNitro/comments/1yry5dh/unlocked_acer_nitro_v_15_rtx_5050_from_75w_to/>
