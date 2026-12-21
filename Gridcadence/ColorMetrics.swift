import CoreImage
import CoreImage.CIFilterBuiltins

private nonisolated let ciContext = CIContext()

/// Average Rec.709 luma (of sRGB-encoded values), 0–1.
nonisolated func brightness(of image: CIImage) -> Double {
    let filter = CIFilter.areaAverage()
    filter.inputImage = image
    filter.extent = image.extent
    guard let output = filter.outputImage else { return 0 }
    let p = renderPixels(output, count: 1)[0]
    return 0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2]
}

/// The image's main colors, largest share first. Weights are set only if kMeans reports them.
nonisolated func dominantColors(of image: CIImage, count: Int = Tuning.dominantColorCount) -> [HSB] {
    let filter = CIFilter.kMeans()
    filter.inputImage = image
    filter.extent = image.extent
    filter.count = count
    filter.passes = Float(Tuning.kMeansPasses)
    filter.perceptual = false
    guard let output = filter.outputImage else { return [] }

    // RGB holds each cluster's mean color and alpha its weight. Rendering premultiplies RGB by alpha,
    // so the colors are read with alpha forced to 1 and the weights from the raw output.
    let extent = CGRect(x: 0, y: 0, width: count, height: 1)
    let rgb = renderPixels(output.settingAlphaOne(in: extent), count: count)
    let alpha = renderPixels(output, count: count).map { $0[3] }
    let haveWeights = abs(alpha.reduce(0, +) - 1) <= Tuning.colorWeightSumTolerance

    var clusters: [(rgb: [Double], weight: Double)] = []
    for i in 0..<count {
        if haveWeights && alpha[i] <= 0 { continue }
        let weight = haveWeights ? alpha[i] : 0
        if let j = clusters.firstIndex(where: { rgbDistance($0.rgb, rgb[i]) < Tuning.sameColorDistance }) {
            clusters[j].weight += weight
        } else {
            clusters.append((rgb[i], weight))
        }
    }
    if haveWeights { clusters.sort { $0.weight > $1.weight } }
    return clusters.map { cluster in
        var color = hsb(r: cluster.rgb[0], g: cluster.rgb[1], b: cluster.rgb[2])
        color.weight = haveWeights ? cluster.weight : nil
        return color
    }
}

/// The names covering at least `Tuning.colorNameMinShare` of the image's pixels, largest share first.
/// Pixels are named one by one, so mixed colors (red coats on straw) don't blend into a wrong name.
nonisolated func colorNames(of image: CGImage) -> [String] {
    let width = Tuning.colorNameSampleWidth
    let height = max(1, width * image.height / max(image.width, 1))
    guard let pixels = RGBAPixels(image, width: width, height: height) else { return [] }
    return colorNames(of: pixels)
}

nonisolated func colorNames(of pixels: RGBAPixels) -> [String] {
    var counts: [String: Int] = [:]
    for y in 0..<pixels.height {
        for x in 0..<pixels.width {
            let (r, g, b) = pixels.rgb(x, y)
            counts[colorName(hsb(r: Double(r) / 255, g: Double(g) / 255, b: Double(b) / 255)), default: 0] += 1
        }
    }
    let minCount = Tuning.colorNameMinShare * Double(pixels.width * pixels.height)
    return counts.filter { Double($0.value) >= minCount }
        .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        .map(\.key)
}

