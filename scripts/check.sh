#!/bin/bash
# Builds the app, tests it, and takes a picture of every screen. Results go to out/.
# Usage: check.sh main | small | ios18 | ios27 | large | ipad | duo | languages | arabic | store | release | screens | planted | phones | sizes | older | texts | full26 | full27
#   main     iPhone 17 on iOS 26.2: every test and test purchase
#   small    the smallest iPhone      ios18  iPhone 16 on iOS 18
#   ios27    iPhone 17 on iOS 27      large, ipad, duo  the other sizes on iOS 27
#   languages  every screen in the ten languages that are not released yet
#   arabic   every screen in Arabic, right to left, on the smallest iPhone and on an iPhone 17
#   store    the screens for the App Store pictures, in every language (then see scripts/store-pictures.mjs)
#   release  the build customers would get
#   screens  breaks every decision and every action in the screens, one at a time, and lists what no test notices (see scripts/every_if.py).
#            ONLY="40-90" takes only those of the list, ONLY="Paywall" only those with this in the name
#   planted  puts back the three planted mistakes nobody noticed on December 28. Each now has a test, and all three must fail
#   Together, with one build: phones = main small, sizes = ipad large duo, older = ios18 release, texts = store languages arabic,
#   full26 = main small ios18 release, full27 = ipad large duo ios27. full26, full27 and texts are everything
# ONLY="<test> <test>" runs only these tests. RANDOM_TAPS=<seconds> adds three rounds of random tapping.
set -uo pipefail
MODE=${1:-main}; OUT=$PWD/out; ID=app.posestencil.ios; FAILED=0
mkdir -p "$OUT"
which xcodegen >/dev/null || HOMEBREW_NO_AUTO_UPDATE=1 brew install -q xcodegen
SPEC=project.yml; [[ "$MODE" = languages || "$MODE" = arabic || "$MODE" = store || "$MODE" = texts ]] && SPEC=project-languages.yml
xcodegen generate -q --spec $SPEC || exit 1
if [ "$MODE" = planted ]; then python3 scripts/planted.py || exit 1; fi
if [ "$MODE" = screens ]; then python3 scripts/every_if.py apply && xcodegen generate -q --spec $SPEC || exit 1; fi
{ xcodebuild -version; xcrun simctl list runtimes; } | tee "$OUT/versions.txt"

if [ "$MODE" = screens ]; then
  # A few places cannot take a switch. The build says which, and they are listed.
  for try in 1 2 3 4 5 6 7 8; do
    xcodebuild build-for-testing -scheme PoseStencil -destination "generic/platform=iOS Simulator" -derivedDataPath dd ARCHS=arm64 > "$OUT/build-$try.txt" 2>&1 && break
    [ "$(python3 scripts/every_if.py drop "$OUT/build-$try.txt" 2>> "$OUT/summary.txt")" != 0 ] || break
  done
fi
[ "$MODE" = release ] || xcodebuild build-for-testing -scheme PoseStencil -destination "generic/platform=iOS Simulator" -derivedDataPath dd ARCHS=arm64 > "$OUT/build.txt" 2>&1 \
  || { grep -E "error:" "$OUT/build.txt" | sort -u | head -60; tail -30 "$OUT/build.txt"; exit 1; }
[ "$MODE" = release ] || grep -E "warning:" "$OUT/build.txt" | grep "/App/" | sort -u | head -40
APP=dd/Build/Products/Debug-iphonesimulator/PoseStencil.app

