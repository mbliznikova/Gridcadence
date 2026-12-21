import CoreImage
import Testing
@testable import Gridcadence

private func solid(_ color: CIColor, _ rect: CGRect) -> CIImage {
    CIImage(color: color).cropped(to: rect)
}

struct ColorMetricsTests {
    @Test func solidRed() throws {
        let image = solid(CIColor(red: 1, green: 0, blue: 0), CGRect(x: 0, y: 0, width: 40, height: 40))
        #expect(abs(brightness(of: image) - 0.2126) < 0.01)

        let colors = dominantColors(of: image)
        let main = try #require(colors.first)
        #expect(min(main.h, 360 - main.h) < 2)
        #expect(main.s > 0.95 && main.b > 0.95)
    }

    @Test func blackAndWhiteSplitGivesTwoColors() {
        let image = solid(.black, CGRect(x: 0, y: 0, width: 20, height: 40))
            .composited(over: solid(.white, CGRect(x: 0, y: 0, width: 40, height: 40)))
        let colors = dominantColors(of: image)
        #expect(colors.count == 2)
        #expect(Set(colors.map { $0.b > 0.5 }) == [true, false])
        // CIKMeans alpha is the cluster weight (checked on iOS 27 / macOS 27).
        for color in colors {
            #expect(abs((color.weight ?? -1) - 0.5) < 0.05)
        }
    }

    @Test(arguments: [
        (HSB(h: 0, s: 0, b: 0.05), "black"),
        (HSB(h: 0, s: 0, b: 1), "white"),
        (HSB(h: 0, s: 0.05, b: 0.75), "light gray"),
        (HSB(h: 0, s: 0, b: 0.5), "gray"),
        (HSB(h: 0, s: 0, b: 0.3), "dark gray"),
        (HSB(h: 0, s: 1, b: 1), "red"),
        (HSB(h: 350, s: 0.9, b: 0.8), "red"),
        (HSB(h: 220, s: 0.8, b: 0.8), "blue"),
        (HSB(h: 120, s: 0.7, b: 0.3), "dark green"),
        (HSB(h: 30, s: 0.3, b: 0.9), "beige"),
        (HSB(h: 30, s: 0.8, b: 0.3), "brown"),
        (HSB(h: 320, s: 0.3, b: 0.9), "pale pink"),
    ])
    func colorNames(color: HSB, name: String) {
        #expect(colorName(color) == name)
    }

    @Test func paletteDistances() {
        let red = HSB(h: 0, s: 1, b: 1), cyan = HSB(h: 180, s: 1, b: 1)
        let black = HSB(h: 0, s: 0, b: 0), white = HSB(h: 0, s: 0, b: 1)
        #expect(paletteDistance([red, white], [red, white]) == 0)
        #expect(abs(paletteDistance([black], [white]) - 1) < 1e-9)
        #expect(abs(paletteDistance([red], [cyan]) - 2) < 1e-9)
        // A small share of a far color counts for little.
        var mostlyRed = red; mostlyRed.weight = 0.9
        var bitOfCyan = cyan; bitOfCyan.weight = 0.1
        #expect(paletteDistance([mostlyRed, bitOfCyan], [red]) < paletteDistance([cyan], [red]))
    }

    @Test func hsbConversion() {
        #expect(hsb(r: 0, g: 0, b: 1) == HSB(h: 240, s: 1, b: 1))
        #expect(hsb(r: 0.5, g: 0.5, b: 0.5) == HSB(h: 0, s: 0, b: 0.5))
    }
}
