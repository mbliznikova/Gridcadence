import CoreGraphics
import ImageIO
import Testing
@testable import Gridcadence

/// Draws in top-left coordinates and returns the image.
private func drawImage(width: Int, height: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    draw(context)
    return context.makeImage()!
}

private func fill(_ context: CGContext, _ rect: CGRect, _ rgb: (CGFloat, CGFloat, CGFloat)) {
    context.setFillColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
    context.fill(rect)
}

/// A profile screenshot: header with avatar and text bars, 3 full rows of 100×133 cells with 2 px gaps,
/// then a partial row cut off by the bottom edge.
private let cellW = 100, cellH = 133, gap = 2, gridTop = 160, fullRows = 3
private let screenW = 3 * cellW + 2 * gap

private func syntheticScreenshot(background: CGFloat) -> CGImage {
    let height = gridTop + fullRows * (cellH + gap) + 60
    return drawImage(width: screenW, height: height) { ctx in
        fill(ctx, CGRect(x: 0, y: 0, width: screenW, height: height), (background, background, background))
        fill(ctx, CGRect(x: 20, y: 20, width: 60, height: 60), (0.9, 0.3, 0.4))   // avatar
        fill(ctx, CGRect(x: 100, y: 30, width: 150, height: 12), (0.5, 0.5, 0.5)) // name
        fill(ctx, CGRect(x: 20, y: 100, width: 260, height: 10), (0.3, 0.3, 0.3)) // bio
        for row in 0...fullRows {
            for col in 0..<3 {
                let shade = CGFloat(row * 3 + col) / 15
                fill(ctx, CGRect(x: col * (cellW + gap), y: gridTop + row * (cellH + gap), width: cellW, height: cellH),
                     (0.2 + shade, 0.6 - shade / 2, 0.4))
            }
        }
    }
}

struct CellCropperTests {
    @Test(arguments: [1.0, 0.0])
    func detectsFullRowsOfSyntheticGrid(background: CGFloat) {
        let rects = detectCellRects(in: syntheticScreenshot(background: background))
        var expected: [CGRect] = []
        for row in 0..<fullRows {
            for col in 0..<3 {
                expected.append(CGRect(x: col * (cellW + gap), y: gridTop + row * (cellH + gap), width: cellW, height: cellH))
            }
        }
        #expect(rects == expected)
    }

    @Test func fixtureScreenshotsHaveExpectedCellCount() throws {
        for fixture in try loadCases() {
            let url = try #require(fixture.gridScreenshot, "\(fixture.id): grid screenshot missing")
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(detectCellRects(in: image).count == fixture.expectedCells, "\(fixture.id)")
        }
    }

    @Test func cropReturnsTheRect() throws {
        let image = syntheticScreenshot(background: 1)
        let cell = try #require(crop(image, to: CGRect(x: 102, y: 160, width: 100, height: 133)))
        #expect(cell.width == 100 && cell.height == 133)
    }

    @Test func centerCropOfSquareKeepsFullHeight() {
        #expect(centerCropRect(size: CGSize(width: 300, height: 300), aspect: 4.0 / 3.0)
                == CGRect(x: 37.5, y: 0, width: 225, height: 300))
    }

    @Test func centerCropOfTallImageKeepsFullWidth() {
        #expect(centerCropRect(size: CGSize(width: 300, height: 600), aspect: 4.0 / 3.0)
                == CGRect(x: 0, y: 100, width: 300, height: 400))
    }

    @Test func fractionInsideCases() {
        let rect = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(fractionInside(rect, CGRect(x: 5, y: 0, width: 10, height: 10)) == 0.5)
        #expect(fractionInside(rect, CGRect(x: 0, y: 0, width: 20, height: 20)) == 1)
        #expect(fractionInside(rect, CGRect(x: 50, y: 50, width: 5, height: 5)) == 0)
        #expect(fractionInside(.zero, rect) == 0)
    }

    @Test func maskCornersHidesTopRightIcon() throws {
        let image = drawImage(width: 100, height: 100) { ctx in
            fill(ctx, CGRect(x: 0, y: 0, width: 100, height: 100), (1, 0, 0))
            fill(ctx, CGRect(x: 84, y: 2, width: 14, height: 14), (0, 0, 1)) // "reel" icon
        }
        let masked = try #require(maskCorners(image))
        let pixels = try #require(RGBAPixels(masked))
        let icon = pixels.rgb(90, 8)
        #expect(icon.0 > 200 && icon.2 < 30)
        #expect(pixels.rgb(5, 95) == (255, 0, 0))
    }
}
