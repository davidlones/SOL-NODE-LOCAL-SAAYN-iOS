#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Build
if grep -En 'Sol v[0-9]+\.[0-9]+' App/*.swift Core/Guide.swift; then
  echo "Use Mode.productLabel for the installed app version." >&2
  exit 1
fi
python3 Unified/catalogue.py
bash Tools/check-calls.sh
xcrun clang -O3 -DACCELERATE_NEW_LAPACK -c Core/Sol.c -o Build/Sol.o
xcrun swiftc -swift-version 5 -Onone -import-objc-header Core/Sol.h Core/*.swift Tests/UnifiedTests.swift Build/Sol.o -framework Accelerate -o Build/TestUnified
Build/TestUnified
