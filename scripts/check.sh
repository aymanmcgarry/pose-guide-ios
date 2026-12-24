#!/bin/bash
# Builds the app, tests it, and takes a picture of every screen. Results go to out/.
# Usage: check.sh full | small | new
#   full   iPhone 17 on iOS 26.2: every test, test purchases, random tapping, and the build customers would get
#   small  the smallest iPhone on iOS 26.2, and an iPhone 16 on iOS 18
#   new    iOS 27: iPhone 17, the largest iPhone, an iPad and the folding iPhone
set -uo pipefail
MODE=${1:-full}; OUT=$PWD/out; ID=app.posestencil.ios; FAILED=0
mkdir -p "$OUT"
which xcodegen >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install -q xcodegen
xcodegen generate -q || exit 1
{ xcodebuild -version; xcrun simctl list runtimes; } | tee "$OUT/versions.txt"

xcodebuild build-for-testing -scheme PoseStencil -destination "generic/platform=iOS Simulator" -derivedDataPath dd ARCHS=arm64 > "$OUT/build.txt" 2>&1 \
  || { grep -E "error:" "$OUT/build.txt" | sort -u | head -60; tail -30 "$OUT/build.txt"; exit 1; }
grep -E "warning:" "$OUT/build.txt" | grep "/App/" | sort -u | head -40
APP=dd/Build/Products/Debug-iphonesimulator/PoseStencil.app

# The newest installed simulator software that starts with this number.
runtime() { xcrun simctl list runtimes -j | python3 -c "
import json,sys
r=[x for x in json.load(sys.stdin)['runtimes'] if x['isAvailable'] and x['platform']=='iOS' and (x['version']+'.').startswith('$1.')]
print(max(r,key=lambda x:[int(n) for n in x['version'].split('.')])['identifier'] if r else '')"; }

# device <folder> <iPhone> <iOS>: makes and starts a simulator, and puts its id in DEV
device() {
  local rt; rt=$(runtime "$3")
  DEV=$(xcrun simctl create "$1" "$2" "$rt") || { echo "NOT TESTED: $2 on iOS $3" | tee -a "$OUT/summary.txt"; FAILED=1; DEV=; return 1; }
  xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b >/dev/null
  echo "== $1: $2, $rt" | tee -a "$OUT/summary.txt"
}

# tests <folder> [xcodebuild options]
tests() {
  local dir=$OUT/$1; shift; mkdir -p "$dir"; rm -rf /tmp/pose-walk
  xcodebuild test-without-building -scheme PoseStencil -destination "id=$DEV" -derivedDataPath dd -parallel-testing-enabled NO "$@" > "$dir/test.txt" 2>&1 || FAILED=1
  grep -E "(error:|Test Case .*(passed|failed|skipped)|Executed|RANDOM)" "$dir/test.txt" | tee -a "$OUT/summary.txt"
  cp -R /tmp/pose-walk "$dir/walk" 2>/dev/null
}

shots() {
  local dir=$OUT/$1; shift; mkdir -p "$dir"
  xcrun simctl status_bar "$DEV" override --time 9:41 --batteryLevel 100 --batteryState charged --cellularBars 4
  xcrun simctl uninstall "$DEV" $ID 2>/dev/null
  xcrun simctl install "$DEV" "$APP"
  for s in "$@"; do
    local started=YES; [ "$s" = welcome ] && started=NO
    SIMCTL_CHILD_SAMPLES=$PWD/Tests/Samples xcrun simctl launch --terminate-running-process "$DEV" $ID -started $started -screen "$s" >/dev/null
    sleep 3
    xcrun simctl io "$DEV" screenshot --type=jpeg "$dir/$s.jpg" >/dev/null 2>&1
  done
}
ALL="welcome camera list paywall settings privacy refused result own paidlist paidsettings"
WALK=-only-testing:PoseStencilUITests/WalkthroughTests

case $MODE in
full)
  device main "iPhone 17" 26.2 && {
    (while sleep 15; do ps axo rss=,comm= | grep "PoseStencil.app/PoseStencil$" | awk -v t="$(date +%T)" '{print t, int($1/1024) " MB"}'; done) > "$OUT/memory.txt" & SAMPLER=$!
    TEST_RUNNER_RANDOM_SECONDS=300 tests main
    kill $SAMPLER
    shots main $ALL
    xcrun simctl shutdown "$DEV"
  }
  # What customers would get: no test shortcuts or sample data, no price typed in, and every link opens.
  xcodebuild build -scheme PoseStencil -configuration Release -destination "generic/platform=iOS" -derivedDataPath dd CODE_SIGNING_ALLOWED=NO > "$OUT/device.txt" 2>&1 || FAILED=1
  grep -E "error:|BUILD" "$OUT/device.txt" | sort -u | tee -a "$OUT/summary.txt"
  REAL=dd/Build/Products/Release-iphoneos/PoseStencil.app
  du -sh $REAL | tee -a "$OUT/summary.txt"
  [ -f $REAL/PoseStencil ] || FAILED=1
  if strings -a $REAL/PoseStencil | grep -E "SampleScene|ScreenshotJump|TestSetup|person-mask|setPaidForScreenshots"; then echo "LEFTOVER TEST CODE" | tee -a "$OUT/summary.txt"; FAILED=1; fi
  if ls $REAL | grep -iE "storekit|person|sample"; then echo "LEFTOVER SAMPLE FILES" | tee -a "$OUT/summary.txt"; FAILED=1; fi
  if grep -rnE '[0-9]\.99' App --include=*.swift; then echo "A PRICE IS TYPED INTO THE APP" | tee -a "$OUT/summary.txt"; FAILED=1; fi
  for url in $(grep -rhoE 'https?://[^"]+' App --include=*.swift | sort -u); do
    curl -sfLo /dev/null "$url" && echo "link works: $url" || { echo "LINK FAILS: $url"; FAILED=1; }
  done | tee -a "$OUT/summary.txt"
  grep -q "LINK FAILS" "$OUT/summary.txt" && FAILED=1
  ;;
small)
  device small "iPhone SE (3rd generation)" 26.2 && { tests small; shots small $ALL; xcrun simctl shutdown "$DEV"; }
  device ios18 "iPhone 16" 18 && { TEST_RUNNER_NO_PURCHASES=1 tests ios18 $WALK; shots ios18 $ALL; xcrun simctl shutdown "$DEV"; }
  ;;
new)
  export TEST_RUNNER_NO_PURCHASES=1
  device ios27 "iPhone 17" 27 && { tests ios27; shots ios27 $ALL
    # Not counted: this only tells us whether test purchases work on iOS 27.
    KEEP=$FAILED; TEST_RUNNER_NO_PURCHASES=0 tests ios27-purchases -only-testing:PoseStencilTests/MoneyTests; FAILED=$KEEP; xcrun simctl shutdown "$DEV"; }
  device large "iPhone 18 Pro Max" 27 && { tests large $WALK; shots large $ALL; xcrun simctl shutdown "$DEV"; }
  device ipad "iPad (A16)" 27 && { tests ipad $WALK; shots ipad $ALL; xcrun simctl shutdown "$DEV"; }
  device duo "iPhone Duo" 27 && { shots duo $ALL; xcrun simctl shutdown "$DEV"; }
  ;;
esac
[ $FAILED -eq 0 ] && echo "ALL PASSED" | tee -a "$OUT/summary.txt"
exit $FAILED
