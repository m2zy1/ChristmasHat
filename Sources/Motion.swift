import CoreGraphics
import Foundation

// All coordinates are global Quartz points: origin at the top left of the
// primary display, y pointing down. The Accessibility API uses the same space.

/// Stable per-session randomness: the same seed and key always agree.
struct Seed {
    let value = UInt64.random(in: .min ... .max)

    func hash(_ key: String) -> UInt64 {
        var h = value ^ 0xcbf2_9ce4_8422_2325
        for byte in key.utf8 { h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        h = (h ^ (h >> 30)) &* 0xbf58_476d_1ce4_e5b9
        h = (h ^ (h >> 27)) &* 0x94d0_49bb_1331_11eb
        return h ^ (h >> 31)
    }
}

func unit(_ bits: UInt64, _ shift: UInt64) -> Double { Double((bits >> shift) & 255) / 255 }
func clamp(_ v: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double { min(max(v, lo), hi) }
func ease(_ v: Double) -> Double { let u = clamp(v); return u * u * (3 - 2 * u) }
func arc(_ v: Double) -> Double { max(4 * v * (1 - v), 0) }

/// Normalized measurements of the upper part of a visible icon.
struct Crown {
    var center = 0.5, top = 0.04, span = 0.86, tilt = 0.0
}

struct Hat: Equatable {
    var id: String
    var x: Double, y: Double, width: Double, tilt: Double
    var height: Double { width * 0.75 }
    var center: CGPoint { CGPoint(x: x + width / 2, y: y + height / 2) }

    /// Seats a hat on a square icon, shrinking it near the top of the screen.
    init(id: String, icon: CGRect, crown: Crown, screenTop: Double) {
        let side = icon.width
        let brim = icon.minY + (crown.top + 0.09) * side
        let desired = side * (0.44 + 0.55 * crown.span)
        let available = max((brim - screenTop) / 0.5625, side * 0.61)
        self.id = id
        width = max(min(desired, available), 12)
        x = icon.minX + crown.center * side - width / 2
        y = max(brim - width * 0.5625, screenTop)
        tilt = crown.tilt
    }
}

/// One flight of the sleigh over one or more neighbouring displays.
struct Route: Equatable {
    static let flight = 4.5
    static let landing = 1.85 + 0.52
    /// End of the intro when hats simply fall from the sky.
    static let fallEnd = 0.45 + 2.0 + 0.65 + 0.52

    var start: Double, duration: Double
    var left: Double, top: Double, width: Double, scale: Double

    /// The sack sits 26 units from the left edge of the 300-unit sleigh.
    func release(_ x: Double) -> Double {
        start + duration * clamp((x - left + 274 * scale) / (width + 300 * scale))
    }

    func sack(_ t: Double) -> CGPoint {
        let u = (t - start) / duration
        return CGPoint(
            x: left - 274 * scale + u * (width + 300 * scale),
            y: top + (94 + 17 * sin((t - start) * 12 / Route.flight)) * scale)
    }

    /// Displays sharing an edge and a top form one continuous strip.
    static func itinerary(_ screens: [CGRect]) -> [Route] {
        var routes: [Route] = []
        var start = 0.0
        var i = 0
        while i < screens.count {
            var right = screens[i].maxX, bottom = screens[i].maxY
            var j = i + 1
            while j < screens.count, screens[j].minX == right, screens[j].minY == screens[i].minY {
                right = screens[j].maxX
                bottom = min(bottom, screens[j].maxY)
                j += 1
            }
            let duration = flight + 3.3 * Double(j - i - 1)
            let leg = Route(
                start: start, duration: duration, left: screens[i].minX, top: screens[i].minY,
                width: right - screens[i].minX,
                scale: clamp((bottom - screens[i].minY) / 1080, 0.65, 2))
            routes += Array(repeating: leg, count: j - i)
            start += duration
            i = j
        }
        return routes
    }

    static func introEnd(delivery: Bool, screens: [CGRect]) -> Double {
        guard delivery, let last = itinerary(screens).last else { return fallEnd }
        return last.start + last.duration + landing
    }
}

struct Pose {
    var x: Double, y: Double, angle: Double, scale: Double

    /// Anchored at the brim, so varying the scale keeps the hat on its icon.
    init(_ h: Hat, screenTop: Double, time: Double, seed: Seed, route: Route?) {
        let bits = seed.hash(h.id)
        let restX = h.x + h.width / 2, restY = h.y + h.height * 0.75
        var delay = 0.45 * unit(bits, 16)
        var duration = 2.0 + 0.65 * unit(bits, 24)
        var origin = screenTop - h.width
        if let route {
            delay = route.release(restX)
            duration = 1.25 + 0.6 * unit(bits, 24)
            origin = route.sack(delay).y
        }
        let t = time - delay
        let progress = clamp(t / duration)
        // Keep some impact speed for the first bounce.
        let air = (1 - progress) * (1 + progress * (0.55 - 1.25 * progress))
        let landed = t - duration
        let lift = 0.34 * arc(clamp(landed / 0.32)) + 0.12 * arc(clamp((landed - 0.32) / 0.2))
        let spin = 2 * unit(bits, 32) - 1
        x = restX + spin * h.width * sin(progress * .pi) * air
        y = restY - (restY - origin) * air - h.width * lift
        angle = h.tilt + (unit(bits, 0) - 0.5) * (h.width < 20 ? 8 : 14) + spin * (145 * air - 24 * lift)
        scale = (0.96 + 0.08 * unit(bits, 8)) * (route == nil ? 1 : clamp(t / 0.28))
    }
}
