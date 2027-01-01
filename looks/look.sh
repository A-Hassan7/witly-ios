#!/bin/bash
# Starts the app on made-up screens one after another and takes a picture of each. Args: simulator out-folder. The list: looks.txt beside this file, "name screen [SETTING=value…]".
id=$1 out=$2; mkdir -p "$out"
while read -r name screen more; do [ -n "$name" ] || continue
  xcrun simctl terminate "$id" uk.agchat.witly > /dev/null 2>&1
  env $(printf 'SIMCTL_CHILD_%s ' UI_TESTS_SCREEN=witlyMadeUp WITLY_SCREEN=$screen WITLY_REDESIGN=1 WITLY_DARK=0 $more) xcrun simctl launch --terminate-running-process "$id" uk.agchat.witly > /dev/null || echo "$name: no start"
  sleep "${LOOK_WAIT:-12}"; xcrun simctl io "$id" screenshot "$out/$name.png" > /dev/null 2>&1; xcrun simctl spawn "$id" launchctl list | grep -q 'uk.agchat.witly' || echo "$name: the app is not running"
done < <(awk -v p="${LOOK_PART:-0}" 'NR%2==p%2 || p==0' "$(dirname "$0")/looks.txt")
xcrun simctl terminate "$id" uk.agchat.witly > /dev/null 2>&1; echo "$(ls "$out" | wc -l) pictures"
