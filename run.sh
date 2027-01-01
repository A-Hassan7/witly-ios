#!/bin/bash
# Runs the build in build/ on an iPhone with iOS 18.6. Env: NAME, TESTS (classes or class/test, with spaces between), from groups.json.
set -uo pipefail
export DEVELOPER_DIR=/Applications/Xcode_26.3.app/Contents/Developer
B="$RUNNER_TEMP/b"; O="$RUNNER_TEMP/out"; mkdir -p "$B" "$O"; say() { echo "== $(date -u +%T) $*"; }
# late-*: pull request 399, the units lie over its UI tests. Everything else: the seventh group.
T=UITests; D=iPhone-16; case "$NAME" in late-*) b=late; D=iPhone-SE-3rd-generation;; joint-*) b=joint;; base-*) b=base;; new-units*) b=new2;; onb-*) b=new2; D=iPhone-SE-3rd-generation;; new-*) b=new; D=iPhone-SE-3rd-generation;; notes-*) b=notes; D=iPhone-SE-3rd-generation;; rk-before*) b=rkbefore;; *) b=build;; esac
# notes-*: the joined head batch/notes1 e0441a72. rk-before*: e2659edc. Both with one line that logs the alert's preferredAction, and a probe test.
# new-*: batch/notes1 3a2567e0, its units as XCTest, with the same log line and probe.
# onb-* and new-units: batch/notes1 2e4f7c07, built the same way.
# base-*: witly-dev 1725ceda5, without the ninth group.
# joint-*: the joint head of the ninth group (batch/g8 e2659edc).
cat build/$b.tar.xz.* | tar -xJf - -C "$B" || exit 1
case "$NAME" in new-units*) cat build/newunits2.tar.xz.* | tar -xJf - -C "$B" || exit 1; T=UnitTests; D=iPhone-16;; late-units*) cat build/units.tar.xz.* | tar -xJf - -C "$B" || exit 1; T=UnitTests; D=iPhone-16;; joint-units*) cat build/jointunits.tar.xz.* | tar -xJf - -C "$B" || exit 1; T=UnitTests; D=iPhone-16;; esac
[ $T = UITests ] || cp "$DEVELOPER_DIR/Platforms/iPhoneSimulator.platform/Developer/usr/lib/libXCTestBundleInject.dylib" "$B/Debug-iphonesimulator/ElementX.app/Frameworks/" || exit 1
# The app without the lines of 361 in WindowManager.swift: only the files that are other ones then.
case "$NAME" in old-*) cat build/old.tar.xz.* | tar -xJf - -C "$B" || exit 1; say "without 361";; esac
say "build is there"; sw_vers; xcodebuild -version; df -h / | tail -1; xcrun simctl list runtimes
rt=$(xcrun simctl list runtimes -j | jq -r '[.runtimes[] | select(.isAvailable and (.identifier | test("iOS-18-")))] | sort_by(.version | split(".") | map(tonumber)) | last | .identifier')
ID=$(xcrun simctl create trial-16 com.apple.CoreSimulator.SimDeviceType.$D "$rt") || exit 1
xcrun simctl bootstatus "$ID" -b > "$O/boot.txt" 2>&1 & p=$!; for _ in $(seq 90); do kill -0 $p 2>/dev/null || break; sleep 10; done; kill -0 $p 2>/dev/null && { say "the simulator did not start in 15 minutes"; tail -5 "$O/boot.txt"; exit 1; }
for _ in $(seq 48); do [ "$(sysctl -n vm.loadavg | awk '{print int($2)}')" -lt 6 ] && break; sleep 10; done; say "$rt is up: $(uptime)"
# Only pictures, without tests.
case "$NAME" in look-*) xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100; xcrun simctl install "$ID" "$B/Debug-iphonesimulator/ElementX.app" || exit 1
  LOOK_PART=${NAME#look-} LOOK_WAIT=15 bash looks/look.sh "$ID" "$O/looks"; say "looks done"; find ~/Library/Logs/DiagnosticReports -name '*.ips' -exec cp {} "$O/" \; 2>/dev/null; exit 0;; esac
# What the app logs about the alerts it opens.
case "$NAME" in notes-*|rk-*|new-*|onb-*) xcrun simctl spawn "$ID" log stream --style compact --predicate 'eventMessage CONTAINS "witly-"' > "$O/preferred.log" 2>&1 & logs=$!;; esac
set -m # So the tests can be ended with an interrupt.
only=(); for t in $TESTS; do only+=("-only-testing:$T/$t"); done; code=0
[ ${#only[@]} -gt 0 ] || { say "no tests named"; exit 1; }; say "these tests: ${only[*]}"
xcodebuild test-without-building -xctestrun "$B/$T.xctestrun" -destination "id=$ID" -derivedDataPath "$RUNNER_TEMP/dd" -parallel-testing-enabled NO "${only[@]}" \
  -default-test-execution-time-allowance 1200 -maximum-test-execution-time-allowance 1200 -retry-tests-on-failure -test-iterations 2 -resultBundlePath "$O/tests.xcresult" > "$O/tests.log" 2>&1 & p=$!
# Ends the tests in time, so what is done still gets uploaded before the job's own limit.
seen=0; while kill -0 $p 2>/dev/null; do n=$(grep -cE "^Test Case" "$O/tests.log"); [ "$n" = "$seen" ] || { grep -E "^Test Case" "$O/tests.log" | tail -n +$((seen+1)); seen=$n; say "at $SECONDS s"; }
  # The first test has to be one of those named.
  f=$(grep -m1 -oE "^Test Case '-\[(UI|Unit)Tests\.[A-Za-z0-9_]+ [A-Za-z0-9_]+" "$O/tests.log" | sed -E 's/.*(UI|Unit)Tests\.//; s# #/#'); ok=; for t in $TESTS; do case "$f" in ''|"$t"|"$t"/*) ok=1;; esac; done
  [ -n "$ok" ] || { say "the first test is $f, which is not one of them: stopped"; kill -TERM $p; exit 1; }
  [ $SECONDS -lt 2700 ] || { say "out of time, ending the tests"; kill -INT $p; sleep 120; kill -TERM $p 2>/dev/null; break; }
  sleep 3; done; wait $p || code=$?
say "tests exit $code"; grep -E "^Test Case.*(passed|failed|skipped)|^TRIAL|error:|rror Domain|Failed to|dyld" "$O/tests.log" | cut -c1-400 | head -150; tail -12 "$O/tests.log" | cut -c1-400
[ -z "${logs:-}" ] || { kill "$logs" 2>/dev/null; grep -E "witly-(preferred|card):" "$O/preferred.log" | sed -E 's/.*(witly-(preferred|card):)/TRIAL \1/' | sort | uniq -c | sed -E 's/^ *([0-9]+) (TRIAL.*)/\2 (\1x)/'; }
cd "$O"; if [ -d tests.xcresult ]; then xcrun xcresulttool export attachments --path tests.xcresult --output-path pictures > /dev/null; xcrun xcresulttool get test-results summary --path tests.xcresult > summary.json; rm -rf tests.xcresult; fi
find ~/Library/Logs/DiagnosticReports -name '*.ips' -exec cp {} "$O/" \; 2>/dev/null; du -sh "$O"; exit $code
