#!/usr/bin/env bash
# Run after booting the "RTX 5050 100W VBIOS override" Limine entry.
set -u
echo "== power limits =="
nvidia-smi -q -d POWER | grep -E "Current Power Limit|Requested Power Limit|Default Power Limit|Max Power Limit|Min Power Limit|Average Power Draw"
echo "== kernel override evidence =="
sudo journalctl -k -b --no-pager | grep -E "vbios_override|dsdt-npcf|ACPI: Table Upgrade" | head -10
echo "== active DSDT hash =="
sudo sha256sum /sys/firmware/acpi/tables/DSDT
echo "== nvidia-powerd =="
systemctl is-active nvidia-powerd
echo "== GPU load check (run a game/benchmark in parallel) =="
nvidia-smi --query-gpu=power.draw,power.limit,temperature.gpu,clocks.current.graphics,clocks_throttle_reasons.sw_power_cap,clocks_throttle_reasons.hw_thermal_slowdown --format=csv -l 1 &
PID=$!
echo "Monitoring for 20s..."; sleep 20; kill $PID 2>/dev/null || true
echo "== AC/battery =="
cat /sys/class/power_supply/ACAD/online /sys/class/power_supply/BAT1/status /sys/class/power_supply/BAT1/power_now 2>/dev/null || true
