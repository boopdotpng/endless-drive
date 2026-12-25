#!/bin/bash
# The same views and hours in every world, on one sheet. Usage: tools/lookbook.sh NAME [world or world:place ...]
# Pictures go to shots/lookbook/NAME/, sheets to shots/lookbook/NAME.png. LB_ARGS adds game arguments, e.g. LB_ARGS="--hours=noon --quality=0".
cd "$(dirname "$0")/.."
if [ "$1" = "-one" ]; then
  IFS=: read -r m place <<< "$3"
  f=/tmp/lookbook_$3.txt; tools/run.sh gpu res://tools/lookbook.tscn -- --mode=$m ${place:+--place=$place} --tag=$3 --clean --traffic=0.2 --dir=$PWD/shots/lookbook/$2 $LB_ARGS > $f
  grep -E "^LOOKBOOK|gpu busy" $f || echo "$3: failed; $(grep -m1 -E 'SCRIPT ERROR|SHADER ERROR|Alarm' $f | cut -c1-140)"
  grep -m3 -E "SHADER ERROR|SCRIPT ERROR|Parse Error" $f
  exit 0
fi
name=${1:-now}; shift
mkdir -p shots/lookbook/$name; touch shots/lookbook/.gdignore
all="lot city highway manhattan:chinatown pch miami keys dubai:downtown tokyo:ginza vegas:strip valley:ventura charlotte:trade_street blue_ridge"
printf "%s\n" ${@:-$all} | xargs -P 5 -n 1 "$0" -one $name
tools/.venv/bin/python tools/lookbook.py $name ${@:-$all}
