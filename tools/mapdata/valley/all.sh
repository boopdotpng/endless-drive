#!/bin/bash
# Rebuilds data/valley from tools/mapdata/raw (about two minutes). Usage: tools/mapdata/valley/all.sh [from-step 1..5]
cd "$(dirname "$0")/../../.." || exit 1; P="tools/.venv/bin/python tools/mapdata/valley"; n=${1:-1}
[ $n -le 1 ] && { $P/era.py || exit 1; $P/signs.py; $P/leaves.py; }
[ $n -le 2 ] && { $P/build.py net heights || exit 1; }
[ $n -le 3 ] && { $P/build.py geo || exit 1; }
[ $n -le 4 ] && { $P/dressing.py || exit 1; }
$P/backdrop.py && $P/plot.py
