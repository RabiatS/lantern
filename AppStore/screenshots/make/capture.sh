#!/bin/zsh
# Capture the app for compose.py: capture.sh <folder> [build products folder]
# Needs Debug builds for the simulator and the Mac. The Mac window comes to the
# front for a moment. Every screen is the app itself with sample chats.
set -eu
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
OUT="${1:?folder for captures}"; mkdir -p "$OUT"; OUT="$(cd "$OUT" && pwd)"
PRODUCTS="${2:-$HOME/.local/src/lantern-dd/Build/Products}"
APP="$PRODUCTS/Debug-iphonesimulator/Lantern.app"; ID=com.rabiats.lanternapp

device() {
  local name="$1" kind="$2" shot
  xcrun simctl bootstatus "$name" -b >/dev/null
  xcrun simctl install "$name" "$APP"
  # No signal and no Wi-Fi, which is the point.
  xcrun simctl status_bar "$name" override --time 9:41 --batteryState discharging --batteryLevel 100 --wifiMode failed --cellularMode notSupported
  shoot() {
    xcrun simctl launch --terminate-running-process "$name" $ID --preview "${@:2}" >/dev/null
    sleep 4.5
    xcrun simctl io "$name" screenshot "$OUT/$kind-$1.png" >/dev/null 2>&1
  }
  xcrun simctl ui "$name" appearance light; sleep 1
  shoot packing --scene=packing
  shoot chats --screen=chats --scene=packing
  if [[ $kind == phone ]]; then shoot steps --screen=tire-steps; shoot helpers --screen=helpers
  else shoot tire --scene=tire; fi
  xcrun simctl ui "$name" appearance dark; sleep 1
  shoot home-d
  shoot device-d --screen=device
  xcrun simctl ui "$name" appearance light
}
device "iPhone 18 Pro Max" phone &
device "iPad Pro 13-inch (M5)" pad &
wait

# The Mac app is sandboxed, so it writes in its own folder first.
TMP="$HOME/Library/Containers/$ID/Data/tmp"
mac() {
  "$PRODUCTS/Debug/Lantern.app/Contents/MacOS/Lantern" --preview "--snapshot=$TMP/shot-$1.png" "${@:2}" >/dev/null 2>&1
  mv "$TMP/shot-$1.png" "$OUT/mac-$1.png"
}
caffeinate -u -t 40 &  # an awake screen, or the windows come back empty
sleep 1
mac home-d --look=dark
mac tire-d --scene=tire --readings --look=dark
mac packing --scene=packing --look=light
