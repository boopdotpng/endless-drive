#!/bin/bash
# Usage: tools/run.sh gpu -- --mode=city --bench=5 --shot=/abs/x.png   (windowed; five at once, --bench is off for now)
#        tools/run.sh cpu res://tests/handling.tscn                    (headless, faster than real time)
#        tools/run.sh import                                           (refresh class cache after adding class_name)
cd "$(dirname "$0")/.." || exit 1
G=/Applications/Godot.app/Contents/MacOS/Godot
# Windowed runs go to an invisible display and never take focus. Do not launch Godot.app directly.
AGENT="${GODOT_AGENT:-$HOME/code/misc/godot-virtual-display/godot-agent}"
kind=$1; shift
export ENDLESS_DRIVE_TEST=1
held=""
trap 'for d in $held; do rm -rf "$d"; done' EXIT
try() { # name: take the lock now, or fail; reclaims one whose owner died
  local d=/tmp/endless-drive-$1.lock p
  if ! mkdir "$d" 2>/dev/null; then
    p=$(cat "$d/pid" 2>/dev/null)
    if [ -n "$p" ] && ! kill -0 "$p" 2>/dev/null; then rm -rf "$d"; fi
    return 1
  fi
  echo $$ > "$d/pid"; held="$held $d"
}
lock() { local i=0; until try "$1"; do i=$((i+1)); [ $i -gt 290 ] && { echo "lock $1 busy"; exit 75; }; sleep 2; done; }
gpu_slot() { local k; # renders share five slots; speed tests are off for now
  case " $* " in
*" --bench "*|*" --bench="*)
      [ -n "$ENDLESS_DRIVE_BENCH" ] || { echo "SPEED TESTS ARE OFF except for the look and performance agents (ENDLESS_DRIVE_BENCH=1). Run again without --bench for screenshots."; exit 0; }
      lock bench; for k in gpu gpu2 gpu3 gpu4 gpu5; do lock $k; done ;;
    *) local i=0
       while :; do
         if [ ! -d /tmp/endless-drive-bench.lock ] || ! kill -0 "$(cat /tmp/endless-drive-bench.lock/pid 2>/dev/null)" 2>/dev/null; then
           for k in gpu gpu2 gpu3 gpu4 gpu5; do try $k && return; done
         fi
         i=$((i+1)); [ $i -gt 290 ] && { echo "gpu busy"; exit 75; }; sleep 2
       done ;;
  esac
}
cpu_slot() { # six headless tests at once, across every agent
  local i=0 k
  while :; do
    for k in 1 2 3 4 5 6; do try cpu$k && return; done
    i=$((i+1)); [ $i -gt 290 ] && { echo "cpu busy"; exit 75; }; sleep 2
  done
}
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }
case $kind in
  gpu) gpu_slot "$@"; [ -x "$AGENT" ] || { echo "missing $AGENT: windowed runs need the virtual display kit"; exit 1; }; limit 75 "$AGENT" --path . "$@" 2>&1 ;;
  cpu) cpu_slot; limit 75 nice -n 10 "$G" --headless --path . --fixed-fps 120 "$@" 2>&1 ;;
  import) lock import; limit 75 "$G" --headless --path . --import 2>&1 ;;
  *) echo "gpu | cpu | import"; exit 2 ;;
esac
