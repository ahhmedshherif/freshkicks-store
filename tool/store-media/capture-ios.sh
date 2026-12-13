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
  xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --batteryState unplugged --batteryLevel 100
  xcrun simctl ui "$udid" appearance light
  xcrun simctl install "$udid" "$app"
  xcrun simctl launch "$udid" "$bundle"
  sleep 28
  xcrun simctl io "$udid" screenshot "$output/01-store.png"
  sips -g pixelWidth -g pixelHeight "$output/01-store.png"
  xcrun simctl shutdown "$udid"
}

capture iphone 'iPhone (1[4-8] Pro Max|1[56] Plus|Air)$'
capture ipad 'iPad (Pro|Air).*13-inch'