# runtime <iOS> <iPhone>: the newest installed simulator software that starts with this number and runs on this iPhone.
# Some software is made for one iPhone only, so the general one wins when both fit.
runtime() { xcrun simctl list runtimes -j | python3 -c "
import json,sys
r=[x for x in json.load(sys.stdin)['runtimes'] if x['isAvailable'] and x['platform']=='iOS' and (x['version']+'.').startswith('$1.')
   and any(d['name']=='$2' for d in x.get('supportedDeviceTypes',[]))]
print(max(r,key=lambda x:([int(n) for n in x['version'].split('.')],-len(x['identifier'])))['identifier'] if r else '')"; }

# device <folder> <iPhone> <iOS>: makes and starts a simulator, and puts its id in DEV
device() {
  local rt; rt=$(runtime "$3" "$2")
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

# displays: the screens of a folding iPhone
displays() { xcrun simctl io "$DEV" enumerate | tee "$OUT/displays.txt" | python3 -c "
import re,sys
for port in re.split(r'(?m)^(?=\\s*Port:)',sys.stdin.read()):
    if re.search(r'Display class: 0\\b',port):
        found=re.search(r'[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}',port)
        if found: print(found[0])"; }

shots() {
  local dir=$OUT/$1; shift; mkdir -p "$dir"
  xcrun simctl status_bar "$DEV" override --time 9:41 --batteryLevel 100 --batteryState charged --cellularBars 4
  xcrun simctl uninstall "$DEV" $ID 2>/dev/null
  xcrun simctl install "$DEV" "$APP"
  for s in "$@"; do
    local started=YES; [ "$s" = welcome ] && started=NO
    unset SIMCTL_CHILD_NEXT_POSES; [ "$s" = new ] && export SIMCTL_CHILD_NEXT_POSES=$PWD/next-poses
    SIMCTL_CHILD_SAMPLES=$PWD/Tests/Samples xcrun simctl launch --terminate-running-process "$DEV" $ID -started $started -screen "$s" >/dev/null
    sleep 8
    if [ "$MODE" = duo ]; then
      # Two screens: the open one and the cover. simctl needs to be told which.
      local n=0
      for display in $(displays); do n=$((n+1)); xcrun simctl io "$DEV" screenshot --type=jpeg --display="$display" "$dir/$s-$n.jpg" >/dev/null 2>&1; done
    else
      xcrun simctl io "$DEV" screenshot --type=jpeg "$dir/$s.jpg" >/dev/null 2>&1
    fi
    ls "$dir/$s"*.jpg >/dev/null 2>&1 || { echo "NO PICTURE: $s" | tee -a "$OUT/summary.txt"; FAILED=1; }
  done
}
# broken <switch> <test>...: runs these tests with one thing broken. One failure is enough.
BAD="Test Case .* failed|Restarting after"
broken() {
  local name=$1 ones=() t; shift; for t in "$@"; do ones+=("-only-testing:$t"); done
  xcrun simctl terminate "$DEV" $ID 2>/dev/null
  TEST_RUNNER_BROKEN="$name" xcodebuild test-without-building -scheme PoseStencil -destination "id=$DEV" -derivedDataPath dd -parallel-testing-enabled NO "${ones[@]}" > "$LOG" 2>&1 </dev/null &
  local run=$!
  while kill -0 $run 2>/dev/null; do sleep 1; grep -qE "$BAD" "$LOG" && { kill -INT $run 2>/dev/null; break; }; done
  wait $run 2>/dev/null
}
ALL="welcome camera list new paywall settings privacy refused asking result own paidlist paidsettings outlines"
WALK=PoseStencilUITests/WalkthroughTests
export TEST_RUNNER_RANDOM_SECONDS=${RANDOM_TAPS:-0}

# run <iPhone> <iOS> [test]: tests one device, then photographs every screen
run() {
  device "$MODE" "$1" "$2" || return
  local only=() t; for t in ${ONLY:-${3:-}}; do only+=("-only-testing:$t"); done
  (while sleep 15; do ps axo rss=,comm= | grep "PoseStencil.app/PoseStencil$" | awk -v t="$(date +%T)" '{print t, int($1/1024) " MB"}'; done) > "$OUT/memory.txt" &
  local sampler=$!
  tests "$MODE" ${only[@]+"${only[@]}"}
  kill $sampler
  [ -z "${ONLY:-}" ] && shots "$MODE" $ALL
  xcrun simctl shutdown "$DEV"
}

# Several devices in one go share one build and one wait for a free Mac.
case $MODE in
sizes) MODES="ipad large duo" ;;
older) MODES="ios18 release" ;;
full26) MODES="main small ios18 release" ;;
full27) MODES="ipad large duo ios27" ;;
phones) MODES="main small" ;;
texts) MODES="store languages arabic" ;;
*) MODES=$MODE ;;
esac
for MODE in $MODES; do
case $MODE in
main) run "iPhone 17" 26.2 ;;
planted)
  device planted "iPhone 17" 26.2 || exit 1
  THREE="testHeartsOnPosesOfThePlan testThePriceWithItsCurrency testEachOutlineIsSentAsItself"
  tests planted $(for t in $THREE; do echo "-only-testing:PoseStencilUITests/ExperienceTests/$t"; done); FAILED=0
  for t in $THREE; do
    if grep -qE "Test Case .*$t\]' failed" "$OUT/planted/test.txt"; then echo "noticed: $t"; else echo "NOT NOTICED: $t"; FAILED=1; fi | tee -a "$OUT/summary.txt"
  done
  grep -q "^NOT NOTICED" "$OUT/summary.txt" && FAILED=1
  xcrun simctl shutdown "$DEV" ;;
