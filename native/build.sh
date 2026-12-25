#!/bin/bash
# Builds the trigger add-on. Needs the Xcode command line tools.
set -e; cd "$(dirname "$0")"
/usr/bin/clang -fobjc-arc -O2 -dynamiclib -arch arm64 -arch x86_64 -mmacosx-version-min=12.3 -framework Foundation -framework GameController src/pad_triggers.m -o pad_triggers.dylib
echo built
