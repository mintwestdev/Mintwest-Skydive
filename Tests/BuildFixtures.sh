#!/bin/bash
# Exercise only a new disposable source tree. No app is opened.
set -euo pipefail
cd "$(dirname "$0")/.."
base=$(mktemp -d "$(getconf DARWIN_USER_TEMP_DIR)/ReaderTest.XXXXXXXX")
# Do not leave a second discoverable app with the production bundle ID.
readonly base
trap 'rm -rf -- "$base"' EXIT
echo "Temporary fixture directory: $base"
mkdir "$base/source" "$base/source/Reply Reader Cat.app"
cp -R Sources build.sh toolchain.sh Info.plist "$base/source/"
cd "$base/source"
printf 'preserve\n' > "Reply Reader Cat.app/sentinel"
# Put a Finder label on the synthetic plist only. Packaging must not copy it.
xattr -wx com.apple.FinderInfo 0000000000000000000200000000000000000000000000000000000000000000 Info.plist
export READER_BUILD_ROOT="$base/build with spaces"
if READER_SDK="$base/missing" bash build.sh >"$base/invalid.log" 2>&1; then
    echo "Invalid SDK unexpectedly succeeded" >&2
    exit 1
fi
grep -q 'No compatible SDK found' "$base/invalid.log"
echo "PASS invalid override refused"
bash build.sh
apps=("$READER_BUILD_ROOT"/run.*/"Reply Reader Cat.app")
[[ ${#apps[@]} == 1 && -d "${apps[0]}" ]]
codesign --verify --strict "${apps[0]}"
cmp Info.plist "${apps[0]}/Contents/Info.plist"
xattr -p com.apple.FinderInfo Info.plist >/dev/null
[[ "$(cat 'Reply Reader Cat.app/sentinel')" == preserve ]]
echo "PASS signed build with Finder metadata, spaces and an existing output"
