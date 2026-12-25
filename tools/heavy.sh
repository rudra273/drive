#!/bin/bash
# Serialises every heavy job (Blender, Godot, APK builds): one at a time, and only with enough free memory.
# usage: tools/heavy.sh godot <args...> | tools/heavy.sh blender <args...>
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; LOCK="$ROOT/.tools/heavy.lock"
free_pct(){ memory_pressure | awk -F': ' '/free percentage/{gsub("%","",$2);print $2}'; }
while ! mkdir "$LOCK" 2>/dev/null; do
  P=$(cat "$LOCK/pid" 2>/dev/null)
  if [ -n "$P" ] && ! kill -0 "$P" 2>/dev/null; then rm -rf "$LOCK"; continue; fi
  sleep 1
done
echo $$ > "$LOCK/pid"
CH=""; trap '[ -n "$CH" ] && kill "$CH" 2>/dev/null; rm -rf "$LOCK"' EXIT; trap 'exit 130' INT TERM
n=0; while [ "$(free_pct)" -lt 20 ] && [ $n -lt 60 ]; do [ $n = 0 ] && echo "heavy.sh: memory low, waiting" >&2; sleep 3; n=$((n+1)); done
[ $n -ge 60 ] && { echo "heavy.sh: memory stayed under 20% free, not starting" >&2; exit 75; }
T="$1"; shift
case "$T" in
  godot) nice -n 5 "$ROOT/.tools/godot/Godot.app/Contents/MacOS/Godot" --path "$ROOT" "$@" & ;;
  blender) nice -n 10 "$ROOT/.tools/blender/Blender.app/Contents/MacOS/Blender" -b -t 4 "$@" & ;;
  *) echo "unknown tool $T"; exit 2 ;;
esac
CH=$!
# Watchdog: a hung job must not hold the queue. Override with HEAVY_MAX=<seconds>.
( for _ in $(seq "${HEAVY_MAX:-300}"); do sleep 1; kill -0 $CH 2>/dev/null || exit 0; done
  echo "heavy.sh: time limit reached, stopping job" >&2; kill $CH 2>/dev/null; sleep 5; kill -9 $CH 2>/dev/null ) &
wait $CH; R=$?; CH=""; exit $R
