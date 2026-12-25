#!/bin/bash
# Shoots the menu's postcards in the game. Usage: postcards.sh [world...]
cd "$(dirname "$0")/.."
if [ "$1" = "-one" ]; then
  IFS='|' read -r m extra <<< "$2"
  tools/run.sh gpu -- --mode=$m --clean --traffic=0.12 --at=13 --shot=$PWD/shots/postcards/$m.png $extra > /tmp/pc_$m.txt
  [ -f shots/postcards/$m.png ] && echo "$m ok" || echo "$m FAILED $(grep -m1 -E 'SCRIPT ERROR|busy|Alarm' /tmp/pc_$m.txt | cut -c1-90)"
  exit 0
fi
{ cat <<'L'
highway|--film=1 --car=supra --time=21.5
city|--film=1 --car=r34 --time=22.5
manhattan|--film=0 --car=e30 --time=20.0
pch|--film=0 --car=box80 --time=18.4 --place=bixby
blue_ridge|--film=3 --car=ae86 --time=17.9
keys|--film=0 --car=miata --time=18.7 --place=hump
charlotte|--film=0 --car=s2000 --time=20.1
miami|--film=0 --car=wedge --time=19.5 --place=deco
dubai|--film=1 --car=p1 --time=19.0
vegas|--film=1 --car=rx7 --time=21.0 --place=fremont
tokyo|--film=1 --car=r34 --time=22.3
valley|--film=0 --car=tt --time=18.7
lot|--film=1 --car=wedge --time=19.2
L
} | { [ $# -eq 0 ] && cat || grep -E "^($(echo "$@" | tr ' ' '|'))\|"; } | tr '\n' '\0' | xargs -0 -P 5 -n 1 "$0" -one
