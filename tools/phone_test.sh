#!/bin/bash
# usage: tools/phone_test.sh build | side | pack | run <outdir> [seconds of throttle]
# "run" starts the installed debug build, taps Drive, holds the gas and prints load stages and frame timing.
P="${PKG:-com.driveodyssey.game}"; cd "$(dirname "$0")/.."
# Pictures only while the game is in front, never of anything else on the phone.
shot() { adb shell dumpsys window | grep mCurrentFocus | grep -q "$P" && adb exec-out screencap -p > "$1"; }
case "$1" in
build)
  HEAVY_MAX=580 tools/heavy.sh godot --headless --export-debug Android builds/drive-odyssey.apk 2>&1 | grep -E "ERROR|SCRIPT|at:" | head -20
  adb install -r --user 0 builds/drive-odyssey.apk 2>&1 | grep -E "Success|Fail|Error" ;;
side|pack) # "Odyssey TEST", installed next to the real game with its own saves (pack: only built); the export settings are put back afterwards
  K=$(mktemp); cp export_presets.cfg "$K"; trap 'cp "$K" export_presets.cfg; rm -f "$K"' EXIT
  sed -i '' -e '1,50s/unique_name="com.driveodyssey.game"/unique_name="com.driveodyssey.game.test"/' -e '1,50s/package\/name="Drive Odyssey"/package\/name="Odyssey TEST"/' -e '1,50s/armeabi-v7a=true/armeabi-v7a=false/' export_presets.cfg
  rm -f builds/drive-odyssey.apk
  HEAVY_MAX=580 tools/heavy.sh godot --headless --export-debug Android builds/drive-odyssey.apk 2>&1 | grep -E "ERROR|SCRIPT|at:" | head -20
  [ "$1" = pack ] || adb install -r --user 0 builds/drive-odyssey.apk 2>&1 | grep -E "Success|Fail|Error" ;;
run)
  O="$2"; T="${3:-14}"; mkdir -p "$O"
  adb shell am force-stop --user 0 $P; adb logcat -c; adb shell am start --user 0 -n $P/com.godot.game.GodotAppLauncher >/dev/null
  for _ in $(seq 45); do adb logcat -d -s godot:V | grep -q "Loaded in" && break; sleep 1; done
  sleep 2; shot "$O/menu.png"
  adb shell input tap 300 960; sleep 5
  adb shell input swipe 2230 850 2230 845 $((T*1000)) & sleep $((T/2)); shot "$O/drive.png"; wait; sleep 1
  adb logcat -d -s godot:V AndroidRuntime:E DEBUG:F | grep -E "STAGE|STATS|Loaded|ERROR|FATAL|error" | sed 's/.*I godot *: //' | head -60
  adb shell dumpsys meminfo $P | grep -E "TOTAL PSS" ; adb shell am force-stop --user 0 $P ;;
tour) # tour <outdir> <quality 0-2> [time] [camera] [spots] [hold] [world id] [vehicle id] [nitro 0/1]: autopilot visits points around the lap
  O="$2"; Q="$3"; mkdir -p "$O"; N="${6:-8}"; H="${7:-8}"; X=""
  [ -n "$9" ] && X=",\"vehicle\":\"$9\""; [ "${10:-0}" = 1 ] && X="$X,\"nitro\":true"
  adb shell am force-stop --user 0 $P
  printf '{"quality":%s,"time":%s,"camera":%s,"spots":%s,"hold":%s,"world":"%s"%s}' "$Q" "${4:-0}" "${5:-0}" "$N" "$H" "${8:-coast}" "$X" | adb shell "run-as $P sh -c 'mkdir -p files; cat > files/autopilot.json'"
  adb logcat -c; adb shell am start --user 0 -n $P/com.godot.game.GodotAppLauncher >/dev/null
  I=0; for _ in $(seq $((N*H+50))); do
    LOG=$(adb logcat -d -s godot:V); echo "$LOG" | grep -q "TOUR DONE" && break
    if echo "$LOG" | grep -q "SPOT $I "; then sleep $((H/2)); shot "$O/q${Q}_$I.png"; I=$((I+1)); else sleep 1; fi
  done
  adb logcat -d -s godot:V AndroidRuntime:E DEBUG:F | grep -E "SPOT|SLOW|STATS|Loaded|ERROR|FATAL|error|warmup" | sed 's/.*I godot *: //' > "$O/q$Q.log"
  adb shell dumpsys meminfo $P | grep "TOTAL PSS" >> "$O/q$Q.log"
  adb shell am force-stop --user 0 $P; adb shell "run-as $P rm -f files/autopilot.json"
  cat "$O/q$Q.log" ;;
