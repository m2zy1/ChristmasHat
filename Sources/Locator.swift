import AppKit
import ApplicationServices

/// One snapshot of every icon that can wear a hat.
struct Frame {
    var desktop: [Hat] = []
    var dock: [Hat] = []
    var menuBar: [Hat] = []
    /// The visible Dock panel, when it lies along the bottom of a display.
    var bar: CGRect?
}

func displayBounds() -> [CGRect] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var count: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &count)
    return ids.prefix(Int(count)).filter { CGDisplayMirrorsDisplay($0) == kCGNullDirectDisplay }
        .map(CGDisplayBounds).sorted { ($0.minX, $0.minY) < ($1.minX, $1.minY) }
}

private struct Element {
    let ref: AXUIElement

    init(_ ref: AXUIElement) { self.ref = ref }
    init(pid: pid_t) {
        ref = AXUIElementCreateApplication(pid)
        // A hung app must not hold up everyone else's hats.
        AXUIElementSetMessagingTimeout(ref, 0.25)
    }

    func value(_ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(ref, key as CFString, &result) == .success ? result : nil
    }
    func string(_ key: String) -> String { value(key) as? String ?? "" }
    func child(_ key: String) -> Element? {
        guard let v = value(key), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return Element(v as! AXUIElement)
    }
    var children: [Element] { (value(kAXChildrenAttribute) as? [AXUIElement] ?? []).map(Element.init) }
    var frame: CGRect? {
        guard let v = value("AXFrame"), CFGetTypeID(v) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        return AXValueGetValue(v as! AXValue, .cgRect, &rect) ? rect : nil
    }
    var path: String? {
        guard let url = value(kAXURLAttribute) as? NSURL else { return nil }
        // The desktop reports file reference URLs.
        return (url.filePathURL as NSURL? ?? url).path
    }
}

/// Reads icon positions through the Accessibility API on a background queue.
final class Locator {
    private let queue = DispatchQueue(label: "ChristmasHat.locator", qos: .userInitiated)
    private let lock = NSLock()
    private var active = false
    private var crowns: [String: Crown] = [:]
    private var menuOwners: Set<pid_t> = []
    private var scans = 0

    /// Calls back on the main queue until stopped.
    func start(_ report: @escaping (Frame) -> Void) {
        lock.withLock { active = true }
        queue.async { [weak self] in
            while let self, self.running {
                guard AXIsProcessTrusted() else {
                    Thread.sleep(forTimeInterval: 0.5)
                    continue
                }
                let frame = autoreleasepool { self.scan() }
                self.deliver(frame, report)
                self.followDock(frame, report)
            }
        }
    }

    func stop() { lock.withLock { active = false } }
    private var running: Bool { lock.withLock { active } }

    private func deliver(_ frame: Frame, _ report: @escaping (Frame) -> Void) {
        DispatchQueue.main.async { [weak self] in
            if self?.running == true { report(frame) }
        }
    }

