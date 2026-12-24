import AppKit
import QuartzCore

struct Options: Equatable {
    var desktop = true, dock = true, menuBar = true
    var santa = true, snow = true, drift = true, penguin = true

    var anyArea: Bool { desktop || dock || menuBar }

    private static let keys: [(String, WritableKeyPath<Options, Bool>)] = [
        ("desktop", \.desktop), ("dock", \.dock), ("menuBar", \.menuBar),
        ("santa", \.santa), ("snow", \.snow), ("drift", \.drift), ("penguin", \.penguin),
    ]
    static func load() -> Options {
        var result = Options()
        for (key, path) in keys {
            if let saved = UserDefaults.standard.object(forKey: key) as? Bool { result[keyPath: path] = saved }
        }
        return result
    }
    func save() {
        for (key, path) in Self.keys { UserDefaults.standard.set(self[keyPath: path], forKey: key) }
    }
}

/// Owns one decoration session: scanning, the intro and the steady state.
final class Engine: NSObject, ObservableObject {
    enum State: Equatable {
        case idle, needsPermission, searching
        case running(desktop: Int?, dock: Int?, menuBar: Int?)
    }

    @Published private(set) var state = State.idle
    @Published var options = Options.load() {
        didSet {
            guard options != oldValue else { return }
            options.save()
            update()
        }
    }

    private var locator: Locator?
    private var frame: Frame?
    private var seed = Seed()
    private var delivery = false
    private var epoch: CFTimeInterval = 0
    private var stages: [Stage] = []
    private var routes: [Route] = []
    private var introEnd = 0.0
    private var skating: SkateScene?
    private var link: CADisplayLink?
    private var landed = false

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(spaceChanged),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    func toggle() { state == .idle ? start() : stop() }

    private func start() {
        guard options.anyArea else { return }
        seed = Seed()
        delivery = options.santa
        if AXIsProcessTrusted() {
            state = .searching
        } else {
            state = .needsPermission
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue()
            AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        }
        let locator = Locator()
        self.locator = locator
        locator.start { [weak self] in self?.receive($0) }
    }

    func stop() {
        locator?.stop()
        locator = nil
        link?.invalidate()
        link = nil
        stages.forEach { $0.close() }
        stages = []
        frame = nil
        skating = nil
        landed = false
        state = .idle
    }

    private var time: Double { CACurrentMediaTime() - epoch }

    private func receive(_ next: Frame) {
        if frame == nil {
            buildStages()
            epoch = CACurrentMediaTime()
        }
        frame = next
        update()
    }

    private func buildStages() {
        stages.forEach { $0.close() }
        let bounds = displayBounds()
        stages = bounds.map { rect in
            let screen = NSScreen.screens.first {
                let number = $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
                return number.map { CGDisplayBounds($0.uint32Value) == rect } ?? false
            }
            return Stage(bounds: rect, scale: Double(screen?.backingScaleFactor ?? 2))
        }
        routes = Route.itinerary(bounds)
        introEnd = Route.introEnd(delivery: delivery, screens: bounds)
        landed = false
        link?.invalidate()
        link = nil
        spaceChanged()
    }

    @objc private func screensChanged() {
        guard frame != nil, displayBounds() != stages.map(\.bounds) else { return }
        // Do not replay the show on a new arrangement.
        epoch = min(epoch, CACurrentMediaTime() - Route.introEnd(delivery: delivery, screens: displayBounds()))
        skating = nil
        buildStages()
        update()
    }

    /// A display whose menu bar window is gone is showing a full-screen app.
    @objc private func spaceChanged() {
        guard !stages.isEmpty else { return }
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let level = Int(CGWindowLevelForKey(.mainMenuWindow))
        let bars = info.filter { $0[kCGWindowLayer as String] as? Int == level }
            .compactMap { $0[kCGWindowBounds as String] as? NSDictionary }
            .compactMap { CGRect(dictionaryRepresentation: $0) }
        for stage in stages {
            stage.setFrontVisible(bars.isEmpty || bars.contains { $0.intersects(stage.bounds) })
        }
    }

