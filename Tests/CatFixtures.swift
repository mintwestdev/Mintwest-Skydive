import AppKit
import Vision
import CoreVideo

@main struct CatFixtures {
    static func check(_ ok: Bool, _ name: String) {
        guard ok else { print("FAIL", name); exit(1) }
        print("PASS", name)
    }

    static func rendered(_ lines: [String], size: CGFloat = 36, dark: Bool = false) -> CGImage {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 320,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        (dark ? NSColor.black : NSColor.white).setFill()
        NSRect(x: 0, y: 0, width: 1024, height: 320).fill()
        for (i, line) in lines.enumerated() {
            (line as NSString).draw(at: CGPoint(x: 50, y: 210 - 84*i),
                withAttributes: [.font: NSFont.systemFont(ofSize: size),
                                 .foregroundColor: dark ? NSColor.white : NSColor.black])
        }
        return rep.cgImage!
    }

    static func main() {
        let left = CGRect(x: 50, y: 30, width: 36, height: 36)
        let right = left.offsetBy(dx: 300, dy: 0)
        func locate(_ boxes: [CGRect]) -> CatPair {
            CatPair.locate(boxes, in: CGRect(x: 0, y: 0, width: 1024, height: 300))
        }
        check(locate([]) == .absent, "no markers")
        check(locate([left]) == .rejected && locate([right]) == .rejected, "partial pair")
        check(locate([left,right,left.offsetBy(dx: 0, dy: 60)]) == .rejected, "extra marker")
        check(locate([left,right,right,left]) == .rejected, "two pairs")
        check(locate([left,right.offsetBy(dx: 0, dy: 40)]) == .rejected, "unrelated lines")
        check(locate([left,right.insetBy(dx: 6, dy: 6)]) == .rejected, "different scales")
        check(locate([left.offsetBy(dx: -49, dy: 0),right]) == .rejected, "clipped margin")
        guard case .crop(let rect) = locate([right,left]) else { print("FAIL valid geometry"); exit(1) }
        check(rect.minX > left.maxX && rect.maxX < right.minX, "exclude both cats")
        func line(_ text: String, _ confidence: Float = 1, x: CGFloat = 0.04) -> Observation {
            Observation(text: text, confidence: confidence,
                box: CGRect(x: x, y: 0.19, width: 1-2*x, height: 0.62), aspect: 6)
        }
        let ok = MarkerFrame.classify([line("Hello there")])
        func payload(_ frame: MarkerFrame) -> String? {
            guard case let .reply(line) = frame else { return nil }
            return line.text
        }
        check(payload(ok) == "Hello there", "single payload")
        for n in [79, 80, 81, 119, 120, 121] {
            let text = String(repeating: "a", count: n - 1) + "."
            let frame = MarkerFrame.classify([line(text, x: 0.005)])
            check(n <= 120 ? payload(frame) == text : frame == .rejected, "raw length \(n)")
        }
        let long = String(repeating: "a", count: 119)
        check(MarkerFrame.classify([line(long + "  ")]) == .rejected, "limit before trimming")
        check(MarkerFrame.classify([line(long, 0.84)]) == .rejected, "long low confidence")
        check(MarkerFrame.classify([line(long), line("second")]) == .rejected, "split long line")
        check(MarkerFrame.classify([]) == .rejected, "empty pair")
        check(MarkerFrame.classify([line("Hello"),line("Other",0.3)]) == .rejected, "extra text")
        check(MarkerFrame.classify([line("Unrelated",x: 0.29)]) == .rejected, "wide empty margins")
        for text in ["hello 🐱", "😸", "🐈 hello", "a\nb", "...", String(repeating: "x",count: 121)] {
            check(MarkerFrame.classify([line(text)]) == .rejected, "malformed payload")
        }
        check(MarkerFrame.classify([line("Hello",0.84)]) == .rejected, "low confidence")
        var gate = MarkerGate()
        var stops = 0
        func feed(_ frame: MarkerFrame) -> String? { gate.observe(frame) { stops += 1 }?.text }
        check(feed(.absent) == nil && feed(.absent) == nil && gate.ready, "silent baseline")
        check(feed(ok) == nil && feed(.rejected) == nil && feed(ok) == nil, "ambiguity breaks stability")
        check(feed(ok) == "Hello there" && feed(ok) == nil, "speak once")
        let prior = stops
        check(feed(.absent) == nil && stops == prior+1, "loss requests silence")
        check(feed(ok) == nil && feed(ok) == nil, "return suppressed")
        gate = MarkerGate()
        check(feed(ok) == nil && feed(ok) == nil && gate.ready, "fresh baseline after reset")

        check(feed(.absent) == nil && feed(ok) == nil && feed(ok) == nil, "baseline remains suppressed")
        for i in 1...511 {
            let fresh = MarkerFrame.classify([line("Message \(i)")])
            precondition(feed(fresh) == nil && feed(fresh) != nil)
        }
        let overflow = MarkerFrame.classify([line("Overflow")])
        check(feed(overflow) == nil && feed(overflow) == nil && feed(ok) == nil && feed(ok) == nil,
              "512 keys including baseline, no eviction or replay")
        let image = rendered(["Fixture"])
        if case .failure(TemporaryReadFailure.emptyCapture) = captureResult(nil, nil) {
            check(true, "empty callback handled")
        } else { check(false, "empty callback") }
        let denied = NSError(domain: "capture", code: 1)
        if case .failure(let error) = captureResult(image, denied) {
            check(error as NSError == denied, "capture error takes precedence")
        } else { check(false, "capture error") }
        check((try? captureResult(image, nil).get()) != nil, "valid callback")

        let negatives = [["Other tab"], ["🐱 Hello"], ["Hello 🐱"], ["🐱", "Other text 🐱"],
                      ["🐱 Hello 🐱","🐱 Other 🐱"], ["🐱 Hello 🐱","🐱"],
                      ["😺 Hello 😺"], ["🐈 Hello 🐈"], ["🙂 Hello 🙂"], ["🐱 Hello 😺"],
                      ["SKY 483729 Hello 483729 END"], ["🐱   🐱"]]
        var failures = 0
        func probe(_ name: String, _ body: () throws -> Bool) {
            do {
                if try body() { print("PASS", name); return }
                print("FAIL", name, "unexpected detection result")
            } catch {
                let detail = error as NSError
                print("ERROR", name, detail.domain, detail.code, detail.localizedDescription, error)
            }
            failures += 1
        }
        func positive(_ dark: Bool) -> CGImage {
            rendered(["Unrelated heading","🐱 Hello there 🐱","Other tab"], dark: dark)
        }
        for dark in [false, true] {
            probe("glyph location dark=\(dark)") {
                if case .crop = try CatDetector.locate(in: positive(dark)) { return true }
                return false
            }
        }
        probe("two rendered pairs block before OCR") {
            try CatDetector.locate(in: rendered(["🐱 Hello 🐱", "🐱 Other 🐱"])) == .rejected
        }
        if CommandLine.arguments.dropFirst().first == "core" {
            print("SKIP Vision OCR by explicit core selection")
            exit(failures == 0 ? 0 : 1)
        }

        // The fast Vision control has reported -6662 for this format. Compare a
        // plain allocation with an IOSurface-backed one, without capturing anything.
        for surface in [false, true] {
            var buffer: CVPixelBuffer?
            let attributes: [String: Any] = surface
                ? [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] : [:]
            let result = CVPixelBufferCreate(nil, 1024, 320,
                kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, attributes as CFDictionary, &buffer)
            print("Diagnostic 420f 1024x320 IOSurface=\(surface) CVReturn=\(result)")
        }

        // Isolate Vision from glyph matching and cropping. Never substitute fast OCR in production.
        for level in [VNRequestTextRecognitionLevel.accurate, .fast] {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = level
            request.recognitionLanguages = ["en-US"]
            request.usesLanguageCorrection = false
            let image = rendered(["Hello there"])
            do {
                try VNImageRequestHandler(cgImage: image).perform([request])
                let matched = request.results?.contains { $0.topCandidates(1).first?.string == "Hello there" } == true
                print("Vision control", level == .accurate ? "accurate" : "fast", "matched:", matched)
                if level == .accurate && !matched { failures += 1 }
            } catch {
                let detail = error as NSError
                print("Vision control", level == .accurate ? "accurate" : "fast",
                      image.width, image.height, detail.domain, detail.code, detail.localizedDescription, error)
                if level == .accurate { failures += 1 }
            }
        }
        for (index, lines) in negatives.enumerated() {
            probe("negative \(index + 1) \(lines)") {
                if case .reply = try CatDetector.read(rendered(lines)) { return false }
                return true
            }
        }
        for dark in [false, true] {
            probe("bounded OCR dark=\(dark)") {
                try payload(CatDetector.read(positive(dark))) == "Hello there"
            }
        }
        print("Required failures:", failures)
        if failures != 0 { exit(1) }
    }
}
