import CoreGraphics

/// All thresholds and weights in one place.
nonisolated enum Tuning {
    // MARK: Grid detection

    /// Instagram grid thumbnail shape: height / width.
    static let cellAspect: CGFloat = 4.0 / 3.0
    /// A pixel row or column is "uniform" when every RGB channel varies by at most this much (0–255).
    /// JPEG screenshots have noise of ~17 inside the gaps.
    static let separatorMaxSpread = 24
    /// How far a gap color may differ from the background color, per channel (0–255).
    static let backgroundMatchTolerance = 12
    /// Allowed relative difference between measured and expected cell width/height.
    static let rowHeightTolerance: CGFloat = 0.06
    /// Half-width of the window around W/3 and 2W/3 searched for column gaps, as a fraction of W.
    static let separatorSearchFraction: CGFloat = 0.03

    // MARK: Thumbnail icons

    /// Side of the top-right square (reel/carousel/pin icons) masked before metrics, as a fraction of cell width.
    static let cornerMaskFraction: CGFloat = 0.18

    // MARK: Colors

    static let dominantColorCount = 3
    static let kMeansPasses = 10
    /// Clusters closer than this (RGB, 0–1) are merged into one dominant color.
    static let sameColorDistance = 0.05
    /// kMeans alpha is trusted as cluster weight only if the alphas sum to 1 within this.
    static let colorWeightSumTolerance = 0.05

    // MARK: Color names (HSB, 0–1)

    static let nameBlackMaxBrightness = 0.15
    static let nameGrayMaxSaturation = 0.12
    static let nameWhiteMinBrightness = 0.9
    /// Below this brightness a color is "dark …" (or "brown" for orange hues).
    static let nameDarkMaxBrightness = 0.4
    /// At or above this brightness a color can be "light gray" or "pale …".
    static let nameLightMinBrightness = 0.65
    /// Below this saturation a light color is "pale …" (or "beige" for orange hues).
    static let namePaleMaxSaturation = 0.4

    // MARK: Similarity

    /// How many most-similar images to list per candidate in the model prompt.
    static let promptSimilarCount = 3

    // MARK: Look-alike score (placeholders, to tune against labeled pairs)

    /// Feature-print distance at or above which two images don't look alike at all (seen: 0.26–1.3).
    static let featureDistanceScale = 1.0
    /// Palette distance at or above which two palettes don't look alike at all (range 0–2).
    static let colorDistanceScale = 1.0
    static let featureWeight = 0.5
    static let colorWeight = 0.5

    // MARK: Template reasons

    /// A neighbor this alike (look-alike 0–1) is mentioned as "still looks somewhat like".
    static let reasonStillAlike = 0.7
    /// Brightness difference (0–1) from every neighbor that makes a photo "darker/lighter than all of them".
    static let reasonBrightnessGap = 0.2
}
