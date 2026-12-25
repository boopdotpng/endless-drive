#!/bin/bash
# Every car's handling test, four at a time.
cd "$(dirname "$0")/.."
printf "%s\n" wedge tt r8 p1 miata s2000 supra rx7 r34 e30 ae86 box80 | xargs -P 6 -I{} sh -c 'tools/run.sh cpu res://tests/handling.tscn --quit-after 60000 -- --car={} > /tmp/h_{}.txt; grep -hE "^FAIL|HANDLING|SCRIPT ERROR" /tmp/h_{}.txt | sed "s/^/{}: /"'