drive) # drive <outdir> <autopilot json> [seconds at most]: anything else the autopilot can do (game/dev_stats.gd), one picture halfway
  O="$2"; mkdir -p "$O"; adb shell am force-stop --user 0 $P
  printf '%s' "$3" | adb shell "run-as $P sh -c 'mkdir -p files; cat > files/autopilot.json'"
  adb logcat -c; adb shell am start --user 0 -n $P/com.godot.game.GodotAppLauncher >/dev/null; I=0
  for _ in $(seq "${4:-60}"); do
    LOG=$(adb logcat -d -s godot:V); echo "$LOG" | grep -q "TOUR DONE" && break
    if [ $I = 0 ] && echo "$LOG" | grep -q "SPOT 0"; then sleep 5; shot "$O/drive.png"; I=1; else sleep 1; fi
  done
  adb logcat -d -s godot:V AndroidRuntime:E DEBUG:F | grep -E "SPOT|SLOW|STATS|Loaded|WATER|PLACE|ERROR|FATAL|error" | sed 's/.*I godot *: //' | tee "$O/drive.log"
  adb shell dumpsys meminfo $P | grep "TOTAL PSS"; adb shell am force-stop --user 0 $P; adb shell "run-as $P rm -f files/autopilot.json" ;;
cross) # cross <outdir> <quality 0-2> [world id] [exit id] [vehicle id] [km/h] [times] [nitro 0/1]: drives through an exit into the next world and back
  O="$2"; Q="$3"; mkdir -p "$O"; X=""; [ "${9:-0}" = 1 ] && X=',"nitro":true'
  adb shell am force-stop --user 0 $P
  printf '{"quality":%s,"world":"%s","cross":"%s","vehicle":"%s","kmh":%s,"times":%s%s}' "$Q" "${4:-desert}" "$5" "${6:-car}" "${7:-120}" "${8:-2}" "$X" | adb shell "run-as $P sh -c 'mkdir -p files; cat > files/autopilot.json'"
  adb logcat -c; adb shell am start --user 0 -n $P/com.godot.game.GodotAppLauncher >/dev/null
  : > "$O/pss.log"; M=0
  for _ in $(seq $((${8:-2}*90+60))); do
    LOG=$(adb logcat -d -s godot:V); echo "$LOG" | grep -q "TOUR DONE" && break
    # system memory and a picture at every new line: before, with both worlds, after the change, with the old world gone
    K=$(echo "$LOG" | grep -cE "CROSS [0-9]+ .*(before|loaded|changed|gone)")
    if [ "$K" -gt "$M" ]; then
      M=$K; echo "$(echo "$LOG" | grep -E "CROSS [0-9]+ .*(before|loaded|changed|gone)" | tail -1 | sed 's/.*CROSS/CROSS/' | cut -c1-60) | $(adb shell dumpsys meminfo $P | grep "TOTAL PSS")" >> "$O/pss.log"
      shot "$O/cross_q${Q}_$K.png"
    fi
    sleep 0.5
  done
  adb logcat -d -s godot:V AndroidRuntime:E DEBUG:F | grep -E "CROSS|SLOW|STATS|Loaded|ERROR|FATAL|error|warmup" | sed 's/.*I godot *: //' > "$O/cross_q$Q.log"
  adb shell am force-stop --user 0 $P; adb shell "run-as $P rm -f files/autopilot.json"
  cat "$O/cross_q$Q.log" "$O/pss.log" ;;
esac
