#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-all}" in
    all|core) ;;
    *) echo "Usage: bash test.sh [core|all]" >&2; exit 2 ;;
esac
source ./toolchain.sh
source Tests/SpeechBoundary.sh
"$compiler" "${flags[@]}" -parse-as-library Sources/Startup.swift Tests/StartupFixtures.swift -o "$work/startup"
"$work/startup"
"$compiler" "${flags[@]}" -parse-as-library Sources/{Reader,Marker}.swift Tests/SessionFixtures.swift -o "$work/session"
"$work/session"
"$compiler" "${flags[@]}" -parse-as-library Sources/{Reader,Marker,CatDetector}.swift Tests/CatFixtures.swift -o "$work/cats"
"$work/cats" "${1:-all}"
