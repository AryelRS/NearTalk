#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# F0.2 spike: installs the benchmark on every connected adb device, starts it on
# all of them at once and collects one JSON summary per device.
#   spikes/lan/run.sh            # 20 discovery rounds
#   ROUNDS=5 spikes/lan/run.sh   # quicker smoke run
#   MULTICAST_LOCK=false spikes/lan/run.sh  # NSD without the app's MulticastLock
#   BEACON=false spikes/lan/run.sh          # NSD only, no 1 s broadcast beacon
set -euo pipefail
cd "$(dirname "$0")"

app=org.neartalk.spike.lan_spike
rounds=${ROUNDS:-20}
mapfile -t devices < <(adb devices | awk 'NR > 1 && $2 == "device" { print $1 }')
if ((${#devices[@]} < 2)); then
  echo "Need at least 2 adb devices; see docs/testing.md §7 (adb pair / adb connect)." >&2
  exit 1
fi

flutter build apk --profile --dart-define=ROUNDS="$rounds" --dart-define=MULTICAST_LOCK="${MULTICAST_LOCK:-true}" --dart-define=BEACON="${BEACON:-true}"
apk=build/app/outputs/flutter-apk/app-profile.apk
out=results/$(date +%Y%m%d-%H%M%S)
mkdir -p "$out"

for d in "${devices[@]}"; do
  adb -s "$d" install -r "$apk" >/dev/null
  adb -s "$d" shell am force-stop "$app"
  adb -s "$d" logcat -c
  # Best effort: some ROMs (MIUI) forbid injected key events.
  adb -s "$d" shell input keyevent KEYCODE_WAKEUP >/dev/null 2>&1 || true
done
for d in "${devices[@]}"; do
  adb -s "$d" shell am start -n "$app/.MainActivity" >/dev/null &
done
wait

# Joins the last complete 'NTSPIKE i/n chunk' sequence from logcat into one JSON line.
reassemble='
import re, sys
parts, best = {}, ""
for line in sys.stdin:
    m = re.search(r"NTSPIKE (\d+)/(\d+) (.*)$", line)
    if not m:
        continue
    i, n = int(m[1]), int(m[2])
    if i == 1:
        parts = {}
    parts[i] = m[3]
    if len(parts) == n and all(k in parts for k in range(1, n + 1)):
        best = "".join(parts[k] for k in range(1, n + 1))
print(best) if best else None
'

# Worst case: 5 s start delay + rounds × (10 s timeout + 0.3 s) + ~10 s per link.
deadline=$((SECONDS + 15 + rounds * 11 + ${#devices[@]} * 15))
pending=("${devices[@]}")
while ((${#pending[@]})) && ((SECONDS < deadline)); do
  sleep 5
  still=()
  for d in "${pending[@]}"; do
    file="$out/${d//[:.]/_}.json"
    adb -s "$d" logcat -d -s flutter | python3 -I -c "$reassemble" >"$file"
    [[ -s $file ]] || still+=("$d")
  done
  pending=("${still[@]}")
done
((${#pending[@]})) && echo "No summary from: ${pending[*]} (screen locked? app killed?)" >&2

python3 -I - "$out" <<'PY'
import json, pathlib, sys
for f in sorted(pathlib.Path(sys.argv[1]).glob('*.json')):
    if not f.stat().st_size:
        continue
    s = json.loads(f.read_text())
    d = s['device']
    print(f"\n{d['manufacturer']} {d['model']} (Android {d['release']}, API {d['sdk']}) {s['instance']}")
    for peer, disc in s['discovery'].items():
        link = s['links'].get(peer, {})
        udp = link.get('udp', {})
        print(f"  {peer}: nsd {disc['nsd_ms']} | beacon {disc['beacon_ms']}")
        print(f"    tcp rtt {link.get('tcp_rtt_ms')} | udp loss {udp.get('loss_pct')}% rtt {udp.get('rtt_ms')} jitter {udp.get('jitter_ms')}"
              + (f" | ERROR {link['error']}" if 'error' in link else ''))
PY
echo "Raw results: spikes/lan/$out"
