import AppKit

extension CGAffineTransform {
    func move(_ x: Double, _ y: Double) -> Self { concatenating(.init(translationX: x, y: y)) }
    func zoom(_ x: Double, _ y: Double) -> Self { concatenating(.init(scaleX: x, y: y)) }
    func spin(_ degrees: Double) -> Self { concatenating(.init(rotationAngle: degrees * .pi / 180)) }
}

func rgb(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
    CGColor(
        srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
        blue: Double(hex & 255) / 255, alpha: clamp(alpha))
}

/// Draws into a transparent bitmap whose y axis points down.
func render(_ width: Double, _ height: Double, scale: Double, _ body: (CGContext) -> Void) -> CGImage? {
    let w = Int((width * scale).rounded(.up)), h = Int((height * scale).rounded(.up))
    guard w > 0, h > 0,
        let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    else { return nil }
    ctx.translateBy(x: 0, y: Double(h))
    ctx.scaleBy(x: scale, y: -scale)
    ctx.interpolationQuality = .high
    body(ctx)
    return ctx.makeImage()
}

extension CGContext {
    /// Draws an image upright into (0, 0, width, height) under a transform.
    func sprite(_ image: CGImage, _ width: Double, _ height: Double, _ tr: CGAffineTransform, _ opacity: Double = 1) {
        saveGState()
        setAlpha(opacity)
        concatenate(tr)
        translateBy(x: 0, y: height)
        scaleBy(x: 1, y: -1)
        draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        restoreGState()
    }

    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ color: CGColor) {
        guard rx > 0, ry > 0 else { return }
        setFillColor(color)
        fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
    }

    func dot(_ x: Double, _ y: Double, _ r: Double, _ color: CGColor) { oval(x, y, r, r, color) }
}

/// The original SVG artwork, rasterized on demand by AppKit. Main thread only.
enum Art {
    static let styles = ["hat", "elf", "reindeer", "moon", "candy", "bunny", "pine", "pudding", "cat", "bow"]
    /// Brim center and built-in slope of each style in its 200 x 150 view box.
    static let brims: [(x: Double, y: Double, slope: Double)] = [
        (116, 106, 6), (86, 111, -8), (100, 111, 0), (90, 117, -4), (117, 110, 6),
        (100, 119, 0), (100, 124, 0), (100, 119, 0), (100, 119, 0), (100, 119, 0),
    ]

    static func source(_ name: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg", subdirectory: "Assets"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { fatalError("Missing artwork: \(name).svg") }
        return text
    }

    static func raster(_ svg: String, _ width: Double, _ height: Double, scale: Double) -> CGImage {
        guard let image = NSImage(data: Data(svg.utf8)),
            let result = render(width, height, scale: scale, { ctx in
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
                image.draw(
                    in: NSRect(x: 0, y: 0, width: width, height: height), from: .zero,
                    operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                NSGraphicsContext.restoreGraphicsState()
            })
        else { fatalError("Artwork could not be rendered") }
        return result
    }

    /// Removes elements by attribute. AppKit's SVG renderer ignores `display`.
    private static func strip(_ svg: String, _ attributes: String...) -> String {
        guard let document = try? XMLDocument(xmlString: svg) else { return svg }
        for attribute in attributes {
            for node in (try? document.nodes(forXPath: "//*[\(attribute)]")) ?? [] { node.detach() }
        }
        return document.xmlString
    }
    private static func plain(_ svg: String) -> String { strip(svg, "@id='detail'") }

    private static var hats: [String: CGImage] = [:]
    /// `pixels` is the physical width. Tiny hats lose their fine detail.
    static func hat(_ style: Int, pixels: Double) -> CGImage {
        let width = max((pixels / 8).rounded(.up) * 8, 16)
        let key = "\(style)/\(width)"
        if let image = hats[key] { return image }
        let svg = source(styles[style])
        let image = raster(width < 30 ? plain(svg) : svg, 200, 150, scale: width / 200)
        hats[key] = image
        return image
    }

    static let caps = (styles + ["penguin-gold"]).map { raster(plain(source($0)), 200, 150, scale: 1) }

    static let penguin = raster(strip(source("penguin"), "@id='cap'", "@id='calling'"), 48, 48, scale: 4)
    static let belly = raster(strip(source("penguin-slide"), "@id='cap'"), 64, 48, scale: 4)
    static let calling = raster(strip(source("penguin"), "@id='cap'", "@class='rest'"), 48, 48, scale: 4)

    static let sleigh = raster(source("sleigh"), 300, 110, scale: 3)
    /// Santa looks back over his shoulder for the penguin.
    static let glance = raster(
        source("sleigh")
            .replacingOccurrences(
                of: #"id="santa-head""#, with: #"transform="translate(130 0) scale(-1 1) rotate(-12 65 35)""#)
            .replacingOccurrences(
                of: #"id="santa-arm""#, with: #"transform="translate(128 0) scale(-1 1) rotate(22 80 55)""#),
        300, 110, scale: 3)

    static let banner: CGImage = {
        let sleigh = source("sleigh")
        let inner = sleigh[sleigh.index(after: sleigh.firstIndex(of: ">")!)...]
            .replacingOccurrences(of: "</svg>", with: "")
        return raster(
            source("panel").replacingOccurrences(of: "<!-- sleigh -->", with: inner), 448, 120, scale: 3)
    }()

    static let flake = render(16, 16, scale: 1) { $0.dot(8, 8, 7.5, rgb(0xf4faff)) }!
}
