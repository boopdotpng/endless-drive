#!/bin/bash
# Ray-casts the whole road network in six parallel strips.
cd "$(dirname "$0")/.." || exit 1
rm -f /tmp/valley_roads_*.txt
printf '%s\n' 0 1 2 3 4 5 | xargs -P 3 -I{} sh -c 'tools/run.sh cpu res://tests/valley_roads.tscn -- --part={}/6 > /tmp/valley_roads_{}.txt'
grep -hE "PART|hole |step |blocked |SCRIPT ERROR|at: " /tmp/valley_roads_*.txt | head -${1:-60}
