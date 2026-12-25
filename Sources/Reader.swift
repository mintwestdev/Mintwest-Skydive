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

func validArea(_ rect: CGRect, displays: [CGRect], regional: Bool, controls: CGRect) -> Bool {
    guard captureBounds(rect, displays: displays) == rect else { return false }
    return regional ? !controls.intersects(rect) : displays.contains(rect)
}

enum TemporaryReadFailure: Error {
    case emptyCapture
}

// Preserve explicit capture errors, including permission failures.
func captureResult(_ image: CGImage?, _ error: Error?) -> Result<CGImage, Error> {
    if let error { return .failure(error) }
    guard let image else { return .failure(TemporaryReadFailure.emptyCapture) }
    return .success(image)
}

struct Sample {
    let frame: MarkerFrame
    let received: ContinuousClock.Instant
}

@MainActor final class Session {
    private var task: Task<Void, Never>?
    private var marker = MarkerGate()
    private var silence: (() -> Void)?

    func stop() {
        task?.cancel()
        task = nil
        marker = MarkerGate()
        silence?()
        silence = nil
    }

    @discardableResult
    func begin(allowed: @escaping () -> Bool,
               read: @escaping @MainActor () async throws -> Sample,
               speakMarked: @escaping (AcceptedMarkerReply) -> Submission,
               silence: @escaping () -> Void,
               blocked: @escaping () -> Void = {},
               ready: @escaping () -> Void,
               failed: @escaping (Bool) -> Void) -> Task<Void, Never> {
        stop()
        self.silence = silence
        let loop = Task<Void, Never>(priority: .userInitiated) {
            let clock = ContinuousClock()
            var failures = 0
            do {
                while !Task.isCancelled {
                    guard allowed() else { stop(); failed(true); return }
                    let sample: Sample
                    do {
                        sample = try await read()
                        failures = 0
                    } catch let failure as TemporaryReadFailure {
                        try Task.checkCancellation()
                        guard allowed() else { stop(); failed(true); return }
                        guard failures < 2 else { throw failure }
                        failures += 1
                        _ = marker.observe(.rejected, silence: silence)
                        try await clock.sleep(for: .milliseconds(250 * failures))
                        continue
                    }
                    try Task.checkCancellation()
                    guard allowed() else { stop(); failed(true); return }
                    let spacing: Duration = marker.needsConfirmation(sample.frame)
                        ? .milliseconds(150) : .milliseconds(200)
                    let nextCapture = sample.received.advanced(by: spacing)
                    if let reply = marker.observe(sample.frame, silence: silence) {
                        let result = speakMarked(reply)
                        try Task.checkCancellation()
                        if result == .selectionFailed { marker.selectionFailed(reply) }
                    }
                    try Task.checkCancellation()
                    if sample.frame == .rejected { blocked() }
                    else if marker.ready { ready() }
                    // Count OCR time without overlapping reads or catch-up bursts.
                    let earliest = clock.now.advanced(by: .milliseconds(40))
                    try await clock.sleep(until: max(nextCapture, earliest))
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
    static func observations(in image: CGImage) throws -> [Observation] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        try Task.checkCancellation()
        let results = request.results ?? []
        return results.compactMap { observation in
            guard let best = observation.topCandidates(1).first else { return nil }
            return Observation(text: best.string, confidence: best.confidence, box: observation.boundingBox,
                               aspect: CGFloat(image.width) / CGFloat(image.height))
        }
    }
}
