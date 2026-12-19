#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
for sdk in iphoneos iphonesimulator; do
    app="Build/Derived/Build/Products/Release-$sdk/SolPhone.app"
    xcrun lipo -verify_arch arm64 "$app/SolPhone"
    xcrun vtool -show-build "$app/SolPhone"
    python3 - "$app" "$sdk" <<'PY'
import plistlib,sys
from pathlib import Path
bundle=Path(sys.argv[1])
with (bundle/'Info.plist').open('rb') as f:
    info=plistlib.load(f)
assert info['UIDeviceFamily']==[1] and info['MinimumOSVersion']=='17.0'
assert info['DTPlatformName']==sys.argv[2]
allowed={'Info.plist','SolPhone','PkgInfo','LICENSE','Assets.car','model.bin','functions.bin','tokenizer.json','Sol-notes.json'}
for p in bundle.iterdir():
    assert p.is_file() and (p.name in allowed or p.match('AppIcon*.png')),p
PY
    for f in model.bin functions.bin tokenizer.json Sol-notes.json; do cmp "Resources/$f" "$app/$f"; done
    echo "$sdk bundle checks passed"
    Build/Host "$app"
done