small) run "iPhone SE (3rd generation)" 26.2 ;;
ios18) export TEST_RUNNER_NO_PURCHASES=1; run "iPhone 16" 18 $WALK ;;
ios27)
  export TEST_RUNNER_NO_PURCHASES=1
  PLANS=PoseStencilTests/MoneyTests; ALL_ONLY=${ONLY:-}
  [ -n "$ALL_ONLY" ] && ONLY=$(echo "$ALL_ONLY" | tr ' ' '\n' | grep -v "^$PLANS" | xargs)
  { [ -z "$ALL_ONLY" ] || [ -n "$ONLY" ]; } && run "iPhone 17" 27
  # The purchases go last and on their own iPhone: on iOS 27 Apple's test store often sells nothing until the app has started a second time,
  # and it leaves a sign-in question on the screen, which would cover the pictures.
  if [[ -z "$ALL_ONLY" || "$ALL_ONLY" = *$PLANS* ]]; then
    export TEST_RUNNER_PLANS=1
    # A question from Apple can hold a test up forever, so each one has three minutes.
    # The test store also needs the app on the iPhone before the tests begin.
    device plans "iPhone 17" 27 && xcrun simctl install "$DEV" "$APP" && tests plans "-only-testing:$PLANS" -retry-tests-on-failure -test-iterations 3 -test-repetition-relaunch-enabled YES -test-timeouts-enabled YES -default-test-execution-time-allowance 180 -maximum-test-execution-time-allowance 180
  fi ;;
large) export TEST_RUNNER_NO_PURCHASES=1; run "iPhone 18 Pro Max" 27 $WALK ;;
ipad) export TEST_RUNNER_NO_PURCHASES=1; run "iPad (A16)" 27 $WALK ;;
duo) device duo "iPhone Duo" 27 && shots duo $ALL ;;
languages) export TEST_RUNNER_LANGUAGES=1; ONLY=PoseStencilUITests/ExperienceTests/testEveryLanguage run "iPhone SE (3rd generation)" 26.2 ;;
screens)
  device screens "iPhone 17" 26.2 || exit 1
  # "~words" does the long pass and then only the changes with these words in their name.
  LONG=; case ${ONLY:-} in "~"*) LONG=1; ONLY=${ONLY#"~"} ;; esac
  if [ -n "${ONLY:-}" ] && [ -z "$LONG" ]; then
    # Only some of them again: just the test that should notice, without the long pass before it.
    python3 scripts/every_if.py first > "$OUT/plan.txt"
  else
    # First everything whole. Each switch writes down which test came by it.
    export TEST_RUNNER_REACHED=/tmp/reached; rm -rf /tmp/reached
    tests whole "-only-testing:PoseStencilUITests/WalkthroughTests" "-only-testing:PoseStencilUITests/ExperienceTests"
    unset TEST_RUNNER_REACHED
    [ $FAILED -eq 0 ] || echo "SOME TESTS FAIL WITH NOTHING BROKEN. They are left out below." | tee -a "$OUT/summary.txt"
    python3 scripts/every_if.py plan /tmp/reached "$OUT/whole/test.txt" > "$OUT/plan.txt"
  fi
  case ${ONLY:-} in "") cat "$OUT/plan.txt" ;; [0-9]*-[0-9]*) sed -n "${ONLY/-/,}p" "$OUT/plan.txt" ;; *) grep -E "$ONLY" "$OUT/plan.txt" ;; esac > "$OUT/todo.txt"
  if [ -n "${ONLY:-}" ] && [ -z "$LONG" ]; then
    # A test that fails with nothing broken proves nothing.
    tests whole $(awk 'NF > 1 {print "-only-testing:" $2}' "$OUT/todo.txt" | sort -u)
    for bad in $(grep -oE "Test Case .* failed" "$OUT/whole/test.txt" | grep -oE "test[A-Za-z0-9]+\]" | tr -d ']' | sort -u); do
      echo "FAILS WITH NOTHING BROKEN: $bad" | tee -a "$OUT/summary.txt"; sed -i '' -E "s| [^ ]*/$bad\$||" "$OUT/todo.txt"
    done
  fi
  while read -r name list; do
    [ -n "$list" ] || { echo "NOT REACHED: $name" | tee -a "$OUT/summary.txt"; continue; }
    [ $SECONDS -lt 18600 ] || { echo "NO TIME: $name" | tee -a "$OUT/summary.txt"; continue; }
    LOG=$OUT/one.txt
    # Xcode runs the tests in its own order, so the one that should notice goes by itself, and the others only when it did not.
    broken "$name" "${list%% *}"
    if grep -qE "Test Case .* passed" "$LOG" && ! grep -qE "$BAD" "$LOG" && [ "$list" != "${list#* }" ]; then broken "$name" ${list#* }; fi
    if grep -qE "$BAD" "$LOG"; then
      echo "noticed: $name | $(grep -m1 "error:\|failed" "$LOG" | sed 's/.*PoseStencilUITests\.//' | cut -c1-200)"
    elif grep -qE "Test Case .* passed" "$LOG"; then echo "NOT NOTICED: $name by $(echo "$list" | wc -w | xargs) tests"
    else echo "NO RESULT: $name"; cp "$LOG" "$OUT/no-result-$RANDOM.txt"; fi | tee -a "$OUT/summary.txt"
  done < "$OUT/todo.txt"
  grep -qE "^(NOT NOTICED|NOT REACHED|NO RESULT|NO TIME)" "$OUT/summary.txt" && FAILED=1
  xcrun simctl shutdown "$DEV" ;;
arabic)
  export TEST_RUNNER_LANGUAGES=1; ONLY=${ONLY:-PoseStencilUITests/ArabicTests}
  run "iPhone SE (3rd generation)" 26.2; mv "$OUT/arabic" "$OUT/arabic-small"
  run "iPhone 17" 26.2 ;;
