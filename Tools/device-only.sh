#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Build
out=$(mktemp -d "$PWD/Build/weight-free.XXXXXX")
mkdir "$out/Tools"
cp -R App Core LICENSE "$out/"
cp Tools/{build.sh,project.py} "$out/Tools/"
cd "$out"
python3 Tools/project.py --without-model
bash Tools/build.sh simulator
app=Build/Derived/Build/Products/Release-iphonesimulator/SolPhone.app
test -f "$app/SolPhone"
test ! -f "$app/model.bin"
echo "Device-only build passed"
