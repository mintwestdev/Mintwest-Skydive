import Foundation
import CoreGraphics
import CoreText

// All coordinates here are pixel coordinates measured from the top left.
enum CatPair: Equatable {
    case absent, rejected, crop(CGRect)

    static func locate(_ boxes: [CGRect], in bounds: CGRect) -> Self {
        guard !boxes.isEmpty else { return .absent }
        guard boxes.count == 2 else { return .rejected }
        let pair = boxes.sorted { $0.minX < $1.minX }
        let a = pair[0], b = pair[1]
        let h = max(a.height, b.height)
        guard h >= 14, min(a.height,b.height) >= h * 0.88,
              abs(a.width - b.width) <= 0.12 * h,
              abs(a.midY - b.midY) <= 0.12 * h,
              b.minX - a.maxX >= 0.85 * h, b.minX - a.maxX <= 65 * h,
              bounds.contains(a.union(b).insetBy(dx: -0.52 * h, dy: -0.18 * h))
        else { return .rejected }
        // Inset past the outline and whiskers. Never include the adjoining line.
        let left = ceil(a.maxX + 0.11 * h), right = floor(b.minX - 0.11 * h)
        let mid = (a.midY + b.midY) / 2
        let top = ceil(mid - 0.58 * h), bottom = floor(mid + 0.58 * h)
        return .crop(CGRect(x: left, y: top, width: right-left, height: bottom-top))
    }
}

private struct Pixel {
    let r, g, b, a: UInt8
    var warm: Bool {
        a > 150 && r > 155 && g > 80 && Int(r) > Int(b) + 65 &&
            Int(g) > Int(b) + 28 && Int(r) + 10 > Int(g)
    }
    func distance(_ other: Pixel) -> Int {
        abs(Int(r)-Int(other.r)) + abs(Int(g)-Int(other.g)) + abs(Int(b)-Int(other.b))
    }
}

private enum DetectionError: Error { case bitmap, template, crowded }

private final class Raster {
    let context: CGContext
    let width: Int
    let height: Int
    private let pixels: UnsafePointer<Pixel>

    init(_ width: Int, _ height: Int) throws {
        guard let rgb = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                  bytesPerRow: width * 4, space: rgb,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let data = ctx.data else { throw DetectionError.bitmap }
        self.context = ctx
        self.width = width
        self.height = height
        self.pixels = UnsafePointer(data.assumingMemoryBound(to: Pixel.self))
    }

    var bounds: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }

    // Find potential faces cheaply. A warm component alone never qualifies.
    func components(cancellable: Bool = true) throws -> [CGRect] {
        var mask = [UInt8](repeating: 0, count: width * height)
        for i in mask.indices where pixels[i].warm { mask[i] = 1 }
        var boxes: [CGRect] = []
        var queue: [Int] = []
        for i in mask.indices where mask[i] == 1 {
            if cancellable { try Task.checkCancellation() }
            queue.removeAll(keepingCapacity: true)
            queue.append(i)
            mask[i] = 0
            var x0 = width, y0 = height, x1 = 0, y1 = 0, area = 0
            while let p = queue.popLast() {
                let x = p % width, y = p / width
                x0 = min(x0,x); x1 = max(x1,x); y0 = min(y0,y); y1 = max(y1,y)
                area += 1
                if cancellable && area % 8192 == 0 { try Task.checkCancellation() }
                for row in max(0,y-1)...min(height-1,y+1) {
                    let base = row * width
                    for q in (base + max(0,x-1))...(base + min(width-1,x+1)) where mask[q] == 1 {
                        mask[q] = 0
                        queue.append(q)
                    }
                }
            }
            let w = x1-x0+1, h = y1-y0+1
            if (12...150).contains(h), w * 10 >= h * 7, w * 10 <= h * 15, area * 3 >= w * h {
                boxes.append(CGRect(x: x0, y: y0, width: w, height: h))
                if boxes.count > 320 { throw DetectionError.crowded }
            }
        }
        return boxes
    }

    func patch(_ box: CGRect) -> [Pixel] {
        var result: [Pixel] = []
        for y in 0..<24 {
            let row = Int(box.minY + (CGFloat(y)+0.5) * box.height / 24) * width
            for x in 0..<24 {
                result.append(pixels[row + Int(box.minX + (CGFloat(x)+0.5) * box.width / 24)])
            }
        }
        return result
    }

    // Require plain, matching gaps just outside and just inside both delimiters.
    func isolated(_ pair: [CGRect]) -> Bool {
        let sorted = pair.sorted { $0.minX < $1.minX }
        var background: Pixel?
        for (i, box) in sorted.enumerated() {
            let h = box.height
            for side in [-1, 1] {
                let outer = (i == 0) == (side == -1)
                let edge = side == -1 ? box.minX : box.maxX
                let start = Int(ceil(0.13 * h)), end = Int(floor((outer ? 0.48 : 0.19) * h))
                for offset in start...max(start,end) {
                    let x = Int(edge) + (side < 0 ? -1-offset : offset)
                    guard x >= 0 && x < width else { return false }
                    for y in Int(box.minY + h * 0.12)..<Int(box.maxY - h * 0.12) {
                        let pixel = pixels[y * width + x]
                        if let background {
                            if pixel.distance(background) > 105 { return false }
                        } else { background = pixel }
                    }
                }
            }
        }
        return true
    }
}

