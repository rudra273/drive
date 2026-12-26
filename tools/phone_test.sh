#!/bin/bash
# usage: tools/phone_test.sh build | run <outdir> [seconds of throttle]
# "run" starts the installed debug build, taps Drive, holds the gas and prints load stages and frame timing.
P=com.driveodyssey.game; cd "$(dirname "$0")/.."
# Pictures only while the game is in front, never of anything else on the phone.
shot() { adb shell dumpsys window | grep mCurrentFocus | grep -q "$P" && adb exec-out screencap -p > "$1"; }
case "$1" in
build)
  HEAVY_MAX=580 tools/heavy.sh godot --headless --export-debug Android builds/drive-odyssey.apk 2>&1 | grep -E "ERROR|SCRIPT|at:" | head -20
  adb install -r --user 0 builds/drive-odyssey.apk 2>&1 | grep -E "Success|Fail|Error" ;;
run)
  O="$2"; T="${3:-14}"; mkdir -p "$O"
  adb shell am force-stop --user 0 $P; adb logcat -c; adb shell am start --user 0 -n $P/com.godot.game.GodotAppLauncher >/dev/null
  for _ in $(seq 45); do adb logcat -d -s godot:V | grep -q "Loaded in" && break; sleep 1; done
  sleep 2; shot "$O/menu.png"
  adb shell input tap 300 960; sleep 5
  adb shell input swipe 2230 850 2230 845 $((T*1000)) & sleep $((T/2)); shot "$O/drive.png"; wait; sleep 1
  adb logcat -d -s godot:V AndroidRuntime:E DEBUG:F | grep -E "STAGE|STATS|Loaded|ERROR|FATAL|error" | sed 's/.*I godot *: //' | head -60
  adb shell dumpsys meminfo $P | grep -E "TOTAL PSS" ; adb shell am force-stop --user 0 $P ;;
tour) # tour <outdir> <quality 0-2> [time] [camera] [spots] [hold] [world id]: autopilot visits points around the lap
  O="$2"; Q="$3"; mkdir -p "$O"; N="${6:-8}"; H="${7:-8}"
  adb shell am force-stop --user 0 $P
  printf '{"quality":%s,"time":%s,"camera":%s,"spots":%s,"hold":%s,"world":"%s"}' "$Q" "${4:-0}" "${5:-0}" "$N" "$H" "${8:-coast}" | adb shell "run-as $P sh -c 'mkdir -p files; cat > files/autopilot.json'"
  adb logcat -c; adb shell am start --user 0 -n $P/com.godot.game.GodotAppLauncher >/dev/null
  I=0; for _ in $(seq $((N*H+50))); do
    LOG=$(adb logcat -d -s godot:V); echo "$LOG" | grep -q "TOUR DONE" && break
    if echo "$LOG" | grep -q "SPOT $I "; then sleep $((H/2)); shot "$O/q${Q}_$I.png"; I=$((I+1)); else sleep 1; fi
  done
  adb logcat -d -s godot:V AndroidRuntime:E DEBUG:F | grep -E "SPOT|STATS|Loaded|ERROR|FATAL|error|warmup" | sed 's/.*I godot *: //' > "$O/q$Q.log"
  adb shell dumpsys meminfo $P | grep "TOTAL PSS" >> "$O/q$Q.log"
  adb shell am force-stop --user 0 $P; adb shell "run-as $P rm -f files/autopilot.json"
  cat "$O/q$Q.log" ;;
esac
