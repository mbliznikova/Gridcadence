import CoreGraphics
import Vision

// Device/Mac only: Vision requests don't run in the Simulator.
// Each function wraps one request and returns plain values.

/// Pairwise feature-print distances (lower = more alike). Each image gets one print.
nonisolated func featurePrintDistances(_ images: [CGImage]) async throws -> [[Double]] {
    var prints: [FeaturePrintObservation] = []
    for image in images {
        prints.append(try await GenerateImageFeaturePrintRequest().perform(on: image, orientation: nil))
    }
    var distances = Array(repeating: Array(repeating: 0.0, count: prints.count), count: prints.count)
    for i in prints.indices {
        for j in prints.indices where j > i {
            let d = try prints[i].distance(to: prints[j])
            distances[i][j] = d
            distances[j][i] = d
        }
    }
    return distances
}

/// Vision aesthetics score (−1…1) and whether the image is a utility shot (screenshot, receipt…).
nonisolated func aesthetics(of image: CGImage) async throws -> (score: Float, isUtility: Bool) {
    let result = try await CalculateImageAestheticsScoresRequest().perform(on: image, orientation: nil)
    return (result.overallScore, result.isUtility)
}

/// Union of the salient objects, normalized 0–1 with a top-left origin, or nil if there are none.
nonisolated func salientRect(of image: CGImage) async throws -> CGRect? {
    let result = try await GenerateAttentionBasedSaliencyImageRequest().perform(on: image, orientation: nil)
    let rects = result.salientObjects.map { object in
        let box = object.boundingBox
        // Vision's normalized rects have a lower-left origin.
        return CGRect(x: box.origin.x, y: 1 - box.origin.y - box.height, width: box.width, height: box.height)
    }
    guard let first = rects.first else { return nil }
    return rects.dropFirst().reduce(first) { $0.union($1) }
}
