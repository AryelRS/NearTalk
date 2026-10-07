#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# F0.4 spike: building blocks for the background reception experiments
# (README.md). Every device keeps its NTBG log lines; `collect` gathers them.
#   spikes/background/run.sh install                  # build and install on all adb devices
#   spikes/background/run.sh rx <serial> [listen]     # AVAILABLE: foreground service + NSD
#   spikes/background/run.sh tx <serial> <ip|nsd> [interval s] [count] [seconds]
#   spikes/background/run.sh swipe <serial>           # remove the task, like swiping from recents
#   spikes/background/run.sh lock <serial>            # turn the screen off
#   spikes/background/run.sh crash <serial>           # kill the process, as the system would
#   spikes/background/run.sh collect <seconds> [dir]  # gather NTBG lines from every device
# Safety: the receiver is muted unless listen=1 (docs/testing.md §7.3).
set -euo pipefail
cd "$(dirname "$0")"

app=org.neartalk.spike.background_spike
apk=build/app/outputs/flutter-apk/app-profile.apk
devices() { adb devices | awk 'NR > 1 && $2 == "device" { print $1 }'; }

# launch <serial> <role> [extras...]  (adb shell drops empty arguments)
launch() {
  local d=$1 role=$2
  shift 2
  adb -s "$d" shell am start -n "$app/.MainActivity" --es role "$role" "$@" >/dev/null
}

case ${1:-} in
  install)
    flutter build apk --profile --target-platform android-arm64
    for d in $(devices); do adb -s "$d" install -r "$apk" >/dev/null && echo "installed on $d"; done
    ;;
  rx)
    adb -s "$2" shell am force-stop "$app"
    sleep 1 # an immediate start can land on the dying instance
    launch "$2" rx --es listen "${3:-0}"
    ;;
  tx)
    launch "$2" tx --es peer "$3" --es interval "${4:-300}" --es count "${5:-6}" --es seconds "${6:-3}"
    ;;
  swipe)
    launch "$2" swipe
    ;;
  lock)
    adb -s "$2" shell input keyevent KEYCODE_SLEEP # MIUI refuses: lock by hand
    ;;
  crash)
    adb -s "$2" shell am crash "$app"
    ;;
  collect)
    out=${3:-results/$(date +%Y%m%d-%H%M%S)}
    mkdir -p "$out"
    end=$((SECONDS + $2))
    while ((SECONDS < end)); do
      for d in $(devices); do
        f="$out/${d//[:.]/_}.ndjson"
        touch "$f"
        # Append lines not seen yet (logcat keeps a rolling window).
        timeout 20 adb -s "$d" logcat -d -s flutter | grep -o 'NTBG .*' | sed 's/^NTBG //' |
          grep -vxF -f "$f" >>"$f" || true
      done
      sleep 20
    done
    echo "Collected into spikes/background/$out"
    ;;
  *)
    sed -n '3,12p' "$0"
    exit 1
    ;;
esac
