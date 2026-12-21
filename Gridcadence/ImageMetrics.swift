import CoreGraphics

/// A color as hue (0–360), saturation and brightness (0–1), with its share of the image when known.
nonisolated struct HSB: Equatable, Sendable {
    var h: Double
    var s: Double
    var b: Double
    var weight: Double? = nil
}

/// Everything measured about one grid cell or candidate photo.
nonisolated struct ImageMetrics: Equatable, Sendable {
    var id: String
    /// Average luma, 0–1.
    var brightness: Double
    /// Dominant colors, largest share first.
    var colors: [HSB]
    /// Color names covering a good share of the pixels, largest share first (for reasons).
    var colorNames: [String] = []
    /// Vision aesthetics score, −1…1.
    var aesthetics: Float? = nil
    var isUtility: Bool? = nil
    /// Main subject, normalized 0–1, top-left origin.
    var salientRect: CGRect? = nil
    /// Share of the subject that stays visible in the grid's 3:4 crop, 0–1.
    var subjectInCrop: Double? = nil
}
