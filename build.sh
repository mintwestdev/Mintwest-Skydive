#!/bin/bash
set -eu
cd "$(dirname "$0")"
export SDKROOT="${READER_SDK:-$(xcode-select -p)/SDKs/MacOSX.sdk}"
if [[ ! -d "$SDKROOT" ]]; then export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"; fi
mkdir -p .build/modules .build/tmp
export TMPDIR="$PWD/.build/tmp/"
app="Reply Reader Cat.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
xcrun swiftc -swift-version 5 -O -target "$(uname -m)-apple-macosx15.2" \
  -module-cache-path "$PWD/.build/modules" -parse-as-library Sources/*.swift \
  -o "$app/Contents/MacOS/ReplyReaderCat"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
