import CoreGraphics

/// 8-bit RGBA pixels of an image, top row first.
nonisolated struct RGBAPixels {
    let width: Int
    let height: Int
    var data: [UInt8]

    /// The image's pixels, scaled to `width` × `height` when given.
    init?(_ image: CGImage, width: Int? = nil, height: Int? = nil) {
        self.width = width ?? image.width
        self.height = height ?? image.height
        let width = self.width, height = self.height
        data = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = data.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        if !drawn { return nil }
    }

    /// (r, g, b) at column x, row y (top-left origin).
    func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = (y * width + x) * 4
        return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2]))
    }

    /// Average (r, g, b) of the whole image, 0–255.
    func average() -> (Double, Double, Double) {
        var sum = (0, 0, 0)
        for i in stride(from: 0, to: data.count, by: 4) {
            sum.0 += Int(data[i]); sum.1 += Int(data[i + 1]); sum.2 += Int(data[i + 2])
        }
        let n = Double(max(width * height, 1))
        return (Double(sum.0) / n, Double(sum.1) / n, Double(sum.2) / n)
    }
}

// MARK: - Cell detection

/// Rects (pixels, top-left origin) of the full grid cells in a profile screenshot, row by row from the top.
/// Header, bio, tab bar and partial rows are left out.
nonisolated func detectCellRects(in image: CGImage) -> [CGRect] {
    guard let pixels = RGBAPixels(image) else { return [] }
    let w = pixels.width

    // Uniform rows; the most common uniform color is the background.
    var rowColor: [(Int, Int, Int)?] = []
    for y in 0..<pixels.height {
        rowColor.append(uniformColor((0..<w).map { pixels.rgb($0, y) }))
    }
    guard let background = mostCommon(rowColor.compactMap { $0 }) else { return [] }

    // Any uniform row separates content, e.g. the 1 px border above the tab bar. Inside a grid row
    // a row is never uniform, because the gaps differ from the photos.
    let isSeparator = rowColor.map { $0 != nil }
    var rects: [CGRect] = []
    for run in contentRuns(isSeparator) {
        rects += cellsInRun(run, pixels: pixels, background: background)
    }
    return rects
}

/// Maximal runs of rows that aren't separators.
private nonisolated func contentRuns(_ isSeparator: [Bool]) -> [Range<Int>] {
    var runs: [Range<Int>] = []
    var start: Int?
    for (y, sep) in isSeparator.enumerated() {
        if !sep, start == nil { start = y }
        if sep, let s = start { runs.append(s..<y); start = nil }
    }
    if let s = start { runs.append(s..<isSeparator.count) }
    return runs
}

/// The 3 cells of a grid row, or none if the run isn't a full grid row.
private nonisolated func cellsInRun(_ rows: Range<Int>, pixels: RGBAPixels, background: (Int, Int, Int)) -> [CGRect] {
    let w = pixels.width
    let window = Int((CGFloat(w) * Tuning.separatorSearchFraction).rounded())
    func isGapColumn(_ x: Int) -> Bool {
        guard let color = uniformColor(rows.map { pixels.rgb(x, $0) }) else { return false }
        return matches(color, background)
    }
    guard let gap1 = gapColumns(near: w / 3, window: window, width: w, isGap: isGapColumn),
          let gap2 = gapColumns(near: 2 * w / 3, window: window, width: w, isGap: isGapColumn)
    else { return [] }

    let xs = [(0, gap1.lowerBound), (gap1.upperBound + 1, gap2.lowerBound), (gap2.upperBound + 1, w)]
    let gapWidth = CGFloat(gap1.count + gap2.count) / 2
    let expectedW = (CGFloat(w) - 2 * gapWidth) / 3
    let expectedH = expectedW * Tuning.cellAspect
    let widthsOK = xs.allSatisfy { within(CGFloat($0.1 - $0.0), expectedW) }
    guard widthsOK, within(CGFloat(rows.count), expectedH) else { return [] }

    return xs.map { CGRect(x: $0.0, y: rows.lowerBound, width: $0.1 - $0.0, height: rows.count) }
}

