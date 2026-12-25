import Foundation

struct Observation {
    let text: String
    let confidence: Float
    let box: CGRect
    let aspect: CGFloat
}

enum MarkerFrame: Equatable {
    case absent, rejected, reply(String)

    // Coordinates refer to the crop between the cats. Reject partial text,
    // multiple observations (including low confidence ones) and embedded markers.
    static func classify(_ observations: [Observation]) -> Self {
        guard observations.count == 1, let line = observations.first,
              line.confidence >= 0.85,
              line.box.minX <= min(0.25, line.box.height / line.aspect),
              (1 - line.box.maxX) <= min(0.25, line.box.height / line.aspect),
              abs(line.box.midY - 0.5) <= 0.22, line.box.height >= 0.3,
              line.box.height <= 0.98, line.text.count <= 80,
              !line.text.contains(where: { $0.isNewline || $0.isControlCharacter }),
              !line.text.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }),
              !Reader.key(line.text).isEmpty else { return .rejected }
        return .reply(line.text.split(separator: " ").joined(separator: " "))
    }
}

private extension Character {
    var isControlCharacter: Bool {
        unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }
}

// Only this file can construct a payload for the experimental backend.
struct AcceptedMarkerReply {
    let text: String
    fileprivate init(_ text: String) { self.text = text }
}

struct MarkerGate {
    private var pending: MarkerFrame?
    private var seen: Set<String> = []
    private(set) var ready = false

    // Read before observe changes pending. Only a fresh, eligible payload
    // needs an accelerated second capture. This never accepts a frame.
    func needsConfirmation(_ frame: MarkerFrame) -> Bool {
        guard case let .reply(text) = frame, frame != pending, seen.count < 512 else { return false }
        return !seen.contains(Reader.key(text))
    }

    // A rejected observation breaks stability, including during initial baseline.
    // Retain only normalized marked messages. Never evict and replay an older one.
    mutating func observe(_ frame: MarkerFrame, silence: () -> Void) -> AcceptedMarkerReply? {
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
        guard case let .reply(text) = frame, seen.count < 512,
              seen.insert(Reader.key(text)).inserted, !baseline else { return nil }
        return AcceptedMarkerReply(text)
    }
}
