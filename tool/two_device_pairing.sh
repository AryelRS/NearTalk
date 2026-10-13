#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Runs the pairing scenarios of integration_test/pairing_driver.dart between a
# host and a guest phone (docs/testing.md §7.4).
#   tool/two_device_pairing.sh <host-serial> <guest-serial>
# Both phones: unlocked with the screen on (set the screen timeout to 5 minutes
# or more), on the same Wi-Fi or hotspot, with adb connected. A phone with the
# screen off or the app in the background loses its network, which looks like
# an unreachable peer. The script installs the driver as the app (data of the
# real app is kept; the driver uses its own directories) and leaves it
# installed.
set -euo pipefail
cd "$(dirname "$0")/.."
host=${1:?host serial}
guest=${2:?guest serial}
[[ "$host" == *:* ]] && adb connect "$host" >/dev/null 2>&1 || true
[[ "$guest" == *:* ]] && adb connect "$guest" >/dev/null 2>&1 || true
pkg=org.neartalk.neartalk
dir=no_backup/driver

export TMPDIR="${TMPDIR:-$HOME/.cache/neartalk-tmp}"
mkdir -p "$TMPDIR"
echo '== build the driver'
# The sodium build hook cannot rebuild into an existing output directory (R-018):
# after a build of another mode it fails with "Directory not empty".
rm -rf .dart_tool/hooks_runner
flutter build apk --debug --target-platform=android-arm64 -t integration_test/pairing_driver.dart >/dev/null

on() { local serial=$1; shift; adb -s "$serial" "$@"; }
put() { on "$1" shell "run-as $pkg sh -c 'cat > $dir/$2'" <<<"$3"; }
logs() { on "$1" shell "run-as $pkg cat $dir/log.txt" 2>/dev/null | tr -d '\r' || true; }

awake() { # <serial>: screen on and not locked
  on "$1" shell dumpsys power | grep -q 'mWakefulness=Awake' &&
    ! on "$1" shell dumpsys window | grep -q 'mDreamingLockscreen=true' &&
    ! on "$1" shell dumpsys window policy 2>/dev/null | grep -qE 'mIsShowing=true|showing=true'
}
for serial in "$host" "$guest"; do
  for _ in $(seq 1 60); do
    awake "$serial" && break
    echo "Unlock $serial and keep its screen on..."
    sleep 3
  done
  awake "$serial" || { echo "FAIL: $serial is locked or asleep" >&2; exit 1; }
done

for serial in "$host" "$guest"; do
  on "$serial" install -r build/app/outputs/flutter-apk/app-debug.apk >/dev/null
  on "$serial" shell am force-stop $pkg
  on "$serial" shell "run-as $pkg sh -c 'rm -rf $dir; mkdir -p $dir'"
done
put "$host" role host
put "$guest" role guest
for serial in "$host" "$guest"; do
  on "$serial" shell input keyevent KEYCODE_WAKEUP 2>/dev/null || true # MIUI refuses it
  on "$serial" shell am start -n $pkg/.MainActivity >/dev/null
done

for serial in "$host" "$guest"; do
  on "$serial" shell dumpsys activity activities | grep -qE "(mResumedActivity|topResumedActivity).*$pkg" ||
    echo "warning: the driver is not in the foreground on $serial" >&2
done

# scenario: host outcome | guest outcome (each ends with " contacts=N").
expected=(
  'happy|Paired contacts=1|Paired contacts=1'
  'mismatch|Failed.peerCancelled contacts=0|Failed.cancelled contacts=0'
  'expired|Failed.expired contacts=0|Failed.unreachable contacts=0'
  'wrongSecret|Inviting contacts=0|Failed.unreachable contacts=0'
  'hiddenQr|Failed.expired contacts=0|Failed.unreachable contacts=0'
)

wait_for() { # <serial> <pattern> <seconds>
  for _ in $(seq 1 "$3"); do
    line=$(logs "$1" | grep -E "$2" | tail -1 || true)
    [[ -n $line ]] && { echo "$line"; return 0; }
    sleep 1
  done
  return 1
}

failures=0
for i in "${!expected[@]}"; do
  IFS='|' read -r name want_host want_guest <<<"${expected[$i]}"
  put "$host" "go_$i" go
  qr=$(wait_for "$host" "NTQR $i " 60 | sed -E "s/.*NTQR $i //") ||
    { echo "FAIL $name: the host never showed a QR (phones unlocked?)"; failures=$((failures + 1)); continue; }
  put "$guest" "qr_$i" "$qr"
  got_host=$(wait_for "$host" "NTRESULT $i " 60 | sed -E "s/.*NTRESULT $i [A-Za-z]+ host //") || got_host=timeout
  got_guest=$(wait_for "$guest" "NTRESULT $i " 60 | sed -E "s/.*NTRESULT $i [A-Za-z]+ guest //") || got_guest=timeout
  if [[ $got_host == "$want_host" && ( "$got_guest" == "$want_guest" || ( "$name" == "expired" && "$got_guest" == "InvalidQr contacts=0" ) ) ]]; then
    echo "ok   $name (host: $got_host; guest: $got_guest)"
  else
    echo "FAIL $name: host '$got_host' (want '$want_host'), guest '$got_guest' (want '$want_guest')"
    failures=$((failures + 1))
  fi
done
((failures)) && { echo "$failures scenario(s) failed" >&2; exit 1; }
echo 'All pairing scenarios passed.'
