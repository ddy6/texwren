// Scripts/build.sh renders the app icon from source using macOS system fonts.
import Foundation
import CoreGraphics
import CoreText
import ImageIO

@main
enum IconGenerator {
    static let rgb = CGColorSpace(name: CGColorSpace.sRGB)!

    static func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: rgb, components: [r / 255, g / 255, b / 255, a])!
    }

    static func render(_ n: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8,
                            bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                        CGBitmapInfo.byteOrder32Big.rawValue)!
        let scale = CGFloat(n) / 1024
        ctx.scaleBy(x: scale, y: scale)
        let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                          cornerWidth: 185, cornerHeight: 185, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -11 * scale), blur: 22 * scale,
                      color: color(2, 29, 45, 0.30))
        ctx.addPath(tile)
        ctx.setFillColor(color(10, 70, 77))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.addPath(tile)
        ctx.clip()
        let sea = CGGradient(colorsSpace: rgb, colors: [color(12, 138, 132), color(7, 91, 100),
                                                       color(6, 46, 66)] as CFArray,
                             locations: [0, 0.48, 1])!
        ctx.drawLinearGradient(sea, start: CGPoint(x: 236, y: 924), end: CGPoint(x: 756, y: 100),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.addPath(tile)
        ctx.setLineWidth(8)
        ctx.setStrokeColor(color(205, 255, 244, 0.2))
        ctx.strokePath()

        let font = CTFontCreateWithName("Georgia-BoldItalic" as CFString, 620, nil)
        var letter: UniChar = 84
        var glyph: CGGlyph = 0
        precondition(CTFontGetGlyphsForCharacters(font, &letter, &glyph, 1))
        let t = CTFontCreatePathForGlyph(font, glyph, nil)!
        let bounds = t.boundingBoxOfPath
        ctx.saveGState()
        ctx.translateBy(x: 523 - bounds.midX, y: 790 - bounds.maxY)
        ctx.addPath(t)
        ctx.setFillColor(color(255, 253, 242))
        ctx.fillPath()
        ctx.restoreGState()

        let wave = CGMutablePath()
        wave.move(to: CGPoint(x: 218, y: 238))
        wave.addCurve(to: CGPoint(x: 497, y: 301), control1: CGPoint(x: 305, y: 343),
                      control2: CGPoint(x: 393, y: 346))
        wave.addCurve(to: CGPoint(x: 812, y: 351), control1: CGPoint(x: 602, y: 255),
                      control2: CGPoint(x: 710, y: 235))
        wave.addCurve(to: CGPoint(x: 491, y: 235), control1: CGPoint(x: 743, y: 201),
                      control2: CGPoint(x: 602, y: 187))
        wave.addCurve(to: CGPoint(x: 218, y: 238), control1: CGPoint(x: 396, y: 275),
                      control2: CGPoint(x: 312, y: 300))
        wave.closeSubpath()
        ctx.addPath(wave)
        ctx.setFillColor(color(108, 232, 206))
        ctx.fillPath()
        return ctx.makeImage()!
    }

    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw NSError(domain: "IconGenerator", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Supply one output .icns path."
            ])
        }
        // Each ICNS chunk consists of a four-byte type, big-endian size, and payload.
        func chunk(_ type: String, _ contents: Data) -> Data {
            let size = UInt32(contents.count + 8).bigEndian
            return Data(type.utf8) + withUnsafeBytes(of: size) { Data($0) } + contents
        }
        let sizes = [("is32", 16), ("il32", 32), ("ic07", 128), ("ic08", 256), ("ic09", 512),
                     ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512), ("ic10", 1024)]
        var entries = Data()
        for (id, side) in sizes {
            let image = render(side)
            // For small 1x icons, Finder expects planar RGB with a separate alpha mask.
            if id == "is32" || id == "il32" {
                let bytes = image.dataProvider!.data! as Data
                let alpha = stride(from: 3, to: bytes.count, by: 4).map { bytes[$0] }
                var rgbPlanes = Data()
                for c in 0..<3 {
                    for i in stride(from: 0, to: alpha.count, by: 128) {
                        // A PackBits literal packet containing exactly 128 samples.
                        rgbPlanes.append(127)
                        for j in i..<(i + 128) {
                            let a = Int(alpha[j])
                            let v = Int(bytes[j * 4 + c])
                            rgbPlanes.append(UInt8(clamping: (255 * v + a / 2) / max(a, 1)))
                        }
                    }
                }
                entries.append(chunk(id, rgbPlanes))
                entries.append(chunk(side == 16 ? "s8mk" : "l8mk", Data(alpha)))
                continue
            }
            let png = NSMutableData()
            let output = CGImageDestinationCreateWithData(png, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(output, image, nil)
            precondition(CGImageDestinationFinalize(output))
            entries.append(chunk(id, png as Data))
        }
        let icon = chunk("icns", entries)
        let source = CGImageSourceCreateWithData(icon as CFData, nil)!
        precondition(CGImageSourceGetCount(source) == sizes.count)
        for i in 0..<sizes.count {
            precondition(CGImageSourceCreateImageAtIndex(source, i, nil) != nil)
        }
        try icon.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
    }
}
