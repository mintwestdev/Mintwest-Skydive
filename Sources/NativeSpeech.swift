import AppKit

/// One detached text view per native session. No first responder or shared selection.
@MainActor final class NativeSpeech {
    private let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 640, height: 150))
    private var submitted = false

    init() {
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = false
        view.allowsUndo = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
    }

    func speak(_ reply: AcceptedMarkerReply) -> Submission {
        cancel()
        guard !Task.isCancelled, !reply.text.isEmpty else { return .aborted }
        view.string = reply.text
        let range = NSRange(location: 0, length: view.string.utf16.count)
        view.setSelectedRange(range)
        guard view.string == reply.text, view.selectedRange() == range else {
            view.string = ""
            return .selectionFailed
        }
        guard !Task.isCancelled else { view.string = ""; return .aborted }
        submitted = true
        view.startSpeaking(nil)
        return .dispatched
    }

    func cancel() {
        // NSTextView has no speech completion callback or cancellation acknowledgement.
        // Only ask it to stop if this session actually submitted a marked reply.
        guard submitted else { return }
        submitted = false
        view.stopSpeaking(nil)
        view.string = ""
    }
}
