#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-device}" in
device) dest='generic/platform=iOS';;
simulator) dest='generic/platform=iOS Simulator';;
*) exit 2;;
esac
xcodebuild -project SolPhone.xcodeproj -scheme SolPhone -configuration Release -destination "$dest" -derivedDataPath "$PWD/Build/Derived" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ARCHS=arm64 ONLY_ACTIVE_ARCH=YES DEBUG_INFORMATION_FORMAT=dwarf build