/// A coarse color name, e.g. "dark green", "beige", "light gray".
nonisolated func colorName(_ c: HSB) -> String {
    if c.b < Tuning.nameBlackMaxBrightness { return "black" }
    if c.b >= Tuning.nameWhiteMinBrightness && c.s < Tuning.nameWhiteMaxSaturation { return "white" }
    if c.s < Tuning.nameGrayMaxSaturation || c.s * c.b < Tuning.nameGrayMaxChroma {
        if c.b >= Tuning.nameLightMinBrightness { return "light gray" }
        if c.b < Tuning.nameDarkMaxBrightness { return "dark gray" }
        return "gray"
    }
    if c.h < Tuning.nameWarmMaxHue || c.h >= Tuning.namePinkMinHue {
        let reddish = c.h < Tuning.nameReddishMaxHue || c.h >= Tuning.namePinkMinHue
        if c.b < Tuning.nameBrownMaxBrightness {
            return reddish && c.s >= Tuning.nameDarkRedMinSaturation ? "dark red" : "brown"
        }
        if c.s < Tuning.nameWarmPaleMaxSaturation { return reddish ? "pink" : "beige" }
        if reddish { return "red" }
        return c.h < Tuning.nameYellowMinHue ? "orange" : "yellow"
    }
    let hues: [(below: Double, name: String)] = [
        (70, "yellow"), (160, "green"), (195, "teal"), (255, "blue"), (290, "purple"), (345, "pink"),
    ]
    let base = hues.first { c.h < $0.below }?.name ?? "pink"
    if c.b < Tuning.nameDarkMaxBrightness { return "dark " + base }
    if c.s < Tuning.namePaleMaxSaturation && c.b >= Tuning.nameLightMinBrightness { return "pale " + base }
    return base
}

/// How different two palettes are, 0 (same) to ~2. Each color is matched to the nearest color of the
/// other palette in the HSB cone, weighted by its share, both ways.
nonisolated func paletteDistance(_ a: [HSB], _ b: [HSB]) -> Double {
    guard !a.isEmpty, !b.isEmpty else { return 0 }
    return (nearestDistance(from: a, to: b) + nearestDistance(from: b, to: a)) / 2
}

private nonisolated func nearestDistance(from a: [HSB], to b: [HSB]) -> Double {
    let weights = a.map { $0.weight ?? 1 }
    let total = weights.reduce(0, +)
    guard total > 0 else { return 0 }
    var sum = 0.0
    for (color, weight) in zip(a, weights) {
        sum += weight * b.map { coneDistance(color, $0) }.min()!
    }
    return sum / total
}

/// Distance in the HSB cone: hue is an angle, saturation × brightness the radius, brightness the height.
private nonisolated func coneDistance(_ a: HSB, _ b: HSB) -> Double {
    func point(_ c: HSB) -> (Double, Double, Double) {
        let angle = c.h * .pi / 180
        return (c.s * c.b * cos(angle), c.s * c.b * sin(angle), c.b)
    }
    let p = point(a), q = point(b)
    return ((p.0 - q.0) * (p.0 - q.0) + (p.1 - q.1) * (p.1 - q.1) + (p.2 - q.2) * (p.2 - q.2)).squareRoot()
}

// MARK: - Helpers

/// Renders the first `count` pixels of row 0 as sRGB floats [r, g, b, a].
private nonisolated func renderPixels(_ image: CIImage, count: Int) -> [[Double]] {
    var buffer = [Float](repeating: 0, count: count * 4)
    ciContext.render(
        image, toBitmap: &buffer, rowBytes: count * 4 * MemoryLayout<Float>.size,
        bounds: CGRect(x: 0, y: 0, width: count, height: 1),
        format: .RGBAf, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
    )
    return (0..<count).map { i in (0..<4).map { Double(buffer[i * 4 + $0]) } }
}

private nonisolated func rgbDistance(_ a: [Double], _ b: [Double]) -> Double {
    ((a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1]) + (a[2] - b[2]) * (a[2] - b[2])).squareRoot()
}

/// RGB 0–1 to hue 0–360, saturation and brightness 0–1.
nonisolated func hsb(r: Double, g: Double, b: Double) -> HSB {
    let r = min(max(r, 0), 1), g = min(max(g, 0), 1), b = min(max(b, 0), 1)
    let maxC = max(r, g, b), minC = min(r, g, b), delta = maxC - minC
    var h = 0.0
    if delta > 0 {
        if maxC == r { h = 60 * ((g - b) / delta).truncatingRemainder(dividingBy: 6) }
        else if maxC == g { h = 60 * ((b - r) / delta + 2) }
        else { h = 60 * ((r - g) / delta + 4) }
    }
    if h < 0 { h += 360 }
    return HSB(h: h, s: maxC > 0 ? delta / maxC : 0, b: maxC)
}