private struct Glyph {
    let symbol: String
    let samples: [Pixel]
    let height: CGFloat

    init(_ symbol: String, size: CGFloat) throws {
        let raster = try Raster(192, 192)
        let ctx = raster.context
        ctx.clear(raster.bounds)
        let font = CTFontCreateWithName("Apple Color Emoji" as CFString, size, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: symbol,
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
        ctx.textPosition = CGPoint(x: 24, y: 48)
        CTLineDraw(line, ctx)
        ctx.flush()
        guard let box = try raster.components(cancellable: false).max(by: { $0.width*$0.height < $1.width*$1.height })
        else { throw DetectionError.template }
        self.symbol = symbol
        samples = raster.patch(box)
        height = box.height
    }

    func error(_ patch: [Pixel]) -> Double {
        var total = 0, count = 0
        for i in samples.indices where samples[i].a >= 235 {
            total += samples[i].distance(patch[i])
            count += 1
        }
        return count < 220 ? .infinity : Double(total) / Double(3 * count)
    }
}

enum CatDetector {
    // Cache only generated reference glyphs. Never cache any screen pixels.
    private static let references: [Glyph] = [20, 28, 36, 48, 64, 96, 128].flatMap { size in
        ["🐱","😺","😸","😻","😼","😽","😿","🙀","😹","😾","😀","🙂"].compactMap {
            try? Glyph($0, size: CGFloat(size))
        }
    }

    static func locate(in image: CGImage) throws -> CatPair {
        // A stopped first session must not poison the shared glyph catalogue.
        // Only the small, synthetic template build ignores task cancellation.
        try Task.checkCancellation()
        guard references.contains(where: { $0.symbol == "🐱" }),
              references.contains(where: { $0.symbol == "😺" }) else { throw DetectionError.template }
        try Task.checkCancellation()
        let raster = try Raster(image.width, image.height)
        raster.context.draw(image, in: raster.bounds)
        raster.context.flush()
        var matches: [CGRect] = []
        var first: [Pixel]?
        let boxes: [CGRect]
        do { boxes = try raster.components() }
        catch DetectionError.crowded { return .rejected }
        for box in boxes {
            try Task.checkCancellation()
            let patch = raster.patch(box)
            var cat = Double.infinity, other = Double.infinity
            for glyph in references where abs(glyph.height - box.height) <= 0.38 * box.height {
                let error = glyph.error(patch)
                if glyph.symbol == "🐱" { cat = min(cat,error) }
                else { other = min(other,error) }
            }
            // Ambiguous or extra near-matches veto the entire frame.
            if cat > 40 || other + 4 < cat { continue }
            guard cat <= 25, other.isFinite, cat + 3 < other else { return .rejected }
            if let first {
                let delta = zip(first,patch).reduce(0) { $0 + $1.0.distance($1.1) }
                guard delta < 24 * 3 * patch.count else { return .rejected }
            } else { first = patch }
            matches.append(box)
            if matches.count > 2 { return .rejected }
        }
        let result = CatPair.locate(matches, in: raster.bounds)
        if case .crop = result, !raster.isolated(matches) { return .rejected }
        return result
    }

    static func read(_ image: CGImage) throws -> MarkerFrame {
        switch try locate(in: image) {
        case .absent: return .absent
        case .rejected: return .rejected
        case .crop(let rect):
            try Task.checkCancellation()
            guard let strip = image.cropping(to: rect) else { return .rejected }
            return MarkerFrame.classify(try OCR.observations(in: strip, marked: true))
        }
    }
}
