# Stock vs 100 W benchmark

The repo has validated that the override boots and reports **Default 75 W / Max 100 W**, and
that a synthetic load sustained ~96 W. It does **not** yet have a fair stock-vs-100W benchmark.
If you want to know whether the edit is worthwhile on your own machine, run the same workload on
both entries and compare.

## What to compare

- FPS or benchmark score (same settings, resolution, game version, scene)
- Average GPU power (W)
- GPU core clock (MHz) and utilisation (%)
- GPU and CPU temperatures
- Battery status / `power_now` while plugged in
- Throttle reasons, if visible

## Procedure

1. Reboot into the **normal stock Arch entry** and confirm the limit:
   ```bash
   nvidia-smi -q -d POWER | grep -E 'Default Power Limit|Max Power Limit'
   ```
2. Start the chosen workload (game built-in benchmark, Blender, compute stress, etc.) and record
   the score/FPS after a 20–30 minute run. In another terminal, sample telemetry:
   ```bash
   ./scripts/benchmark-gpu.sh 1800 stock.csv
   ```
3. Reboot into the **100 W override entry**, confirm the limit reports 100 W, and run the exact
   same workload with the same settings:
   ```bash
   ./scripts/benchmark-gpu.sh 1800 override.csv
   ```
4. Compare the two summaries and the CSV data. Note whether the 135 W adapter held the battery
   at `Full` or the battery drained during combined CPU + GPU load.

The sampler records GPU power/temp/utilisation/clocks and throttle flags, CPU package temperature
(if coretemp is available), Acer fan/external sensors (if present), and AC/battery status,
percentage and `power_now` (if exposed by the battery driver).

## Results template

| Entry | Score/FPS | Avg GPU W | Max GPU W | Avg GPU °C | Avg SM MHz | Avg CPU °C | Battery |
|---|---:|---:|---:|---:|---:|---:|---|
| Stock (75 W) | | | | | | | |
| Override (100 W) | | | | | | | |

## Known results on the author's machine

Only the 100 W side has been tested so far:

- Synthetic compute load: 96.0–96.3 W sustained, ~2722 MHz, peak GPU temp ~85 °C
- Cyberpunk 2077: ~66 W average at 96 % GPU utilisation, ~75 °C GPU, ~77 °C CPU package,
  battery `Full` on AC

Those numbers show the override works, but they are not a stock-vs-100W comparison. A proper
A/B run is still needed to quantify the real gain.