    /// Between full scans, keep up with a Dock that hides, moves or magnifies.
    private func followDock(_ last: Frame, _ report: @escaping (Frame) -> Void) {
        var frame = last
        let settings = UserDefaults(suiteName: "com.apple.dock")
        let magnifies = settings?.bool(forKey: "magnification") == true
        guard let list = dockList() else { return Thread.sleep(forTimeInterval: 0.95) }
        var known = list.frame
        let deadline = Date().addingTimeInterval(0.95)
        while running, Date() < deadline {
            let now = list.frame
            let mouse = CGEvent(source: nil)?.location ?? .zero
            let hovering = magnifies && (now?.insetBy(dx: -40, dy: -80).contains(mouse) ?? false)
            if now != known || hovering {
                known = now
                autoreleasepool { scanDock(into: &frame, screens: displayBounds()) }
                deliver(frame, report)
                Thread.sleep(forTimeInterval: 1.0 / 30)
            } else {
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
    }

    private func scan() -> Frame {
        let screens = displayBounds()
        var frame = Frame()
        scanDock(into: &frame, screens: screens)
        frame.desktop = desktop(screens)
        frame.menuBar = menuBar(screens)
        scans += 1
        return frame
    }

    private func app(_ bundle: String) -> Element? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first
            .map { Element(pid: $0.processIdentifier) }
    }

    // MARK: Dock

    private func dockList() -> Element? {
        app("com.apple.dock")?.children.first { $0.string(kAXRoleAttribute) == kAXListRole }
    }

    private func scanDock(into frame: inout Frame, screens: [CGRect]) {
        frame.dock = []
        frame.bar = nil
        guard let list = dockList(), let panel = list.frame else { return }
        var used: [String: Int] = [:]
        for item in list.children {
            guard let r = item.frame, let screen = screens.first(where: { $0.contains(r.center) }),
                r.maxX <= screen.maxX + 8, r.maxY <= screen.maxY + 8, r.minX >= screen.minX - 8
            else { continue }
            // Item frames span the panel's thickness and one tile along it.
            let horizontal = panel.width >= panel.height
            if horizontal, frame.bar == nil {
                frame.bar = CGRect(x: panel.minX, y: r.minY, width: panel.width, height: r.height)
            }
            if item.string(kAXSubroleAttribute) == "AXSeparatorDockItem" { continue }
            let side = (horizontal ? r.width : r.height) * 0.926
            guard side >= 12 else { continue }
            let path = item.path
            let name = path ?? item.string(kAXTitleAttribute)
            used[name, default: 0] += 1
            let icon = CGRect(x: r.midX - side / 2, y: r.midY - side / 2, width: side, height: side)
            frame.dock.append(
                Hat(
                    id: "dock/\(name)#\(used[name]!)", icon: icon,
                    crown: path.map { crown($0, readable: true) } ?? Crown(), screenTop: screen.minY))
        }
    }

    // MARK: Desktop

    private func desktop(_ screens: [CGRect]) -> [Hat] {
        guard let root = app("com.apple.finder")?.children.first(where: {
            $0.string(kAXSubroleAttribute) == "AXDesktop"
        }) else { return [] }
        return root.children.flatMap(\.children).enumerated().compactMap { index, item in
            guard item.string(kAXRoleAttribute) == kAXImageRole, let r = item.frame, r.width >= 12,
                let screen = screens.first(where: { $0.contains(r.center) })
            else { return nil }
            let path = item.path
            let side = max(r.width, r.height)
            // Image previews report their own shape, aligned like the drawn picture.
            let icon = CGRect(x: r.midX - side / 2, y: r.minY, width: side, height: side)
            var fit = path.map { crown($0, readable: false) } ?? Crown()
            if abs(r.width - r.height) > 2 { fit = Crown(center: 0.5, top: 0, span: r.width / side) }
            return Hat(id: "desktop/\(path ?? String(index))", icon: icon, crown: fit, screenTop: screen.minY)
        }
    }

    // MARK: Menu bar

    private func menuBar(_ screens: [CGRect]) -> [Hat] {
        // Most apps have no menu bar item. Look for new owners now and then.
        let everyone = scans % 8 == 0
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.processIdentifier != getpid() && (everyone || menuOwners.contains($0.processIdentifier))
        }
        // Slow apps answer in parallel instead of holding up the show.
        var bars = [[CGRect]?](repeating: nil, count: apps.count)
        let guardBars = NSLock()
        DispatchQueue.concurrentPerform(iterations: apps.count) { i in
            guard let bar = Element(pid: apps[i].processIdentifier).child("AXExtrasMenuBar") else { return }
            let frames = extras(bar, depth: 0)
            guardBars.withLock { bars[i] = frames }
        }
        var found: [(String, CGRect)] = []
        for (running, frames) in zip(apps, bars) {
            guard let frames else {
                menuOwners.remove(running.processIdentifier)
                continue
            }
            menuOwners.insert(running.processIdentifier)
            let owner = running.bundleIdentifier ?? running.localizedName ?? "\(running.processIdentifier)"
            for (index, r) in frames.enumerated() { found.append(("\(owner)#\(index)", r)) }
        }
        // Hidden items may be parked far to the side. Keep the display that
        // shows most of them, near its top edge.
        func home(_ r: CGRect) -> CGRect? {
            screens.first { $0.contains(r.center) && r.minY - $0.minY < 20 }
        }
        let groups = Dictionary(grouping: found.compactMap { home($0.1) }, by: { $0.minX * 1e5 + $0.minY })
        guard let screen = groups.values.max(by: { $0.count < $1.count })?.first else { return [] }
        return found.compactMap { id, r in
            guard home(r) == screen else { return nil }
            let side = 16.0
            // Wide items start with their symbol or text, others center it.
            let center = r.width > 65 ? r.minX + side / 2 + 10 : r.midX
            let icon = CGRect(x: center - side / 2, y: r.midY - side / 2, width: side, height: side)
            return Hat(id: "menu/\(id)", icon: icon, crown: Crown(), screenTop: screen.minY)
        }
    }

