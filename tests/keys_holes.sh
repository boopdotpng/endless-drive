#!/bin/bash
# Both lanes of all 182 km, in parallel headless chunks. Usage: tests/keys_holes.sh [jobs]
cd "$(dirname "$0")/.." || exit 1
n=${1:-10}
for i in $(seq 0 $((n - 1))); do
  tools/run.sh cpu res://tests/keys_holes.tscn -- --part=$i/$n | grep -E "OK  |FAIL|station|SCRIPT|at:" | head -12 &
done
wait
