#!/bin/bash
# Sourced by test.sh after toolchain selection. Type checking never starts speech.
if grep -nE 'AVFoundation|AVSpeech|NSSpeechSynthesizer|VoicePreference|speakRegion|\.replyreader-cat-voice' Sources/*.swift; then
    echo "Unexpected voice selection, alternate synthesizer or raw region route" >&2
    exit 1
fi
cat > "$work/Unvalidated.swift" <<'SWIFT'
@MainActor func bypass(_ speech: NativeSpeech, text: String) {
    speech.speak(text)
    speech.speak(AcceptedMarkerReply(text))
    _ = MarkerFrame.reply(MarkerFrame.Line(text))
}
SWIFT
if "$compiler" "${flags[@]}" -typecheck Sources/{Marker,NativeSpeech}.swift \
    "$work/Unvalidated.swift" > "$work/boundary.log" 2>&1; then
    echo "Unexpectedly accepted unvalidated text" >&2
    exit 1
fi
# Require all three specific failures so a broken SDK cannot masquerade as a pass.
grep -q "cannot convert value of type 'String' to expected argument type 'AcceptedMarkerReply'" "$work/boundary.log" &&
    grep -q "'MarkerFrame.Line' initializer is inaccessible due to 'fileprivate' protection level" "$work/boundary.log" &&
    grep -q "'AcceptedMarkerReply' initializer is inaccessible due to 'fileprivate' protection level" "$work/boundary.log" || {
    cat "$work/boundary.log" >&2
    exit 1
}
echo "PASS system speech rejects raw text and forged marker replies"