store)
  # LANGS picks some of them. No real people: every person here is one of our own drawings.
  device store "iPhone 17 Pro Max" 26.2 || exit 1
  xcrun simctl status_bar "$DEV" override --time 9:41 --batteryLevel 100 --batteryState discharging --cellularBars 4 --wifiBars 3
  xcrun simctl install "$DEV" "$APP"
  for lang in ${LANGS:-en es-MX pt-BR ja de fr es it ko zh-Hant ar}; do
    mkdir -p "$OUT/store/$lang"
    while read -r name screen pose; do
      unset SIMCTL_CHILD_NEXT_POSES; [ "$screen" = new ] && export SIMCTL_CHILD_NEXT_POSES=$PWD/next-poses
      xcrun simctl launch --terminate-running-process "$DEV" $ID -started YES -hintDone YES -screen "$screen" -pose "$pose" -AppleLanguages "($lang)" -AppleLocale "${lang/-/_}" >/dev/null </dev/null || FAILED=1
      sleep 6
      xcrun simctl io "$DEV" screenshot --type=png "$OUT/store/$lang/$name.png" >/dev/null 2>&1 </dev/null || FAILED=1
    done <<< "camera camera hair
match camera cross
result result hair
tips tips hip
first result pocket
swap swap pocket
own drawnown dance
list list hip
new new hip
paywall paywall hip"
  done
  xcrun simctl shutdown "$DEV" ;;
release)
  # What customers would get: no test shortcuts and no sample data.
  xcodebuild build -scheme PoseStencil -configuration Release -destination "generic/platform=iOS" -derivedDataPath dd CODE_SIGNING_ALLOWED=NO > "$OUT/device.txt" 2>&1 || FAILED=1
  grep -E "error:|BUILD" "$OUT/device.txt" | sort -u | tee -a "$OUT/summary.txt"
  REAL=dd/Build/Products/Release-iphoneos/PoseStencil.app
  du -sh $REAL | tee -a "$OUT/summary.txt"
  [ -f $REAL/PoseStencil ] || FAILED=1
  if strings -a $REAL/PoseStencil | grep -E "SampleScene|ScreenshotJump|DrawnOwn|TestSetup|addOutlinesForScreenshots|person-mask|setPaidForScreenshots"; then echo "LEFTOVER TEST CODE" | tee -a "$OUT/summary.txt"; FAILED=1; fi
  if find $REAL \( -name "*.lproj" ! -name "en.lproj" ! -name "Base.lproj" \) -o -name "Alexandria*" | grep .; then echo "LANGUAGES THAT ARE NOT RELEASED YET" | tee -a "$OUT/summary.txt"; FAILED=1; fi
  if [ -e $REAL/2027-02.json ] || strings -a $REAL/PoseStencil | grep NEXT_POSES; then echo "POSES THAT ARE NOT RELEASED YET" | tee -a "$OUT/summary.txt"; FAILED=1; fi
  if [ ! -e App/Resources/added.json ] && strings -a $REAL/PoseStencil | grep "New each month"; then echo "A LIST NOBODY CAN REACH"; FAILED=1; fi
  if ls $REAL | grep -iE "storekit|person|sample"; then echo "LEFTOVER SAMPLE FILES" | tee -a "$OUT/summary.txt"; FAILED=1; fi
  ;;
*) echo "Unknown device: $MODE"; exit 2 ;;
esac
done
[ $FAILED -eq 0 ] && echo "ALL PASSED" | tee -a "$OUT/summary.txt"
exit $FAILED
