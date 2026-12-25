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
bash build.sh --help > "$base/help.log"
grep -q -- '--check' "$base/help.log"
for arg in --install '--check --extra'; do
    # Exercise an unknown option and an extra argument without invoking the compiler.
    read -r -a args <<< "$arg"
    status=0
    bash build.sh "${args[@]}" > "$base/usage.log" 2>&1 || status=$?
    [[ $status == 2 ]]
    grep -q 'Usage:' "$base/usage.log"
done
[[ ! -e "$READER_BUILD_ROOT" ]]
echo "PASS help and invalid options produce no build"
if READER_SDK="$base/missing" bash build.sh >"$base/invalid.log" 2>&1; then
    echo "Invalid SDK unexpectedly succeeded" >&2
    exit 1
fi
grep -q 'No compatible SDK found' "$base/invalid.log"
echo "PASS invalid override refused"
bash build.sh --check | tee "$base/check.log"
grep -q 'Source check passed' "$base/check.log"
[[ -z "$(find "$READER_BUILD_ROOT" -name '*.app' -print)" ]]
echo "PASS check produces no app"
bash build.sh | tee "$base/build.log"
apps=("$READER_BUILD_ROOT"/run.*/"Reply Reader Cat.app")
[[ ${#apps[@]} == 1 && -d "${apps[0]}" ]]
grep -Fxq "Verified temporary build: ${apps[0]}" "$base/build.log"
grep -Fxq "Finder > Go > Go to Folder: ${apps[0]%/*}" "$base/build.log"
codesign --verify --strict "${apps[0]}"
cmp Info.plist "${apps[0]}/Contents/Info.plist"
xattr -p com.apple.FinderInfo Info.plist >/dev/null
[[ "$(cat 'Reply Reader Cat.app/sentinel')" == preserve ]]
echo "PASS signed build with Finder metadata, spaces and an existing output"
