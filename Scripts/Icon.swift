// Scripts/build.sh packages a full-bleed square PNG as a macOS icon.
import Foundation
import CoreGraphics
import ImageIO

@main
enum IconGenerator {
    static let rgb = CGColorSpace(name: CGColorSpace.sRGB)!

    static func render(_ artwork: CGImage, at n: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8,
                            bytesPerRow: n * 4, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                        CGBitmapInfo.byteOrder32Big.rawValue)!
        let scale = CGFloat(n) / 1024
        ctx.scaleBy(x: scale, y: scale)
        let frame = CGRect(x: 100, y: 100, width: 824, height: 824)
        let tile = CGPath(roundedRect: frame, cornerWidth: 185, cornerHeight: 185, transform: nil)
        // Cast the shadow from the clipped artwork, without adding a background tint.
        let shadow = CGColor(colorSpace: rgb, components: [CGFloat(2) / 255, CGFloat(29) / 255,
                                                         CGFloat(45) / 255, 0.30])!
        ctx.setShadow(offset: CGSize(width: 0, height: -11 * scale), blur: 22 * scale,
                      color: shadow)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.saveGState()
        ctx.addPath(tile)
        ctx.clip()
        ctx.interpolationQuality = .high
        ctx.draw(artwork, in: frame)
        ctx.restoreGState()
        ctx.endTransparencyLayer()
        return ctx.makeImage()!
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("make-icon: \(message)\n".utf8))
        exit(1)
    }

    static func main() {
        guard CommandLine.arguments.count == 3 else {
            fail("Supply an input PNG and an output .icns path.")
        }
        let input = URL(fileURLWithPath: CommandLine.arguments[1])
        let destination = URL(fileURLWithPath: CommandLine.arguments[2])
        guard let png = CGImageSourceCreateWithURL(input as CFURL, nil),
              CGImageSourceGetType(png) as String? == "public.png",
              let artwork = CGImageSourceCreateImageAtIndex(png, 0, nil),
              artwork.width == artwork.height else {
            fail("Expected a readable square PNG at \(input.path).")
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
            let image = render(artwork, at: side)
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
        do {
            try icon.write(to: destination, options: .atomic)
        } catch {
            fail(error.localizedDescription)
        }
    }
}
