#!/usr/bin/env bash
# Sample GPU/CPU/fan/power telemetry at 1 Hz for a repeatable benchmark comparison.
# Usage: ./benchmark-gpu.sh [seconds] [output.csv]
# Run the same workload on the stock entry and the 100W entry, then compare summaries.
set -euo pipefail

DURATION="${1:-60}"
OUT="${2:-$PWD/gpu-benchmark-$(date +%Y%m%d-%H%M%S).csv}"
GPU_INDEX="${GPU_INDEX:-0}"

[[ "$DURATION" =~ ^[0-9]+$ ]] || { echo "seconds must be a positive integer" >&2; exit 2; }
(( DURATION > 0 )) || { echo "seconds must be greater than 0" >&2; exit 2; }
command -v nvidia-smi >/dev/null || { echo "nvidia-smi not found" >&2; exit 1; }

# Locate hwmon inputs without assuming fixed hwmon numbers.
find_hwmon() {
  local wanted="$1"
  local d
  for d in /sys/class/hwmon/hwmon*; do
    [[ -r "$d/name" ]] || continue
    [[ "$(cat "$d/name" 2>/dev/null)" == "$wanted" ]] && { echo "$d"; return 0; }
  done
  return 1
}
CORETEMP="$(find_hwmon coretemp || true)"
ACER="$(find_hwmon acer || true)"

read_cpu_temp() {
  [[ -n "$CORETEMP" ]] || { echo ""; return; }
  local f="$CORETEMP/temp1_input"
  [[ -r "$f" ]] && echo $(( $(cat "$f") / 1000 )) || echo ""
}
read_acer() {
  local idx="$1"
  [[ -n "$ACER" && -r "$ACER/$idx" ]] && cat "$ACER/$idx" || echo ""
}
battery_dir() {
  local d
  for d in /sys/class/power_supply/BAT*; do
    [[ -d "$d" ]] && { basename "$d"; return; }
  done
  echo ""
}
ac_online() {
  local d
  for d in /sys/class/power_supply/AC*; do
    [[ -r "$d/online" ]] && { cat "$d/online"; return; }
  done
  echo ""
}
BAT="$(battery_dir)"

echo "t_s,timestamp,gpu_w,gpu_temp_c,gpu_util_pct,gpu_sm_mhz,gpu_mem_mhz,pstate,cpu_pkg_c,fan1_rpm,fan2_rpm,ext_temp_c,bat_status,ac_online" > "$OUT"
echo "Sampling ${DURATION}s from GPU $GPU_INDEX -> $OUT"

for ((i = 0; i < DURATION; i++)); do
  t=$(date +%s)
  ts=$(date -Is)
  nv=$(nvidia-smi -i "$GPU_INDEX" --query-gpu=power.draw,temperature.gpu,utilization.gpu,clocks.current.graphics,clocks.current.memory,pstate --format=csv,noheader,nounits 2>/dev/null | head -1 || true)
  IFS=',' read -r gw gt gu gsm gmem ps <<<"$nv"
  trim() { sed 's/^[[:space:]]*//;s/[[:space:]]*$//'; }
  gw=$(printf '%s' "${gw:-}" | trim); gt=$(printf '%s' "${gt:-}" | trim)
  gu=$(printf '%s' "${gu:-}" | trim); gsm=$(printf '%s' "${gsm:-}" | trim)
  gmem=$(printf '%s' "${gmem:-}" | trim); ps=$(printf '%s' "${ps:-}" | trim)
  ct=$(read_cpu_temp)
  f1=$(read_acer fan1_input); f2=$(read_acer fan2_input)
  ext=$(read_acer temp3_input); [[ -n "$ext" ]] && ext=$((ext / 1000)) || ext=""
  bs=""; [[ -n "$BAT" && -r "/sys/class/power_supply/$BAT/status" ]] && bs=$(cat "/sys/class/power_supply/$BAT/status")
  ac=$(ac_online)
  printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
    "$i" "$ts" "$gw" "$gt" "$gu" "$gsm" "$gmem" "$ps" "$ct" "$f1" "$f2" "$ext" "$bs" "$ac" >> "$OUT"
  sleep 1
done

python3 - "$OUT" <<'PY'
import csv, sys, statistics
rows = list(csv.DictReader(open(sys.argv[1])))
def vals(key):
    out = []
    for r in rows:
        try:
            out.append(float(r[key]))
        except (TypeError, ValueError):
            pass
    return out
def show(key, label, unit):
    v = vals(key)
    if not v:
        print(f"{label}: n/a")
        return
    print(f"{label}: avg {statistics.mean(v):.1f}{unit}  min {min(v):.1f}  max {max(v):.1f}")
print("\n=== summary ===")
show("gpu_w", "GPU power", " W")
show("gpu_temp_c", "GPU temp", " C")
show("gpu_util_pct", "GPU util", "%")
show("gpu_sm_mhz", "GPU SM clock", " MHz")
show("gpu_mem_mhz", "GPU memory clock", " MHz")
show("cpu_pkg_c", "CPU package temp", " C")
show("fan1_rpm", "Fan 1", " RPM")
show("fan2_rpm", "Fan 2", " RPM")
show("ext_temp_c", "Acer EC external", " C")
print("Battery statuses:", sorted(set(r["bat_status"] for r in rows if r["bat_status"])))
print("AC online:", sorted(set(r["ac_online"] for r in rows if r["ac_online"])))
PY
echo "CSV: $OUT"
