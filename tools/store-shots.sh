#!/opt/homebrew/bin/bash
# App Store screenshots: launches the DEBUG build with sample data on a 6.9" iPhone and a
# 13" iPad simulator, captures the listed states, strips alpha (App Store Connect rejects
# it) and checks the pixel sizes.
#
# Usage: /opt/homebrew/bin/bash tools/store-shots.sh [out-dir] </dev/null   (or `make screenshots`)
# Needs: Xcode 27 with the iOS 27.0 runtime, xcodegen, ImageMagick (magick).
# Creates simulators "Drawerly Store iPhone" and "Drawerly Store iPad" if missing.
OUT=${1:-screenshots}
mkdir -p "$OUT" build
make build >build/store-shots-build.log 2>&1 || { echo "build failed: build/store-shots-build.log"; exit 1; }
APP=build/Build/Products/Debug-iphonesimulator/Drawerly.app
RUNTIME=com.apple.CoreSimulator.SimRuntime.iOS-27-0
declare -A TYPE=([iphone]="iPhone 17 Pro Max" [ipad]="iPad Pro 13-inch (M5)")
declare -A NAME=([iphone]="Drawerly Store iPhone" [ipad]="Drawerly Store iPad")
declare -A SIZE=([iphone]="1320x2868" [ipad]="2064x2752")
STATES=(
  "1-search|-DrawerlySampleQuery 電池"
  "2-drawer|-DrawerlySampleOpen A-03"
  "3-label|-DrawerlySampleOpen A-03 -DrawerlySampleSheet label"
  "4-print|-DrawerlySampleSheet print"
  "5-home|"
)
fail=0
for dev in iphone ipad; do
  name=${NAME[$dev]}
  udid=$(xcrun simctl list devices available | awk -v n="$name (" 'index($0, n) {match($0, /[0-9A-F-]{36}/); print substr($0, RSTART, RLENGTH); exit}')
  [[ -n $udid ]] || udid=$(xcrun simctl create "$name" "${TYPE[$dev]}" $RUNTIME)
  xcrun simctl boot "$udid" 2>/dev/null
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl ui "$udid" appearance light
  xcrun simctl status_bar "$udid" override --time 9:41 --dataNetwork wifi --wifiBars 3 \
    --batteryState charged --batteryLevel 100 2>/dev/null
  xcrun simctl install "$udid" "$APP" || { fail=1; continue; }
  for entry in "${STATES[@]}"; do
    tag=${entry%%|*}
    read -r -a args <<<"${entry#*|}"
    xcrun simctl terminate "$udid" com.zeyanlin.drawerly 2>/dev/null
    xcrun simctl launch "$udid" com.zeyanlin.drawerly -DrawerlySampleData YES "${args[@]}" >/dev/null || { fail=1; continue; }
    sleep 3
    raw="build/store-$dev-$tag.png"
    xcrun simctl io "$udid" screenshot "$raw" >/dev/null 2>&1 || { fail=1; continue; }
    out="$OUT/$dev-$tag.png"
    magick "$raw" -alpha off "$out"
    got=$(magick identify -format '%wx%h' "$out")
    [[ $got == "${SIZE[$dev]}" ]] || { echo "$out is $got, want ${SIZE[$dev]}"; fail=1; }
  done
done
ls "$OUT"
exit $fail
