import CoreImage
import Foundation
import ImageIO
@testable import Gridcadence

/// A fixture case after cropping and measuring, ready for the prompt.
struct MeasuredCase {
    /// Masked grid cells (g1, g2, …) and 3:4 candidate crops, as the grid shows them.
    var cells: [(id: String, image: CGImage)]
    var candidates: [(id: String, image: CGImage)]
    var gridMetrics: [ImageMetrics]
    var candidateMetrics: [ImageMetrics]
    /// Feature-print distances over cells + candidates.
    var distances: [[Double]]
}

struct FixtureError: Error { var message: String }

/// Crops and measures one case. Runs Vision, so device/Mac only.
func measure(_ fixture: FixtureCase) async throws -> MeasuredCase {
    guard let gridURL = fixture.gridScreenshot else { throw FixtureError(message: "\(fixture.id): no grid screenshot") }
    let screenshot = try loadImage(gridURL)

    var cells: [(id: String, image: CGImage)] = []
    var gridMetrics: [ImageMetrics] = []
    for (i, rect) in detectCellRects(in: screenshot).enumerated() {
        guard let cell = crop(screenshot, to: rect), let masked = maskCorners(cell) else {
            throw FixtureError(message: "\(fixture.id): can't crop cell \(i + 1)")
        }
        let id = "g\(i + 1)"
        cells.append((id, masked))
        gridMetrics.append(try await metrics(id: id, shown: masked, full: cell))
    }

    var candidates: [(id: String, image: CGImage)] = []
    var candidateMetrics: [ImageMetrics] = []
    for id in fixture.candidates {
        guard let url = fixture.candidateFile(id) else { throw FixtureError(message: "\(fixture.id): no file for \(id)") }
        let photo = try loadImage(url)
        let size = CGSize(width: photo.width, height: photo.height)
        let cropRect = centerCropRect(size: size, aspect: Tuning.cellAspect)
        guard let shown = crop(photo, to: cropRect) else { throw FixtureError(message: "\(fixture.id): can't crop \(id)") }
        candidates.append((id, shown))

        var m = try await metrics(id: id, shown: shown, full: photo)
        if let subject = try await salientRect(of: photo) {
            m.salientRect = subject
            let normalizedCrop = CGRect(x: cropRect.minX / size.width, y: cropRect.minY / size.height,
                                        width: cropRect.width / size.width, height: cropRect.height / size.height)
            m.subjectInCrop = fractionInside(subject, normalizedCrop)
        }
        candidateMetrics.append(m)
    }

    let distances = try await featurePrintDistances((cells + candidates).map(\.image))
    return MeasuredCase(cells: cells, candidates: candidates, gridMetrics: gridMetrics,
                        candidateMetrics: candidateMetrics, distances: distances)
}

/// Color and brightness come from what the grid shows, aesthetics from the full image.
private func metrics(id: String, shown: CGImage, full: CGImage) async throws -> ImageMetrics {
    let image = CIImage(cgImage: shown)
    let score = try await aesthetics(of: full)
    return ImageMetrics(id: id, brightness: brightness(of: image), colors: dominantColors(of: image),
                        colorNames: colorNames(of: shown), aesthetics: score.score, isUtility: score.isUtility)
}

/// Loads an image at full size with its EXIF orientation applied.
private func loadImage(_ url: URL) throws -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? Int,
          let height = properties[kCGImagePropertyPixelHeight] as? Int,
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
              kCGImageSourceCreateThumbnailFromImageAlways: true,
              kCGImageSourceCreateThumbnailWithTransform: true,
              kCGImageSourceThumbnailMaxPixelSize: max(width, height),
          ] as CFDictionary)
    else { throw FixtureError(message: "can't read \(url.lastPathComponent)") }
    return image
}
