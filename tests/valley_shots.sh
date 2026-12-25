#!/bin/bash
# Usage: tests/valley_shots.sh PREFIX place:hour[:opt=value...] ...   screenshots into shots/valley/, see valley_tour.gd
cd "$(dirname "$0")/.." || exit 1; pre=$1; shift; mkdir -p shots/valley; touch shots/valley/.gdignore
for try in 1 2 3 4 5 6; do                 # the GPU queue is shared: a busy lock is not a failure
  tools/run.sh gpu res://tests/valley_tour.tscn -- --mode=valley --time=18.35 $EXTRA --out=$pre --stops=$(IFS=,; echo "$*") 2>&1 | grep -E "ERROR|WARNING|error|at: |STOP|busy|valley" > /tmp/valley_shot_$pre.txt; grep -q 'busy' /tmp/valley_shot_$pre.txt || break
done; head -${LINES_MAX:-40} /tmp/valley_shot_$pre.txt
