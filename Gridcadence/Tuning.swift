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

    // MARK: Tones for reasons (HSB, 0–1; hues in degrees). Checked against the fixture photos.

    /// Tones are judged pixel by pixel on a copy this many pixels wide.
    static let toneSampleWidth = 48
    /// A tone must cover at least this share of the pixels to count as one of a photo's tones.
    static let toneMinShare = 0.1
    static let toneDarkMaxBrightness = 0.3
    /// Bright pixels with less saturation than this are "bright" (whites, a white counter with a slight tint).
    static let toneBrightMinBrightness = 0.85
    static let toneBrightMaxSaturation = 0.2
    /// "Muted": low saturation, or low saturation × brightness (muddy shadows, smoke).
    static let toneMutedMaxSaturation = 0.15
    static let toneMutedMaxChroma = 0.08
    /// Hues from here to `toneBlueMinHue` are "green", then "cool blue" up to `toneWarmMinHue`, the rest "warm"
    /// (reds, oranges, yellows, browns, pinks, magentas).
    static let toneGreenMinHue = 70.0
    static let toneBlueMinHue = 160.0
    static let toneWarmMinHue = 290.0

    // MARK: Look-alike score (placeholders, to tune against labeled pairs)

    /// Feature-print distance at or above which two images don't look alike at all (seen: 0.26–1.3).
    static let featureDistanceScale = 1.0
    /// Palette distance at or above which two palettes don't look alike at all (range 0–2).
    static let colorDistanceScale = 1.0
    static let featureWeight = 0.5
    static let colorWeight = 0.5

    // MARK: Template reasons

    /// A neighbor this alike (look-alike 0–1) is the reason: the photo still sits next to it.
    static let reasonStillAlike = 0.7
    /// Another spot's neighbor must be at least this much more alike than the current closest one to be
    /// named as the photo it was kept away from.
    static let reasonAvoidMargin = 0.05
}
