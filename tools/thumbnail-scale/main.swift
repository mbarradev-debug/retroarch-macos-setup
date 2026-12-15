// Scale a screenshot to a fixed display size (e.g. 640x480 for a 4:3 screen) the way the original
// screen showed it: first a nearest-neighbour enlargement by a whole number (pixels stay sharp and
// equal), then one smooth reduction to the final size. Nothing is cropped.
//
//   thumbnail-scale <input.png> <output.png> <width> <height>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("thumbnail-scale: \(message)\n".data(using: .utf8)!)
    exit(1)
}

let args = CommandLine.arguments
guard args.count == 5, let outW = Int(args[3]), let outH = Int(args[4]), outW > 0, outH > 0 else {
    fail("usage: thumbnail-scale <input.png> <output.png> <width> <height>")
}
guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fail("cannot read \(args[1])") }

func context(_ w: Int, _ h: Int) -> CGContext {
    guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fail("no context") }
    return c
}

// Whole-number enlargement so the image is at least as big as the output in both directions.
let factor = max(1, Int(ceil(max(Double(outW) / Double(image.width), Double(outH) / Double(image.height)))))
let big = context(image.width * factor, image.height * factor)
big.interpolationQuality = .none
big.draw(image, in: CGRect(x: 0, y: 0, width: big.width, height: big.height))
guard let enlarged = big.makeImage() else { fail("enlarge failed") }

let out = context(outW, outH)
out.interpolationQuality = .high
out.draw(enlarged, in: CGRect(x: 0, y: 0, width: outW, height: outH))
guard let result = out.makeImage(),
      let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL,
                                                 UTType.png.identifier as CFString, 1, nil) else { fail("cannot write \(args[2])") }
CGImageDestinationAddImage(dest, result, nil)
if !CGImageDestinationFinalize(dest) { fail("cannot write \(args[2])") }
