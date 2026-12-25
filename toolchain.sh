# Sourced from the project root by build.sh and test.sh (macOS Bash 3.2).
if [[ "$(uname -s)" != Darwin ]]; then
    echo "Reply Reader Cat requires macOS and Apple developer tools." >&2
    exit 1
fi
if ! compiler=$(xcrun --find swiftc); then
    echo "Cannot locate swiftc. Check the active Apple developer tools with xcode-select -p." >&2
    exit 1
fi
root="${READER_BUILD_ROOT:-}"
if [[ -z "$root" ]]; then
    root=$(getconf DARWIN_USER_TEMP_DIR)
    root="${root%/}/ReplyReaderBuilds"
fi
[[ "$root" = /* ]] || { echo "READER_BUILD_ROOT must be absolute" >&2; exit 1; }
mkdir -p "$root" || { echo "Choose a writable local READER_BUILD_ROOT." >&2; exit 1; }
work=$(mktemp -d "$root/run.XXXXXXXX")
mkdir "$work/tmp" "$work/modules"
export TMPDIR="$work/tmp/"
echo "Compiler: $compiler"
"$compiler" --version
flags=(-swift-version 5 -target "$(uname -m)-apple-macosx15.2" -module-cache-path "$work/modules")
printf '%s\n' 'import AppKit' 'import Vision' 'import ScreenCaptureKit' > "$work/probe.swift"

# Test actual module imports. The newest installed SDK can be newer than swiftc.
select_sdk() {
    local sdk log
    local -a candidates
    if [[ -n "${READER_SDK:-}" ]]; then
        candidates=("$READER_SDK")
    else
        local developer
        developer=$(xcode-select -p)
        candidates=("$developer/SDKs/MacOSX.sdk"
                    "$developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
                    "$(xcrun --sdk macosx --show-sdk-path || true)")
    fi
    for sdk in "${candidates[@]}"; do
        [[ -d "$sdk" ]] || continue
        log=$(mktemp "$work/sdk.XXXXXXXX")
        if SDKROOT="$sdk" "$compiler" "${flags[@]}" -sdk "$sdk" -typecheck "$work/probe.swift" >"$log" 2>&1; then
            export SDKROOT="$sdk"
            flags+=(-sdk "$sdk")
            echo "SDK: $(cd "$sdk" && pwd -P)"
            return 0
        fi
        echo "SDK probe failed for $sdk (details in $log)" >&2
        grep -m 1 "SDK is not supported" "$log" >&2 || head -n 3 "$log" >&2
    done
    echo "No compatible SDK found. Set READER_SDK to an installed macOS SDK directory matching swiftc. Requested: ${READER_SDK:-automatic}" >&2
    return 1
}
select_sdk
