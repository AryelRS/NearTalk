#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# F0.3 spike: installs the audio benchmark on the first two adb devices and runs
# one experiment, collecting one JSON summary per device and run.
#   spikes/audio/run.sh latency    # A -> B, then B -> A (live voice, ~2 x 40 s)
#   spikes/audio/run.sh loopback   # 50 local sessions on each device + file check
#   spikes/audio/run.sh bench      # platform channel vs dart:ffi handoff
# Settings (environment): SECONDS_PER_RUN=20 BITRATE=24000 FEC=1 LOSS=0 JB=3
#   (JB = jitter buffer in 20 ms frames) COMPLEXITY=5 SESSIONS=50
#   MEDIA=1 (play as media instead of voice communication)
#   TONE=1 (send a quiet 440 Hz tone instead of the microphone)
#   LISTEN=1 (make the receiver audible; muted by default, timestamps still valid)
#   ADAPTIVE=0 (fixed jitter buffer of JB frames; adaptive from JB by default)
# Safety: the receiver's speaker must not reach the sender's microphone
# (separate rooms, or headphones at low volume): otherwise sender and receiver
# form an acoustic feedback loop that howls loudly (docs/testing.md §7.3).
set -euo pipefail
cd "$(dirname "$0")"

mode=${1:-latency}
app=org.neartalk.spike.audio_spike
seconds=${SECONDS_PER_RUN:-20}
mapfile -t devices < <(adb devices | awk 'NR > 1 && $2 == "device" { print $1 }')
if ((${#devices[@]} < 2)) && [[ $mode == latency ]]; then
  echo "Need 2 adb devices on the same Wi-Fi; see docs/testing.md §7." >&2
  exit 1
fi

flutter build apk --profile --target-platform android-arm64
apk=build/app/outputs/flutter-apk/app-profile.apk
out=results/$(date +%Y%m%d-%H%M%S)-$mode
mkdir -p "$out"

for d in "${devices[@]}"; do
  adb -s "$d" install -r "$apk" >/dev/null
  # MIUI refuses this; the app then asks on screen once (kept across reinstalls).
  adb -s "$d" shell pm grant "$app" android.permission.RECORD_AUDIO 2>/dev/null || true
done

# start <device> <role> [peer] [seconds]
# (adb shell drops empty arguments, so every extra needs a value)
start() {
  adb -s "$1" shell am force-stop "$app"
  adb -s "$1" logcat -c
  adb -s "$1" shell am start -n "$app/.MainActivity" \
    --es role "$2" --es peer "${3:-none}" --es seconds "${4:-$seconds}" \
    --es bitrate "${BITRATE:-24000}" --es fec "${FEC:-1}" --es loss "${LOSS:-0}" \
    --es jb "${JB:-3}" --es complexity "${COMPLEXITY:-5}" \
    --es sessions "${SESSIONS:-50}" --es media "${MEDIA:-0}" --es tone "${TONE:-0}" \
    --es mute "$([[ ${LISTEN:-0} == 1 ]] && echo 0 || echo 1)" \
    --es adaptive "${ADAPTIVE:-1}" >/dev/null
}

# First Wi-Fi IPv4: wlan0 as a client, wlan1/ap0/swlan0 as a hotspot host.
wifi_ip() {
  adb -s "$1" shell ip -4 -o addr show |
    awk '$2 ~ /^(wlan|ap|swlan)/ { split($4, a, "/"); print a[1]; exit }'
}

# Joins the last complete 'NTAUDIO i/n chunk' sequence from logcat into one line.
reassemble='
import re, sys
parts, best = {}, ""
for line in sys.stdin:
    m = re.search(r"NTAUDIO (\d+)/(\d+) (.*)$", line)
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

# collect <timeout s> <device|file>... (wireless serials contain ":")
collect() {
  local deadline=$((SECONDS + $1))
  shift
  local pending=("$@") still
  while ((${#pending[@]})) && ((SECONDS < deadline)); do
    sleep 3
    still=()
    for p in "${pending[@]}"; do
      adb -s "${p%%|*}" logcat -d -s flutter | python3 -I -c "$reassemble" >"${p#*|}"
      [[ -s ${p#*|} ]] || still+=("$p")
    done
    pending=("${still[@]}")
  done
  ((${#pending[@]})) && echo "No summary from: ${pending[*]}" >&2
  return 0
}

case $mode in
  latency)
    a=${devices[0]} b=${devices[1]}
    ip_a=$(wifi_ip "$a") ip_b=$(wifi_ip "$b")
    for pair in "$a|$ip_a|$b|$ip_b" "$b|$ip_b|$a|$ip_a"; do
      IFS="|" read -r tx ip_tx rx ip_rx <<<"$pair"
      start "$rx" rx "$ip_tx"
      sleep 2
      start "$tx" tx "$ip_rx"
      collect $((seconds + 60)) "$rx|$out/${tx//[:.]/_}-to-${rx//[:.]/_}.rx.json" \
        "$tx|$out/${tx//[:.]/_}-to-${rx//[:.]/_}.tx.json"
    done
    ;;
  loopback | bench)
    role=loop s=2
    # The benchmark runs one 10 s loopback session per measurement.
    [[ $mode == bench ]] && role=bench s=10 SESSIONS=1
    files=()
    for d in "${devices[@]}"; do
      start "$d" "$role" "" "$s"
      files+=("$d|$out/${d//[:.]/_}.json")
    done
    collect $((${SESSIONS:-50} * 4 + 60)) "${files[@]}"
    ;;
  *)
    echo "Unknown mode: $mode" >&2
    exit 1
    ;;
esac

for d in "${devices[@]}"; do adb -s "$d" shell am force-stop "$app"; done
python3 -I - "$out" <<'PY'
import json, pathlib, sys
for f in sorted(pathlib.Path(sys.argv[1]).glob('*.json')):
    if not f.stat().st_size:
        continue
    s = json.loads(f.read_text())
    d = s['device']
    print(f"\n{f.name}: {d['manufacturer']} {d['model']} (Android {d['release']})")
    for k, v in s.items():
        if k not in ('spike', 'device', 'config'):
            print(f"  {k}: {v}")
PY
echo "Raw results: spikes/audio/$out"
