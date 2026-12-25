#!/bin/bash
set -euo pipefail
usage() {
    echo "Usage: bash build.sh [--check | --help]"
    echo "  No arguments  Build and verify a temporary app without installing or launching it."
    echo "  --check       Check the toolchain, plist and Swift sources without creating an app."
    echo "  READER_SDK selects an installed SDK. READER_BUILD_ROOT sets an absolute work directory."
}
if (( $# > 1 )); then usage >&2; exit 2; fi
if (( $# == 1 )); then
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --check) ;;
        *) usage >&2; exit 2 ;;
    esac
fi

cd "$(dirname "$0")"
source ./toolchain.sh
plutil -lint Info.plist
command -v codesign >/dev/null || { echo "Missing macOS codesign tool." >&2; exit 1; }
if [[ "${1:-}" == --check ]]; then
    "$compiler" "${flags[@]}" -parse-as-library -typecheck Sources/*.swift
    echo "Source check passed. Run bash build.sh to compile, sign and verify the app."
    exit 0
fi

# Compile before creating a bundle. Never edit a previous build or an installed app.
"$compiler" "${flags[@]}" -O -parse-as-library Sources/*.swift -o "$work/ReplyReaderCat"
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
echo "Finder > Go > Go to Folder: $work"
echo "Move the verified app to a stable local folder before opening. See README.md."
echo "First launch can start whole-display monitoring automatically once authorized."
