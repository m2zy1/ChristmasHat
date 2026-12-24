// Usage: icon <hat.svg> <output.iconset>
import AppKit

let args = CommandLine.arguments
let hat = NSImage(contentsOfFile: args[1])!
try FileManager.default.createDirectory(atPath: args[2], withIntermediateDirectories: true)
for (name, pixels) in [16, 32, 128, 256, 512].flatMap({ [("\($0)x\($0)", $0), ("\($0)x\($0)@2x", $0 * 2)] }) {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels) / 1024
    let plate = NSBezierPath(
        roundedRect: NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s), xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(
        starting: NSColor(srgbRed: 0.24, green: 0.48, blue: 0.64, alpha: 1),
        ending: NSColor(srgbRed: 0.06, green: 0.15, blue: 0.24, alpha: 1))!.draw(in: plate, angle: 90)
    hat.draw(in: NSRect(x: 172 * s, y: 257 * s, width: 680 * s, height: 510 * s))
    try rep.representation(using: .png, properties: [:])!
        .write(to: URL(fileURLWithPath: "\(args[2])/icon_\(name).png"))
}
