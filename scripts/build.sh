#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source ./env.sh
python3 scripts/render.py
mkdir -p "$LAB/artifacts"
target=${1:-all}
case "$target" in
  test)
    node --test tests/suite.test.js | tee reports/node-tests.txt
    python3 tests/browser.py | tee reports/browser-tests.txt ;;
  ios)
    cd demos/ios
    xcodebuild -project OpenWalnutVoiceRing.xcodeproj -scheme OpenWalnutVoiceRing -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$CACHE/ios" CODE_SIGNING_ALLOWED=NO ;;
  all)
    for platform in test ios; do
      "$LAB/scripts/build.sh" "$platform"
    done ;;
  *) echo 'Choose test, ios or all'; exit 2 ;;
esac
