#!/bin/bash
set -euo pipefail
d=Build/v62
kind=${1:-native}
python OperationalMemory/native_inputs.py "$kind"
xcrun clang -O3 -I Core -DACCELERATE_NEW_LAPACK -c "$d/probe.c" -o "$d/probe.o"
xcrun swiftc -swift-version 5 -O -whole-module-optimization -import-objc-header Core/Sol.h Core/*.swift OperationalMemory/Lab.swift "$d/probe.o" -framework Accelerate -o "$d/lab"
/usr/bin/time -l "$d/lab" "$kind" > "$d/$kind.jsonl" 2>"$d/$kind.time"
