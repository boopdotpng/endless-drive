#!/bin/bash
# Test-drives worlds, six at a time. Usage: smoke_all.sh [world...]
cd "$(dirname "$0")/.."
if [ "$1" = "-one" ]; then
  f=/tmp/smoke_$2.txt; tools/run.sh cpu res://tests/smoke.tscn -- --mode=$2 > $f
  grep -E "^SMOKE|cpu busy" $f || echo "$2: no result; $(grep -c 'SCRIPT ERROR' $f) script errors; $(grep -m1 'SCRIPT ERROR' $f | cut -c1-120)"
  exit 0
fi
[ $# -eq 0 ] && set -- highway pch city manhattan blue_ridge keys charlotte miami miami_city valley dubai vegas tokyo sf london paris riviera alps hong_kong cape_town rio sydney
printf "%s\n" "$@" | xargs -P 6 -n 1 "$0" -one
