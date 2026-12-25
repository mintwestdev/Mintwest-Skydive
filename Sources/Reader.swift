import Foundation
import Vision

func displayRect(_ selection: CGRect, primaryHeight: CGFloat) -> CGRect {
    CGRect(x: selection.minX, y: primaryHeight - selection.maxY,
           width: selection.width, height: selection.height)
}

// Never expand a fractional edge to include pixels outside the drag.
func captureBounds(_ rect: CGRect, displays: [CGRect]) -> CGRect? {
    guard !rect.isNull, !rect.isInfinite, displays.contains(where: { $0.contains(rect) }) else { return nil }
    let x = ceil(rect.minX), y = ceil(rect.minY)
    let width = floor(rect.maxX) - x, height = floor(rect.maxY) - y
    guard width >= 30, height >= 15 else { return nil }
    return CGRect(x: x, y: y, width: width, height: height)
}

enum Sample {
    case region([String])
    case marked(MarkerFrame, received: ContinuousClock.Instant)
}

@MainActor final class Session {
    private var task: Task<Void, Never>?
    private var reader = Reader()
    private var marker = MarkerGate()
    private var silence: (() -> Void)?

    func stop() {
        task?.cancel()
        task = nil
        reader = Reader()
        marker = MarkerGate()
        silence?()
        silence = nil
    }

    @discardableResult
    func begin(allowed: @escaping () -> Bool,
               read: @escaping @MainActor () async throws -> Sample,
               speakRegion: @escaping (String) -> Void,
               speakMarked: @escaping (AcceptedMarkerReply) -> Void,
               silence: @escaping () -> Void,
               blocked: @escaping () -> Void = {},
               ready: @escaping () -> Void,
               failed: @escaping (Bool) -> Void) -> Task<Void, Never> {
        stop()
        self.silence = silence
        let loop = Task<Void, Never>(priority: .userInitiated) {
            let clock = ContinuousClock()
            do {
                while !Task.isCancelled {
                    guard allowed() else { stop(); failed(true); return }
                    let rows = try await read()
                    try Task.checkCancellation()
                    guard allowed() else { stop(); failed(true); return }
                    let nextCapture: ContinuousClock.Instant?
                    switch rows {
                    case .region(let lines):
                        nextCapture = nil
                        if let text = reader.observe(lines) { speakRegion(text) }
                    case .marked(let frame, let received):
                        // Count completed OCR work toward the interval. Never schedule
                        // the next capture before the confirmation spacing has elapsed.
                        let spacing: Duration = marker.needsConfirmation(frame)
                            ? .milliseconds(150) : .milliseconds(200)
                        nextCapture = received.advanced(by: spacing)
                        if let reply = marker.observe(frame, silence: silence) {
                            speakMarked(reply)
                        }
                    }
                    try Task.checkCancellation()
                    if case .marked(.rejected, _) = rows { blocked() }
                    else if reader.ready || marker.ready { ready() }
                    if let nextCapture {
                        // No overlapping reads, accumulated ticks or catch-up bursts.
                        let earliest = clock.now.advanced(by: .milliseconds(40))
                        try await clock.sleep(until: max(nextCapture, earliest))
                    } else {
                        try await Task.sleep(nanoseconds: 850_000_000)
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                stop()
                failed(false)
            }
        }
        task = loop
        return loop
    }
}

enum OCR {
    static func lines(in image: CGImage) throws -> [String] {
        try observations(in: image, marked: false).filter { $0.confidence >= 0.45 }.map(\.text)
    }

    static func observations(in image: CGImage, marked: Bool) throws -> [Observation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = !marked
        try VNImageRequestHandler(cgImage: image).perform([request])
        try Task.checkCancellation()
        var results = request.results ?? []
        // Marker classification considers every observation regardless of position.
        if !marked {
            results.sort { $0.boundingBox.midY > $1.boundingBox.midY }
        }
        return results.compactMap { observation in
            guard let best = observation.topCandidates(1).first else { return nil }
            return Observation(text: best.string, confidence: best.confidence, box: observation.boundingBox,
                               aspect: CGFloat(image.width) / CGFloat(image.height))
        }
    }
}

struct Reader {
    private var pending: [String]?
    private var committed: [String]?
    private var history: [String] = []
    var ready: Bool { committed != nil }

    static func key(_ text: String) -> String {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    // A successful empty frame can be a baseline. Capture errors never enter here.
    mutating func observe(_ lines: [String]) -> String? {
        let rows = lines.map { ($0, Self.key($0)) }.filter { !$0.1.isEmpty }
        let keys = rows.map { $0.1 }
        defer { pending = keys }
        guard pending == keys, committed != keys else { return nil }
        let baseline = !ready
        committed = keys
        let block = keys.joined(separator: " ")
        guard !block.isEmpty else { return nil }
        // Remember whole frames for rewrapped text and individual lines for scrolling.
        let paddedBlock = " " + block + " "
        let knownBlock = history.contains(paddedBlock)
        let previous = history
        var spoken = [String]()
        for (line, key) in rows {
            let padded = " " + key + " "
            if history.contains(padded) { continue }
            if !baseline && !knownBlock {
                let prefix = previous.filter { padded.hasPrefix($0) }.max { $0.count < $1.count }
                if let prefix {
                    spoken.append(String(padded.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces))
                } else {
                    spoken.append(line)
                }
            }
            remember(padded)
        }
        if keys.count > 1 { remember(" " + block + " ") }
        return spoken.isEmpty ? nil : spoken.joined(separator: "\n")
    }

    private mutating func remember(_ value: String) {
        history.removeAll { $0 == value }
        history.append(value)
        if history.count > 512 { history.removeFirst() }
    }
}
