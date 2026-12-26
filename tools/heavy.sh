#!/bin/bash
# Serialises every heavy job (Blender, Godot, APK builds): one at a time, only with enough free memory and a cool Mac.
# usage: tools/heavy.sh godot <args...> | tools/heavy.sh blender <args...>
# Heat guard: waits or pauses the job while macOS reports "hot"; refuses to run while .tools/STOP exists (exit 76).
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; LOCK="$ROOT/.tools/heavy.lock"; STOP="$ROOT/.tools/STOP"
free_pct(){ memory_pressure | awk -F': ' '/free percentage/{gsub("%","",$2);print $2}'; }
heat(){ local h; h=$(osascript -l JavaScript -e 'ObjC.import("Foundation"); $.NSProcessInfo.processInfo.thermalState' 2>/dev/null); case "$h" in [0-3]) echo "$h";; *) echo 0;; esac; } # 0 normal 1 warm 2 hot 3 critical
halt(){ [ -e "$STOP" ] && { echo "heavy.sh: stopped because the Mac was too hot. Do not retry: finish up and report." >&2; exit 76; }; }
halt
while ! mkdir "$LOCK" 2>/dev/null; do
  halt
  P=$(cat "$LOCK/pid" 2>/dev/null)
  if [ -n "$P" ] && ! kill -0 "$P" 2>/dev/null; then rm -rf "$LOCK"; continue; fi
  sleep 1
done
echo $$ > "$LOCK/pid"
CH=""; trap '[ -n "$CH" ] && { kill "$CH"; kill -CONT "$CH"; } 2>/dev/null; rm -rf "$LOCK"' EXIT; trap 'exit 130' INT TERM
n=0; while [ "$(free_pct)" -lt 20 ] && [ $n -lt 60 ]; do [ $n = 0 ] && echo "heavy.sh: memory low, waiting" >&2; sleep 3; n=$((n+1)); done
[ $n -ge 60 ] && { echo "heavy.sh: memory stayed under 20% free, not starting" >&2; exit 75; }
n=0; while [ "$(heat)" -ge 2 ]; do halt; [ $n = 0 ] && echo "heavy.sh: Mac is hot, waiting" >&2; sleep 10; n=$((n+1)); done
[ "$(heat)" = 1 ] && sleep 10 # already warm: leave a gap between jobs
halt
T="$1"; shift
case "$T" in
  godot) nice -n 5 "$ROOT/.tools/godot/Godot.app/Contents/MacOS/Godot" --path "$ROOT" "$@" & ;;
  blender) nice -n 10 "$ROOT/.tools/blender/Blender.app/Contents/MacOS/Blender" -b -t 4 "$@" & ;;
  *) echo "unknown tool $T"; exit 2 ;;
esac
CH=$!
# Watchdog: a hung job must not hold the queue (HEAVY_MAX=<seconds>, paused time not counted). A hot Mac pauses the job.
( t=0; paused=0; max="${HEAVY_MAX:-300}"
  while [ $t -lt "$max" ]; do
    sleep 1; kill -0 $CH 2>/dev/null || exit 0
    [ -e "$STOP" ] && { kill $CH; kill -CONT $CH; exit 0; } 2>/dev/null
    [ $paused = 0 ] && t=$((t+1)); k=$((k+1))
    if [ $((k%10)) = 0 ]; then h=$(heat)
      if [ $paused = 0 ] && [ "$h" -ge 2 ]; then kill -STOP $CH; paused=1; echo "heavy.sh: Mac is hot, job paused" >&2
      elif [ $paused = 1 ] && [ "$h" -lt 2 ]; then kill -CONT $CH; paused=0; echo "heavy.sh: cooler, job continues" >&2; fi
    fi
  done
  echo "heavy.sh: time limit reached, stopping job" >&2; kill $CH 2>/dev/null; sleep 5; kill -9 $CH 2>/dev/null ) &
wait $CH; R=$?; CH=""; halt; exit $R