    private func extras(_ element: Element, depth: Int) -> [CGRect] {
        element.children.flatMap { child -> [CGRect] in
            if child.string(kAXRoleAttribute) == kAXMenuBarItemRole {
                return child.frame.map { $0.width >= 10 && $0.height >= 10 ? [$0] : [] } ?? []
            }
            return depth < 3 ? extras(child, depth: depth + 1) : []
        }
    }

    // MARK: Icon outline

    private func crown(_ path: String, readable: Bool) -> Crown {
        if let known = crowns[path] { return known }
        // Avoid touching documents on the desktop, which would ask for folder
        // access. Their type is enough to know the outline.
        let ext = (path as NSString).pathExtension
        let image: NSImage
        if readable || ext == "app" {
            image = NSWorkspace.shared.icon(forFile: path)
        } else if ext.isEmpty {
            image = NSWorkspace.shared.icon(for: .folder)
        } else {
            image = NSWorkspace.shared.icon(for: .init(filenameExtension: ext) ?? .data)
        }
        let result = Self.measure(image) ?? Crown()
        crowns[path] = result
        return result
    }

    /// Finds the first substantial row of a 32 x 32 icon and measures the
    /// band below it, ignoring shadows and thin protrusions.
    static func measure(_ image: NSImage) -> Crown? {
        let n = 32
        var pixels = [UInt8](repeating: 0, count: n * n * 4)
        var proposed = CGRect(x: 0, y: 0, width: n, height: n)
        guard let cg = image.cgImage(forProposedRect: &proposed, context: nil, hints: nil) else { return nil }
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
            return true
        }
        guard drawn else { return nil }
        func solid(_ x: Int, _ y: Int) -> Bool { pixels[(y * n + x) * 4 + 3] >= 128 }
        guard let top = (0...16).first(where: { y in (0..<n).filter { solid($0, y) }.count >= 8 }) else {
            return nil
        }
        let columns = (0..<n).filter { x in (top...top + 7).filter { solid(x, $0) }.count >= 2 }
        guard let left = columns.first, let right = columns.last, right + 1 - left >= 8 else { return nil }
        let span = right + 1 - left
        // Compare the two shoulders, averaging a few columns per side.
        func shoulder(_ x: Int) -> Double {
            (x - 1...x + 1).map { c in Double((top..<top + 8).first { solid(c, $0) } ?? top + 8) }
                .reduce(0, +) / 3
        }
        let a = left + span / 4, b = right - span / 4
        let slope = (shoulder(b) - shoulder(a)) / Double(b - a)
        return Crown(
            center: clamp(Double(left + right + 1) / 64, 0.32, 0.68), top: Double(top) / 32,
            span: Double(span) / 32, tilt: clamp(atan(slope) * 180 / .pi, -10, 10))
    }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}
