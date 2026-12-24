import AppKit
import QuartzCore

/// A transparent, click-through window covering one display.
final class OverlayWindow: NSWindow {
    let root = CALayer()

    init(bounds: CGRect, level: NSWindow.Level, overFullScreen: Bool) {
        // Quartz measures y down from the top of the primary display.
        let primary = CGDisplayBounds(CGMainDisplayID()).height
        let frame = NSRect(x: bounds.minX, y: primary - bounds.maxY, width: bounds.width, height: bounds.height)
        super.init(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        animationBehavior = .none
        self.level = level
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if overFullScreen { collectionBehavior.insert(.fullScreenAuxiliary) }
        let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
        // AppKit resets the geometry of a view's own layer, so flip a child.
        let host = CALayer()
        root.isGeometryFlipped = true
        root.masksToBounds = true
        root.frame = CGRect(origin: .zero, size: frame.size)
        host.addSublayer(root)
        view.layer = host
        view.wantsLayer = true
        contentView = view
        setFrame(frame, display: false)
        orderFrontRegardless()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // Keep the exact frame, including the area under the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private func layer(in parent: CALayer, z: CGFloat) -> CALayer {
    let layer = CALayer()
    layer.anchorPoint = .zero
    layer.zPosition = z
    parent.addSublayer(layer)
    return layer
}

/// All decorations on one display.
final class Stage {
    let bounds: CGRect
    let scale: Double
    private let icons: OverlayWindow
    private let front: OverlayWindow
    private var weather: OverlayWindow?
    private var hats: [String: (layer: CALayer, style: Int, width: Double)] = [:]
    private let bank, bird, cap, sleigh: CALayer
    private var drawnBank: (CGRect, Double)?

    private static let deskLevel = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    private static let frontLevel = NSWindow.Level(NSWindow.Level.statusBar.rawValue + 1)

    init(bounds: CGRect, scale: Double) {
        self.bounds = bounds
        self.scale = scale
        icons = OverlayWindow(bounds: bounds, level: Self.deskLevel, overFullScreen: false)
        front = OverlayWindow(bounds: bounds, level: Self.frontLevel, overFullScreen: false)
        bank = layer(in: front.root, z: 1)
        bird = layer(in: front.root, z: 2)
        cap = layer(in: front.root, z: 3)
        sleigh = layer(in: front.root, z: 4)
    }

    func close() {
        icons.close()
        front.close()
        weather?.close()
    }

    /// Falling hats stay visible above app windows until they land.
    func raiseIcons(_ raised: Bool) {
        let level = raised ? Self.frontLevel : Self.deskLevel
        if icons.level != level { icons.level = level }
    }

    /// The Dock and menu bar are gone in full screen, so their hats go too.
    func setFrontVisible(_ visible: Bool) {
        front.root.isHidden = !visible
    }

    // MARK: Hats

    func removeHats(except kept: Set<String>) {
        for (id, entry) in hats where !kept.contains(id) {
            entry.layer.removeFromSuperlayer()
            hats[id] = nil
        }
    }

    func place(_ hat: Hat, _ pose: Pose, seed: Seed, onDesktop: Bool) {
        let style = hats[hat.id]?.style ?? Int(seed.hash(hat.id + "/style") % UInt64(Art.styles.count))
        let brim = Art.brims[style]
        let layer: CALayer
        if let known = hats[hat.id] {
            layer = known.layer
        } else {
            layer = CALayer()
            layer.anchorPoint = CGPoint(x: brim.x / 200, y: brim.y / 150)
            layer.minificationFilter = .trilinear
            layer.allowsEdgeAntialiasing = true
            (onDesktop ? icons : front).root.addSublayer(layer)
        }
        if hats[hat.id]?.width != hat.width {
            layer.contents = Art.hat(style, pixels: hat.width * scale)
            layer.bounds = CGRect(x: 0, y: 0, width: hat.width, height: hat.height)
            hats[hat.id] = (layer, style, hat.width)
        }
        layer.isHidden = pose.scale <= 0
        layer.position = CGPoint(x: pose.x - bounds.minX, y: pose.y - bounds.minY)
        layer.setAffineTransform(CGAffineTransform.identity.zoom(pose.scale, pose.scale).spin(pose.angle - brim.slope))
    }

    // MARK: Sleigh

    func drawSleigh(_ route: Route?, time: Double, looking: Bool) {
        guard let route, time >= route.start, time < route.start + route.duration else {
            sleigh.contents = nil
            return
        }
        let at = route.sack(time), s = route.scale
        let trail = (route.width + 300 * s) / route.duration / 1.8 + 30 * s
        let origin = CGPoint(x: at.x - trail, y: at.y - 48 * s)
        let size = CGSize(width: trail + 280 * s, height: 180 * s)
        guard CGRect(origin: origin, size: size).intersects(bounds) else {
            sleigh.contents = nil
            return
        }
        sleigh.contents = render(size.width, size.height, scale: scale) { ctx in
            for i in 0..<30 {
                let n = Double(i)
                let age = (time * 1.8 + n / 30).truncatingRemainder(dividingBy: 1)
                let p = route.sack(time - age / 1.8)
                let x = p.x - origin.x
                let y = p.y - origin.y + s * (36 + age * (18 + 26 * sin(n * 7)))
                let r = s * (1 - age) * (i % 4 == 0 ? 3.6 : 1.9)
                if r < 0.25 { continue }
                let c = rgb(0xffe483, 1 - age)
                ctx.dot(x, y, r, c)
                if i % 4 == 0 {
                    ctx.fill([
                        CGRect(x: x - r * 2, y: y - r * 0.35, width: r * 4, height: r * 0.7),
                        CGRect(x: x - r * 0.35, y: y - r * 2.5, width: r * 0.7, height: r * 5),
                    ])
                }
            }
            let tr = CGAffineTransform.identity.zoom(s, s)
                .move(at.x - origin.x - 26 * s, at.y - origin.y - 45 * s)
            ctx.sprite(looking ? Art.glance : Art.sleigh, 300, 110, tr)
        }
        sleigh.frame = CGRect(
            x: origin.x - bounds.minX, y: origin.y - bounds.minY, width: size.width, height: size.height)
    }

    // MARK: Snow on the Dock

    static func bankScale(_ bar: CGRect) -> Double { clamp(bar.height / 44, 0.6, 2) }

    func drawBank(_ bar: CGRect?, growth: Double) {
        guard let bar, growth > 0 else {
            bank.contents = nil
            drawnBank = nil
            return
        }
        if let drawnBank, drawnBank == (bar, growth) { return }
        drawnBank = (bar, growth)
        let s = Self.bankScale(bar)
        // Follow the rounded corners of the Dock and taper off along them.
        let radius = bar.height * 0.32
        let above = (16 * s).rounded(.up)
        let height = above + radius + 3 * s
        bank.contents = render(bar.width, height, scale: scale) { ctx in
            func edge(_ x: Double) -> (drop: Double, taper: Double) {
                let d = min(x, bar.width - x)
                if d >= radius { return (0, 1) }
                return (radius - (radius * radius - pow(radius - d, 2)).squareRoot(), ease(d / radius))
            }
            let xs = stride(from: 0, through: bar.width, by: 2).map { $0 } + [bar.width]
            for (offset, hex) in [(2.0, UInt32(0x94c7eb)), (0, 0xe0f4ff), (-2, 0xffffff)] {
                ctx.beginPath()
                for (i, x) in xs.enumerated() {
                    let e = edge(x)
                    let y = above + e.drop + (offset - snowDepth(x / s) * growth) * e.taper * s
                    i == 0 ? ctx.move(to: CGPoint(x: x, y: y)) : ctx.addLine(to: CGPoint(x: x, y: y))
                }
                for x in xs.reversed() {
                    let e = edge(x)
                    ctx.addLine(to: CGPoint(x: x, y: above + e.drop + offset * e.taper * s))
                }
                ctx.closePath()
                ctx.setFillColor(rgb(hex, min(growth, 0.96)))
                ctx.fillPath()
            }
        }
        bank.frame = CGRect(
            x: bar.minX - bounds.minX, y: bar.minY - above - bounds.minY, width: bar.width, height: height)
    }

    // MARK: Penguin

    func drawPenguin(_ scene: (Skater, SkateScene.LooseCap?)?, bar: CGRect, growth: Double) {
        guard let (pose, loose) = scene else {
            bird.contents = nil
            cap.contents = nil
            return
        }
        let s = Self.bankScale(bar)
        let width = 88 * s, height = 116 * s
        let x = pose.x * s
        // Snap to whole pixels, then draw the remainder inside the bitmap.
        let left = ((bar.minX + x - width / 2) * scale).rounded(.down) / scale
        bird.contents = render(width, height, scale: scale) {
            pose.draw($0, bar.minX + x - left, height + pose.y * s * growth, s)
        }
        bird.frame = CGRect(
            x: left - bounds.minX, y: bar.minY - height - bounds.minY, width: width, height: height)
        guard let loose else {
            cap.contents = nil
            return
        }
        let size = 84 * s
        cap.contents = render(size, size, scale: scale) {
            pose.cap.loose($0, size: size, s * loose.zoom, angle: loose.angle, facing: pose.facing)
        }
        cap.frame = CGRect(
            x: loose.x - size / 2 - bounds.minX, y: loose.y - size / 2 - bounds.minY, width: size, height: size)
    }

    // MARK: Snowfall

    /// The window server plays these animations; the app draws nothing.
    /// `reveal` uncovers the snow from left to right behind the sleigh.
    func setSnow(_ on: Bool, seed: Seed, epoch: CFTimeInterval, reveal: ClosedRange<Double>?) {
        guard on else {
            weather?.close()
            weather = nil
            return
        }
        guard weather == nil else { return }
        let window = OverlayWindow(bounds: bounds, level: Self.frontLevel, overFullScreen: true)
        weather = window
        let w = bounds.width, h = bounds.height, now = CACurrentMediaTime()
        let field = CALayer()
        field.anchorPoint = .zero
        field.bounds = CGRect(x: 0, y: 0, width: w, height: h)
        field.masksToBounds = true
        window.root.addSublayer(field)

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.duration = 0.55
        field.add(fade, forKey: "fade")
        if let reveal, now < epoch + reveal.upperBound {
            let sweep = CABasicAnimation(keyPath: "bounds.size.width")
            sweep.fromValue = 0
            sweep.toValue = w
            sweep.beginTime = epoch + reveal.lowerBound
            sweep.duration = max(reveal.upperBound - reveal.lowerBound, 0.01)
            sweep.fillMode = .backwards
            field.add(sweep, forKey: "reveal")
        }
        for i in 0..<Int(clamp(w * h / 16000, 24, 600)) {
            let bits = seed.hash("flake/\(bounds.minX)/\(i)")
            let depth = unit(bits, 0)
            let radius = 1 + 2.2 * depth
            let flake = CALayer()
            flake.contents = Art.flake
            flake.bounds = CGRect(x: 0, y: 0, width: 2 * radius, height: 2 * radius)
            flake.opacity = Float((95 + depth * 145) / 255)
            func loop(_ key: String, _ from: Double, _ to: Double, _ duration: Double, at u: Double) -> CABasicAnimation {
                let a = CABasicAnimation(keyPath: key)
                a.fromValue = from
                a.toValue = to
                a.duration = duration
                a.beginTime = now
                a.timeOffset = u * duration
                a.repeatCount = .infinity
                a.isRemovedOnCompletion = false
                flake.add(a, forKey: key)
                return a
            }
            _ = loop("position.y", -4, h + 4, (h + 8) / (32 + depth * 65), at: Double(bits >> 16 & 65535) / 65535)
            _ = loop("position.x", -4, w + 4, (w + 8) / 7, at: Double(bits >> 32) / Double(UInt32.max))
            // Half a period each way with easing is a close match for a sine.
            let amplitude = 14 + depth * 25
            let half = Double.pi / (0.55 + depth * 0.4)
            let wind = CABasicAnimation(keyPath: "transform.translation.x")
            wind.fromValue = -amplitude
            wind.toValue = amplitude
            wind.duration = half
            wind.autoreverses = true
            wind.timingFunction = CAMediaTimingFunction(controlPoints: 0.37, 0, 0.63, 1)
            wind.beginTime = now
            wind.timeOffset = unit(bits, 8) * 2 * half
            wind.repeatCount = .infinity
            wind.isRemovedOnCompletion = false
            flake.add(wind, forKey: "wind")
            field.addSublayer(flake)
        }
    }
}