    private func stage(at point: CGPoint) -> Int? { stages.firstIndex { $0.bounds.contains(point) } }

    /// Applies a new scan or a changed option.
    private func update() {
        guard let frame else { return }
        guard options.anyArea else { return stop() }
        state = .running(
            desktop: options.desktop ? frame.desktop.count : nil,
            dock: options.dock ? frame.dock.count : nil,
            menuBar: options.menuBar ? frame.menuBar.count : nil)
        draw(layout: true)
        let animating = time < introEnd || skatingBar != nil
        if animating, link == nil {
            let bar = skatingBar?.center
            let screen = NSScreen.screens.first { s in
                bar.map { s.frame.minX <= $0.x && $0.x < s.frame.maxX } ?? false
            } ?? NSScreen.main ?? NSScreen.screens.first
            link = screen?.displayLink(target: self, selector: #selector(tick))
            link?.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link?.add(to: .main, forMode: .common)
        } else if !animating, link != nil {
            link?.invalidate()
            link = nil
        }
    }

    @objc private func tick() { draw(layout: false) }

    private var snowBar: CGRect? { options.dock && options.drift ? frame?.bar : nil }
    private var skatingBar: CGRect? {
        guard options.penguin, let bar = snowBar, bar.width >= 100 * Stage.bankScale(bar) else { return nil }
        return bar
    }

    private func draw(layout: Bool) {
        guard let frame else { return }
        let time = self.time
        let falling = time < introEnd
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        // Once every hat has landed, only a new layout moves them again.
        if falling || layout || !landed {
            var kept = [Set<String>](repeating: [], count: stages.count)
            let groups = [
                (options.desktop, true, frame.desktop), (options.dock, false, frame.dock),
                (options.menuBar, false, frame.menuBar),
            ]
            for (enabled, onDesktop, hats) in groups where enabled {
                for hat in hats {
                    guard let i = stage(at: hat.center) else { continue }
                    kept[i].insert(hat.id)
                    let pose = Pose(
                        hat, screenTop: stages[i].bounds.minY, time: time, seed: seed,
                        route: delivery ? routes[i] : nil)
                    stages[i].place(hat, pose, seed: seed, onDesktop: onDesktop)
                }
            }
            for (i, stage) in stages.enumerated() {
                stage.removeHats(except: kept[i])
                stage.raiseIcons(falling && delivery)
            }
            landed = !falling
        }

        let growth = clamp(time / introEnd)
        let toss = skating?.intro?.toss
        for (i, stage) in stages.enumerated() {
            if delivery, falling || layout {
                let looking = toss.map { time - $0 >= -0.52 && time - $0 < 0.24 } ?? false
                stage.drawSleigh(routes[i], time: time, looking: looking)
            }
            if layout || falling {
                stage.drawBank(snowBar.flatMap { stage.bounds.contains($0.center) ? $0 : nil }, growth: growth)
            }
            let reveal = delivery ? routes[i].release(stage.bounds.minX)...routes[i].release(stage.bounds.maxX) : nil
            stage.setSnow(options.snow && (delivery || !falling), seed: seed, epoch: epoch, reveal: reveal)
        }

        let host = skatingBar.flatMap { stage(at: $0.center) }
        if let bar = skatingBar, let host {
            if skating == nil {
                skating = SkateScene(
                    intro: delivery && falling
                        ? .init(leg: routes[host], screen: stages[host].bounds) : nil)
            }
            let scene = skating!.frame(
                bar: bar, scale: Stage.bankScale(bar), time: time, seed: seed, growth: growth)
            stages[host].drawPenguin(scene, bar: bar, growth: growth)
        } else {
            skating = nil
        }
        if layout {
            for (i, stage) in stages.enumerated() where i != host {
                stage.drawPenguin(nil, bar: .zero, growth: 0)
            }
        }
    }
}
