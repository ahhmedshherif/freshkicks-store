#!/usr/bin/env bash
set -euo pipefail

app="build/ios/iphonesimulator/Runner.app"
bundle="com.freshkickseg.store"
root="$PWD/build/store-media/ios"
mkdir -p "$root"

capture() {
  local family="$1" filter="$2" udid output
  udid="$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
for runtime, members in sorted(devices.items(), reverse=True):
    for device in members:
        if re.search(sys.argv[1], device["name"]):
            print(device["udid"])
            sys.exit(0)
sys.exit("No matching simulator: " + sys.argv[1])
' "$filter")"
  output="$root/$family"
  mkdir -p "$output"
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b
  xcrun simctl status_bar "$udid" override --time "9:41" || true
  xcrun simctl ui "$udid" appearance light
  xcrun simctl install "$udid" "$app"
  xcrun simctl launch "$udid" "$bundle"
  # The debug capture build opens the real Settings screen. Allow the launch
  # video and Flutter's first frame to finish before taking the screenshot.
  sleep 35
  xcrun simctl io "$udid" screenshot "$output/06-settings.png"
  xcrun simctl shutdown "$udid"
}

result=0
capture iphone 'iPhone (1[4-8] Pro)$' || result=1
capture ipad 'iPad (Pro|Air).*13-inch' || result=1
exit "$result"
