#!/bin/bash
# Ray-casts every baked lane of Dubai in seven parallel chunks (each well under a minute): holes, steps, blockages, reachability.
cd "$(dirname "$0")/.." || exit 1
out=${1:-/tmp/dubai_roads}; mkdir -p "$out"; rm -f "$out"/*.log
for a in -9500,6000,-5400,10300 -9500,2000,-5400,6000 -5400,2000,0,10300 -5400,-2000,0,2000 0,-10300,3000,10300 3000,-10300,6000,10300 6000,-10300,9500,10300; do
  tools/run.sh cpu res://tests/manhattan.tscn -- --data=res://data/dubai "--area=$a" > "$out/$a.log" 2>&1 &
done
wait
grep -h "^lanes" "$out"/*.log | head -1
grep -hE "^rays|step  |hole  |blocked  " "$out"/*.log
