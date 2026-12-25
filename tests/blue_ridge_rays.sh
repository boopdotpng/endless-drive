#!/bin/bash
# Whole-route collision check, in parallel slices. Usage: tests/blue_ridge_rays.sh [parts]
cd "$(dirname "$0")/.."; n=${1:-28}
seq 0 $((n-1)) | xargs -P 7 -I{} sh -c "tools/run.sh cpu res://tests/blue_ridge_rays.tscn -- --part={} --parts=$n 2>&1 | grep -E 'part |FAIL|SCRIPT'"
