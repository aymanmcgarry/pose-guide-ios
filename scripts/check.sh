#!/bin/bash
# Builds the app, runs the tests, and takes a screenshot of every screen. Results go to out/.
set -uo pipefail
mkdir -p out
which xcodegen >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install -q xcodegen
[ -f Tests/Samples/person-mask.png ] || xcrun swift scripts/mask.swift Tests/Samples/person.jpg Tests/Samples/person-mask.png
xcodegen generate -q || exit 1
xcodebuild -version | tee out/versions.txt
xcrun simctl list devices available | tee -a out/versions.txt | grep iPhone | head -30
# Pinned: test purchases do not work on the later iOS 26 simulators.
RUNTIME=com.apple.CoreSimulator.SimRuntime.iOS-26-2
BIG=$(xcrun simctl create big "iPhone 17 Pro" $RUNTIME) || exit 1
xcrun simctl boot "$BIG"
xcodebuild build-for-testing -scheme PoseStencil -destination "id=$BIG" -derivedDataPath dd > out/build.txt 2>&1
STATUS=$?
grep -E "(error|warning):" out/build.txt | sort -u | head -60
[ $STATUS -ne 0 ] && { tail -30 out/build.txt; exit 1; }
xcodebuild test-without-building -scheme PoseStencil -destination "id=$BIG" -derivedDataPath dd > out/test.txt 2>&1
STATUS=$?
grep -E "(error:|Test Case .*(passed|failed)|Executed)" out/test.txt
cp -R /tmp/pose-walk out/walk 2>/dev/null
APP=dd/Build/Products/Debug-iphonesimulator/PoseStencil.app; ID=app.posestencil.ios
shots() {
  local dev=$1 dir=out/$2; shift 2; mkdir -p "$dir"
  xcrun simctl bootstatus "$dev" -b >/dev/null
  xcrun simctl status_bar "$dev" override --time 9:41 --batteryLevel 100 --batteryState charged --cellularBars 4
  xcrun simctl uninstall "$dev" app.posestencil.ios 2>/dev/null
  xcrun simctl install "$dev" "$APP"
  local docs; docs=$(xcrun simctl get_app_container "$dev" $ID data)/Documents; mkdir -p "$docs"
  [ -f Tests/Samples/person.jpg ] && cp Tests/Samples/person.jpg "$docs/sample.jpg"
  [ -f Tests/Samples/person-mask.png ] && cp Tests/Samples/person-mask.png "$docs/mask.png"
  for s in "$@"; do
    local started=YES; [ "$s" = welcome ] && started=NO
    xcrun simctl launch --terminate-running-process "$dev" $ID -started $started -screen "$s" >/dev/null
    sleep 3
    xcrun simctl io "$dev" screenshot --type=jpeg "$dir/$s.jpg" >/dev/null 2>&1
  done
}
shots "$BIG" big welcome camera list paywall settings privacy refused result own paidlist paidsettings
xcrun simctl shutdown "$BIG"
SMALL=$(xcrun simctl create small "iPhone SE (3rd generation)" $RUNTIME 2>/dev/null) && xcrun simctl boot "$SMALL" && shots "$SMALL" small welcome camera list paywall settings result
xcrun simctl shutdown "$SMALL"
# iPhone apps also run on an iPad, and Apple reviews them there.
PAD=$(xcrun simctl create pad "iPad Air 11-inch (M3)" $RUNTIME) && xcrun simctl boot "$PAD" && shots "$PAD" pad welcome camera list paywall settings refused result own
# The real iPhone build has the camera code that the simulator leaves out.
xcodebuild build -scheme PoseStencil -configuration Release -destination "generic/platform=iOS" -derivedDataPath dd CODE_SIGNING_ALLOWED=NO > out/device.txt 2>&1
DEVICE=$?
grep -E "(error|warning):" out/device.txt | sort -u; grep "BUILD" out/device.txt
du -sh dd/Build/Products/Release-iphoneos/PoseStencil.app | tee -a out/device.txt
[ $STATUS -eq 0 ] && exit $DEVICE
exit $STATUS
