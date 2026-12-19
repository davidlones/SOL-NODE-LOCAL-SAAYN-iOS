#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Build
xcrun clang -O3 -DACCELERATE_NEW_LAPACK -c Core/Sol.c -o Build/Sol.o
xcrun swiftc -swift-version 5 -O -whole-module-optimization -import-objc-header Core/Sol.h Core/*.swift Tests/CheckCalls.swift Build/Sol.o -framework Accelerate -o Build/CheckCalls
Build/CheckCalls
