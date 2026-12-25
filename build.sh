#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ./toolchain.sh

# Compile before creating a bundle. Never edit a previous build or an installed app.
"$compiler" "${flags[@]}" -O -parse-as-library Sources/*.swift -o "$work/ReplyReaderCat"
plutil -lint Info.plist
stage="$work/staging"
mkdir "$stage"
app="$stage/Reply Reader Cat.app"
mkdir -p "$app/Contents/MacOS"
# Only package the plist data. Finder metadata on the source isn't bundle content.
cat Info.plist > "$app/Contents/Info.plist"
mv "$work/ReplyReaderCat" "$app/Contents/MacOS/"
signing_error() {
    # Keep failed output for inspection without leaving another .app candidate.
    mv "$app" "$stage/failed-build"
    echo "Signing failed. Incomplete files are in $stage/failed-build." >&2
    echo "For FinderInfo or resource fork errors, retry with a fresh local, non-synced READER_BUILD_ROOT. No attributes were cleared." >&2
    exit 1
}
codesign --force --sign - "$app" || signing_error
codesign --verify --strict "$app" || signing_error
mv "$app" "$work/"
echo "Verified temporary build: $work/Reply Reader Cat.app"
echo "Move it to a stable local folder before opening. See README.md."