/// The run of gap columns closest to `target`, searched within ±window.
private nonisolated func gapColumns(near target: Int, window: Int, width: Int, isGap: (Int) -> Bool) -> ClosedRange<Int>? {
    let lo = max(target - window, 1), hi = min(target + window, width - 2)
    guard lo <= hi else { return nil }
    var best: ClosedRange<Int>?
    var x = lo
    while x <= hi {
        guard isGap(x) else { x += 1; continue }
        // Extend past the window so the whole gap is measured.
        var a = x, b = x
        while a > 0, isGap(a - 1) { a -= 1 }
        while b < width - 1, isGap(b + 1) { b += 1 }
        let gap = a...b
        if best == nil || abs((a + b) / 2 - target) < abs((best!.lowerBound + best!.upperBound) / 2 - target) {
            best = gap
        }
        x = b + 1
    }
    return best
}

private nonisolated func within(_ measured: CGFloat, _ expected: CGFloat) -> Bool {
    expected > 0 && abs(measured - expected) / expected <= Tuning.rowHeightTolerance
}

/// The color of a pixel line if every channel varies by at most `separatorMaxSpread`.
private nonisolated func uniformColor(_ line: [(Int, Int, Int)]) -> (Int, Int, Int)? {
    guard let first = line.first else { return nil }
    var lo = first, hi = first
    for p in line {
        lo = (min(lo.0, p.0), min(lo.1, p.1), min(lo.2, p.2))
        hi = (max(hi.0, p.0), max(hi.1, p.1), max(hi.2, p.2))
    }
    let spread = max(hi.0 - lo.0, hi.1 - lo.1, hi.2 - lo.2)
    guard spread <= Tuning.separatorMaxSpread else { return nil }
    return ((lo.0 + hi.0) / 2, (lo.1 + hi.1) / 2, (lo.2 + hi.2) / 2)
}

private nonisolated func matches(_ a: (Int, Int, Int), _ b: (Int, Int, Int)) -> Bool {
    let t = Tuning.backgroundMatchTolerance
    return abs(a.0 - b.0) <= t && abs(a.1 - b.1) <= t && abs(a.2 - b.2) <= t
}

private nonisolated func mostCommon(_ colors: [(Int, Int, Int)]) -> (Int, Int, Int)? {
    var counts: [[Int]: Int] = [:]
    for c in colors { counts[[c.0, c.1, c.2], default: 0] += 1 }
    guard let top = counts.max(by: { $0.value < $1.value })?.key else { return nil }
    return (top[0], top[1], top[2])
}

// MARK: - Cropping

nonisolated func crop(_ image: CGImage, to rect: CGRect) -> CGImage? {
    image.cropping(to: rect)
}

/// Covers the top-right corner (reel, carousel and pin icons) with the cell's average color.
nonisolated func maskCorners(_ image: CGImage) -> CGImage? {
    guard let pixels = RGBAPixels(image) else { return nil }
    let avg = pixels.average()
    let w = image.width, h = image.height
    guard let context = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let side = CGFloat(w) * Tuning.cornerMaskFraction
    context.setFillColor(red: avg.0 / 255, green: avg.1 / 255, blue: avg.2 / 255, alpha: 1)
    // CGContext has a lower-left origin, so the top-right corner is at y = h − side.
    context.fill(CGRect(x: CGFloat(w) - side, y: CGFloat(h) - side, width: side, height: side))
    return context.makeImage()
}

/// The centered rect of `aspect` (height / width) that fills as much of `size` as possible.
nonisolated func centerCropRect(size: CGSize, aspect: CGFloat) -> CGRect {
    if size.height / size.width > aspect {
        let h = size.width * aspect
        return CGRect(x: 0, y: (size.height - h) / 2, width: size.width, height: h)
    } else {
        let w = size.height / aspect
        return CGRect(x: (size.width - w) / 2, y: 0, width: w, height: size.height)
    }
}

/// Share of `rect`'s area that lies inside `container`, 0–1.
nonisolated func fractionInside(_ rect: CGRect, _ container: CGRect) -> Double {
    let area = rect.width * rect.height
    guard area > 0 else { return 0 }
    let overlap = rect.intersection(container)
    guard !overlap.isNull else { return 0 }
    return Double(overlap.width * overlap.height / area)
}
