import AppKit

@main struct CatFixtures {
    static func check(_ ok: Bool, _ name: String) {
        guard ok else { fatalError(name) }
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

    static func main() throws {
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
        guard case .crop(let rect) = locate([right,left]) else { fatalError("valid geometry") }
        check(rect.minX > left.maxX && rect.maxX < right.minX, "exclude both cats")
        func line(_ text: String, _ confidence: Float = 1, x: CGFloat = 0.04) -> Observation {
            Observation(text: text, confidence: confidence,
                box: CGRect(x: x, y: 0.19, width: 1-2*x, height: 0.62), aspect: 6)
        }
        let ok = MarkerFrame.classify([line("Hello there")])
        check(ok == .reply("Hello there"), "single payload")
        check(MarkerFrame.classify([]) == .rejected, "empty pair")
        check(MarkerFrame.classify([line("Hello"),line("Other",0.3)]) == .rejected, "extra text")
        check(MarkerFrame.classify([line("Unrelated",x: 0.29)]) == .rejected, "wide empty margins")
        for text in ["hello 🐱", "😸", "🐈 hello", "a\nb", "...", String(repeating: "x",count: 81)] {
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

        // Synthetic bitmap checks exercise actual glyph rendering and Vision.
        for lines in [["Other tab"], ["🐱 Hello"], ["Hello 🐱"], ["🐱", "Other text 🐱"],
                      ["🐱 Hello 🐱","🐱 Other 🐱"], ["🐱 Hello 🐱","🐱"],
                      ["😺 Hello 😺"], ["🐈 Hello 🐈"], ["🙂 Hello 🙂"], ["🐱 Hello 😺"],
                      ["SKY 483729 Hello 483729 END"], ["🐱   🐱"]] {
            if case .reply = try CatDetector.read(rendered(lines)) { fatalError("unrelated or partial pair") }
        }
        for dark in [false,true] {
            let frame = try CatDetector.read(rendered(["Unrelated heading","🐱 Hello there 🐱","Other tab"],dark: dark))
            check(frame == .reply("Hello there"), "only bounded text on plain background")
        }
    }
}
