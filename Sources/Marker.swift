import Foundation

struct Observation {
    let text: String
    let confidence: Float
    let box: CGRect
    let aspect: CGFloat
}

enum MarkerFrame: Equatable {
    struct Line: Equatable {
        let text: String
        fileprivate init(_ text: String) { self.text = text }
    }
    case absent, rejected, reply(Line)
    static let maximumLength = 120

    // Coordinates refer to the crop between the cats. Reject partial text,
    // multiple observations (including low confidence ones) and embedded markers.
    static func classify(_ observations: [Observation]) -> Self {
        guard observations.count == 1, let line = observations.first,
              line.confidence >= 0.85,
              line.box.minX <= min(0.25, line.box.height / line.aspect),
              (1 - line.box.maxX) <= min(0.25, line.box.height / line.aspect),
              abs(line.box.midY - 0.5) <= 0.22, line.box.height >= 0.3,
              line.box.height <= 0.98, line.text.count <= maximumLength,
              !line.text.contains(where: { $0.isNewline || $0.isControlCharacter }),
              !line.text.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }),
              !replyKey(line.text).isEmpty else { return .rejected }
        return .reply(Line(line.text.split(separator: " ").joined(separator: " ")))
    }
}

private extension Character {
    var isControlCharacter: Bool {
        unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }
}

// Only this file can construct a payload for system speech.
struct AcceptedMarkerReply {
    let text: String
    fileprivate init(_ text: String) { self.text = text }
}

private func replyKey(_ text: String) -> String {
    text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
}

// A dispatch says nothing about audible start. Only a failed selection is retryable.
enum Submission { case selectionFailed, dispatched, aborted }

struct MarkerGate {
    private var pending: MarkerFrame?
    private enum State { case retryable, suppressed }
    private var history: [String: State] = [:]
    private var firstAttempt: String?

    // Called synchronously only when the detached view failed pre-dispatch validation.
    mutating func selectionFailed(_ reply: AcceptedMarkerReply) {
        guard let key = firstAttempt, key == replyKey(reply.text) else { return }
        firstAttempt = nil
        history[key] = .retryable
        pending = nil
    }

    private func eligible(_ key: String) -> Bool {
        if let state = history[key] { return state == .retryable }
        return history.count < 512
    }
    private(set) var ready = false

    // Read before observe changes pending. Only a fresh, eligible payload
    // needs an accelerated second capture. This never accepts a frame.
    func needsConfirmation(_ frame: MarkerFrame) -> Bool {
        guard case let .reply(line) = frame, frame != pending else { return false }
        return eligible(replyKey(line.text))
    }

    // A rejected observation breaks stability, including during initial baseline.
    // Retain only normalized marked messages. Never evict and replay an older one.
    mutating func observe(_ frame: MarkerFrame, silence: () -> Void) -> AcceptedMarkerReply? {
        firstAttempt = nil
        if frame == .rejected {
            pending = nil
            silence()
            return nil
        }
        guard frame == pending else {
            pending = frame
            silence()
            return nil
        }
        let baseline = !ready
        ready = true
        guard case let .reply(line) = frame else { return nil }
        let key = replyKey(line.text)
        guard eligible(key) else { return nil }
        if !baseline && history[key] == nil { firstAttempt = key }
        // Reserve before dispatch. Cancellation, silence and uncertainty never release it.
        history[key] = .suppressed
        return baseline ? nil : AcceptedMarkerReply(line.text)
    }
}
