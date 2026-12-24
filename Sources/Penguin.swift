import CoreGraphics
import Foundation

// Port of the original penguin choreography. Local units: the snowbank is
// measured from the top left of the Dock, y pointing down.

func snowDepth(_ u: Double) -> Double {
    7 + 2.6 * sin(u * 0.032) + 1.6 * cos(u * 0.092) + 0.8 * sin(u * 0.21)
}

/// Averages the snow under both blades instead of following every ridge.
func skatingDepth(_ x: Double) -> Double {
    0.25 * (snowDepth(x - 13) + 2 * snowDepth(x) + snowDepth(x + 13))
}

/// All cases except gold match the order of `Art.styles`.
enum PenguinCap: Int {
    case red, elf, deer, moon, candy, bunny, pine, pudding, cat, bow, gold

    static func pick(_ seed: Seed) -> PenguinCap {
        switch seed.hash("penguin-cap") % 100 {
        case 0...23: .red
        case 24...43: .deer
        case 44...58: .elf
        case 59...63: .bunny
        case 64...68: .pine
        case 69...73: .pudding
        case 74...78: .cat
        case 79...83: .bow
        case 84...93: .candy
        case 94...98: .moon
        default: .gold
        }
    }

    /// Moves the middle of the brim to the origin of a 100 x 75 sprite.
    private var brim: CGAffineTransform {
        let b = self == .gold ? (x: 111, y: 109, slope: 0) : Art.brims[rawValue]
        let scale = self == .deer ? 0.31 : self == .gold ? 0.35 : 0.34
        return CGAffineTransform.identity.move(-b.x / 2, -b.y / 2).zoom(scale, scale).spin(-b.slope)
    }

    func loose(_ ctx: CGContext, size: Double, _ s: Double, angle: Double, facing: Double) {
        let tr = brim.move(0, 2).zoom(facing * s, s).spin(angle * facing).move(size / 2, size / 2)
        ctx.sprite(Art.caps[rawValue], 100, 75, tr)
    }

    func worn(_ ctx: CGContext, prone: Bool, body: CGAffineTransform, opacity: Double) {
        let (x, y, angle) = prone ? (46.0, 21.0, 7.0) : (26.0, 15.0, -3.0)
        let tr = brim.spin(angle).move(x, y).zoom(3, 3).concatenating(body)
        ctx.sprite(Art.caps[rawValue], 100, 75, tr, opacity)
    }
}

private let landingTime = 1.18
private let boostSeconds = 3.0
private let rampSeconds = 0.35
private let extraSpeed = 0.65

/// A clean front flip earns three seconds of extra speed. The boost only
/// changes the distance covered; the timers stay on real time.
struct SkateClock {
    private var extra = 0.0
    private var landing: Double?
    private var clearUntil = 0.0

    mutating func pose(width: Double, seconds: Double, seed: Seed, introEnd: Double) -> Skater {
        if let start = landing {
            let t = max(seconds - start, 0)
            if t < boostSeconds {
                func ramp(_ v: Double) -> Double {
                    let u = clamp(v, 0, rampSeconds)
                    return u * u / (2 * rampSeconds) + max(v - rampSeconds, 0)
                }
                let gain = extraSpeed * (ramp(t) - ramp(t - boostSeconds + rampSeconds))
                var pose = Skater(width: width, seconds: seconds + extra + gain)
                pose.boost = min(min(t, boostSeconds - t) / rampSeconds, 1)
                if t < 1.30 { pose.frontFlip(landingTime + t, failed: false) }
                pose.wobble += 0.24 * pose.boost
                return pose
            }
            extra += extraSpeed * (boostSeconds - rampSeconds)
            clearUntil = start + boostSeconds + extra
            landing = nil
        }
        let travel = seconds + extra
        var pose = Skater(width: width, seconds: travel)
        pose.act(travel, seed: seed, introEnd: introEnd, clearUntil: max(clearUntil, introEnd))
        if let age = pose.landed { landing = seconds - age }
        return pose
    }
}

struct Skater {
    var cap = PenguinCap.red
    var landed: Double?
    var boost = 0.0
    var x: Double, y: Double
    var facing: Double
    var bare = false
    /// Distance ahead, height and angle of a cap that flew off.
    var chase: (gap: Double, height: Double, angle: Double)?
    var stride = 0.0, sparkle = 0.0, call = 0.0, crouch = 0.0
    var kick: Double, jump: Double, phase: Double
    let legDuration: Double
    var lift = 0.0, roll = 0.0, spray = 0.0, tilt = 0.0, slide = 0.0, impact = 0.0, wobble = 0.0

    init(width: Double, seconds: Double) {
        let span = width - 88
        // A Dock is much shorter than a taskbar. Five seconds per crossing
        // leaves room for every trick, which needs at least 4.5 seconds.
        let duration = max(span / 145, 5)
        let t = seconds.truncatingRemainder(dividingBy: 2 * duration) / duration
        facing = t < 1 ? 1 : -1
        let u = t.truncatingRemainder(dividingBy: 1)
        // Brake at the ends and hop through the reversal.
        let ramp = 0.55 / duration
        let edge = min(u, 1 - u)
        let d = (edge < ramp ? edge * edge / (2 * ramp) : edge - ramp / 2) / (1 - ramp)
        x = 44 + span * ((u < 0.5) == (facing > 0) ? d : 1 - d)
        y = -skatingDepth(x)
        jump = max(1 - pow(edge * duration / 0.29, 2), 0)
        phase = seconds.truncatingRemainder(dividingBy: 1.12) / 1.12
        kick = pow(max(sin(phase * 2 * .pi), 0), 2)
        legDuration = duration
    }

    /// Runs after Santa, tires, jumps and calls until he throws a cap back.
    mutating func intro(_ time: Double, _ catching: Double) {
        run(time, catching)
        let delta = catching + 1.43
        if delta < -1.88 {
            let tired = clamp((time - 0.26) / 0.84)
            stride = sin(17 * time - 4 * 0.84 * tired * tired) * (1 - tired)
            lift = 2.5 * abs(stride)
            let sag = sin(.pi * clamp((time - 0.72) / 0.46))
            crouch = 0.46 * sag
            let lookUp = clamp((time - 1.02) / 0.16)
            wobble = (0.12 + 0.09 * stride + 0.51 * sag) * (1 - lookUp) - 0.33 * lookUp
            return
        }
        if delta > -0.10 {
            let resume = clamp((delta + 0.10) / 0.30)
            stride *= resume
            lift *= resume
            wobble = -0.33 + (wobble + 0.33) * resume
            return
        }
        stride = 0
        lift = 0
        wobble = -0.33
        for (apex, half, height) in [(-1.58, 0.18, 12.0), (-1.115, 0.205, 21.0), (-0.52, 0.28, 32.0)] {
            let u = (delta - apex) / half
            let hop = max(1 - u * u, 0)
            let edge = abs(delta - apex) - half
            crouch = max(crouch, 1 - abs((edge - 0.035) / 0.075))
            if hop > 0 {
                lift = height * hop
                call = hop * height / 32
                wobble = -0.33 - 0.40 * hop
                stride = 0.65 * hop
            }
            let touched = delta - apex - half
            if touched >= 0, touched < 0.15 { spray = touched }
        }
    }

    mutating func run(_ time: Double, _ catching: Double) {
        bare = catching < 0
        if catching >= 0 { sparkle = max(1 - catching / 0.20, 0) }
        let glide = ease(catching / 0.20)
        stride = sin(time * 22) * (1 - glide)
        kick *= glide
        wobble = -0.26 * (1 - glide) + 0.12 * stride
        lift = 3 * abs(stride) + 9 * pow(max(1 - pow(catching / 0.19, 2), 0), 2)
    }

    mutating func frontFlip(_ t: Double, failed: Bool) {
        let flight = clamp((t - 0.34) / 0.84)
        let after = t - landingTime
        let takeoff = ease(t / 0.28)
        crouch = takeoff * (1 - ease((t - 0.25) / 0.11))
        let normalKick = kick
        kick *= 1 - takeoff
        lift = 39 * arc(flight)
        roll = 360 * ease(flight)
        wobble = 0.38 * crouch
        spray = after < 0 ? t - 0.34 : after
        if failed {
            // Too much momentum: pitch past the blades and land belly first.
            let rise = 2.56
            tilt = ease((flight - 0.71) / 0.29) * (1 - ease((t - rise) / 0.48))
            slide = ease((tilt - 0.62) / 0.36)
            impact = max(1 - abs((after - 0.04) / 0.12), 0)
            lift += 5 * arc((after - 0.06) / 0.25) + 3 * arc((t - rise) / 0.46)
        } else if after >= 0 {
            landed = after
            // Absorb the landing, then hold a one-foot glide.
            crouch = 0.72 * arc(after / 0.24)
            sparkle = max(1 - after / 0.46, 0)
            let glide = ease(after / 0.27) * (1 - ease((after - 0.76) / 0.31))
            kick = glide
            wobble = 0.35 * glide
        }
        kick += ease((t - (failed ? 3.04 : 2.25)) / 0.22) * normalKick
    }

    /// Picks one trick per time slot, so a turn never cuts a roll short.
    mutating func act(_ seconds: Double, seed: Seed, introEnd: Double, clearUntil: Double) {
        let interval = legDuration / max((legDuration / 9).rounded(), 1)
        if interval < 4.5 { return }
        let slot = (seconds / interval).rounded(.down)
        let within = seconds - slot * interval
        let bits = seed.hash("penguin/\(slot)")
        if seed.hash("front-flip/\(slot)") % 100 < 40 {
            let failed = seed.hash("flip-landing/\(slot)") % 100 < 30
            let earliest = max(introEnd - slot * interval, 0.55)
            let runway = landingTime + boostSeconds + extraSpeed * (boostSeconds - rampSeconds) + 0.55
            let latest = min(max(interval - runway, earliest), interval - 3.85)
            if earliest <= latest {
                let start = earliest + (latest - earliest) * unit(bits, 0)
                if slot * interval + start < clearUntil { return }
                let t = within - start
                if t >= 0, t <= 3.26 { frontFlip(t, failed: failed) }
            }
            return
        }
        let losesCap = unit(bits, 32) < 0.08
        let tumble = !losesCap && unit(bits, 16) < 0.38
        let landing = tumble ? 1.56 : 0.86
        let rise = losesCap ? 2.85 : min(landing + 1.15 + 1.4 * unit(bits, 8), interval - 1.6)
        let start = 0.55 + max(interval - rise - 1.6, 0) * unit(bits, 0)
        let t = within - start
        if t < 0 || t > rise + 0.52 || seconds - t < clearUntil { return }
        let flight = (t - 0.36) / 0.50
        let getUp = losesCap ? 1.18 : rise
        wobble = sin(t * 24) * ease(t / 0.09) * (1 - ease(flight * 3))
        tilt = ease(flight) * (1 - ease((t - getUp) / 0.52))
        slide = ease((tilt - 0.67) / 0.31)
        kick = min(kick + abs(wobble) + arc(flight), 1) * (1 - tilt)

        // A low hop, then a small rebound on the belly.
        let contact = t - 0.86
        let after = t - landing
        lift = (12 + 5 * unit(bits, 24)) * arc(flight) + 5 * arc((after - 0.06) / 0.24)
            + 3 * arc((t - getUp) / 0.48)
        if tumble {
            let u = clamp((contact - 0.05) / 0.65)
            roll = 360 * (0.65 * u + 0.35 * ease(u))
            lift += 11 * abs(sin(roll * .pi / 180)) + 3 * arc(u)
        }
        func squash(_ age: Double) -> Double { max(1 - abs((age - 0.035) / 0.105), 0) }
        impact = max(squash(contact), squash(after))
        spray = after >= 0 ? after : contact
        if losesCap, contact >= 0 {
            let catching = 3.02
            let close = ease((t - 1.64) / (catching - 1.64))
            // Lose speed on impact, then regain that distance in the sprint.
            x -= facing * 64 * ease(contact / 0.8) * (1 - close)
            y = -skatingDepth(x)
            bare = t < catching
            if t >= 1.70, t < catching + 0.20 { run(t, t - catching) }
            if bare {
                let fly = ease(contact / 0.88)
                let sway = sin(contact * 9)
                chase = (
                    (14 + 107 * fly) * (1 - close),
                    26 + 37 * arc(contact / 0.88) + 6 * sway * fly * (1 - close) + (8 + lift) * close,
                    360 * fly + 18 * sway * (1 - close)
                )
            }
        }
    }

    // MARK: Drawing

    private func capTrail(_ ctx: CGContext, _ x: Double, _ feet: Double, _ s: Double) {
        if bare { return }
        let rolling = roll > 0 && roll < 360
        let hex: UInt32, power: Double
        switch cap {
        case .gold: (hex, power) = (0xffd43b, 1)
        case .moon: (hex, power) = (0xd2a2ff, 0.95)
        case .bunny: (hex, power) = (0xff99c9, 0.9)
        case .pine: (hex, power) = (0x86ffcc, 0.9)
        case .pudding: (hex, power) = (0xffb86c, boost)
        case .cat: (hex, power) = (0xffcf75, 0.9)
        case .bow: (hex, power) = (0xff5471, 0.9)
        case .elf: (hex, power) = (0x64ff99, boost)
        case .deer: (hex, power) = (0xffd761, rolling || sparkle > 0 ? 1 : boost)
        case .candy where rolling: (hex, power) = (0xff4055, 1)
        default: return
        }
        if power < 0.02 { return }
        for i in 0..<5 {
            let u = (phase * 2 + Double(i) / 5).truncatingRemainder(dividingBy: 1)
            let dx = x - facing * s * (13 + 26 * u)
            let dy = feet - s * (9 + 6 * Double(i % 3) + 10 * u)
            let pulse = sin(.pi * u) * power
            if pulse < 0.04 { continue }
            let alpha = pulse * 0.98
            let r = (1.6 + pulse * 1.6) * s
            let c = rgb(hex, alpha)
            switch cap {
            case .elf, .pudding: ctx.dot(dx, dy, r * 0.65, c)
            case .candy:
                for side in [-1.0, 1] { ctx.dot(dx + side * r, dy, r * 0.51, c) }
                ctx.dot(dx, dy, r * 0.85, rgb(0xfff9e8, alpha))
                ctx.dot(dx, dy, r * 0.5, c)
            case .bunny, .bow:
                for j in 0..<6 {
                    let a = Double(j) * .pi / 3 + u * 2
                    ctx.dot(dx + r * 0.68 * cos(a), dy + r * 0.68 * sin(a), r * 0.28, c)
                }
                ctx.dot(dx, dy, r * 0.43, rgb(0xffffff, alpha))
            default:
                ctx.beginPath()
                ctx.move(to: CGPoint(x: dx, y: dy - r * 1.35))
                for (a, b) in [(0.3, -0.3), (1, 0), (0.3, 0.3), (0, 1.35), (-0.3, 0.3), (-1, 0), (-0.3, -0.3)] {
                    ctx.addLine(to: CGPoint(x: dx + r * a, y: dy + r * b))
                }
                ctx.closePath()
                ctx.setFillColor(c)
                ctx.fillPath()
                ctx.dot(dx, dy, r * 0.28, rgb(0xfffbe2, alpha))
            }
        }
    }

    func draw(_ ctx: CGContext, _ x: Double, _ y: Double, _ s: Double) {
        let dir = facing * s
        let feet = y - s * (11 * jump + lift)
        // Keep boots and body together for both upright flips and belly rolls.
        let pivot = feet - (22 - 6 * slide) * s
        let spin = CGAffineTransform.identity.move(-x, -pivot).spin(facing * roll).move(x, pivot)
        ctx.oval(x, y, (15 - 5 * jump + 7 * slide - 0.35 * lift) * s, 1.7 * s, rgb(0x518ac1, 0.41))
        capTrail(ctx, x, feet, s)
        if boost > 0.001 {
            for i in 0..<3 {
                let u = (phase * 4 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                ctx.oval(
                    x - dir * (16 + 17 * u), feet - s * (7 + Double(i) * 6),
                    (5 + 4 * u) * boost * s, 0.85 * s, rgb(0xb9edff, 0.725 * boost * sin(.pi * u)))
            }
        }
        let flakes = 6 + slide * 5 + impact * 12 + boost * 5
        for i in 0..<Int(flakes.rounded(.up)) {
            let strength = min(flakes - Double(i), 1)
            let a = (phase * 2 + Double(i) * 0.618034).truncatingRemainder(dividingBy: 1)
            ctx.dot(
                x - dir * (11 + 26 * a + slide * 9 * (1 - a)),
                y - s * (2 + a * (1 - a) * (18 + 6 * Double(i % 6) + impact * 49)),
                s * (1.6 - a), rgb(0xe2faff, 0.9 * strength * (1 - a)))
        }
        if spray > 0, spray < 0.36 {
            for i in 0..<16 {
                let u = min(spray / (0.23 + 0.04 * Double(i % 4)), 1)
                let travel = 13 + (14 + Double(i % 5) * 3) * u
                let height = 4 * u * (1 - u) * (8 + Double(i % 7) * 2.5)
                ctx.dot(
                    x + dir * (i % 2 == 0 ? -1 : 1) * travel, y - s * (2 + height), s * (2.1 - u),
                    rgb(0xf1fbff, 0.96 * (1 - u)))
            }
        }
        ctx.saveGState()
        ctx.concatenate(spin)
        for (base, raise) in [(-6 - 6 * kick, 6 * kick), (7.0, 0.0)] {
            let side: Double = base < 0 ? -1 : 1
            let step = side * stride
            let dx = base + 7 * step
            let up = raise + 5 * max(-step, 0)
            let wiggle = sin(phase * 4 * .pi)
            let bx = x + dir * (dx * (1 - tilt) - (21 - dx * 0.24) * tilt)
            let by = feet - s * (up + tilt * (4 + side * (3 + wiggle * 2)))
            ctx.oval(bx, by - s, 7 * s, 1.25 * s, rgb(0x41658a))
            ctx.oval(bx, by - 3.9 * s, 5.8 * s, 2.7 * s, rgb(0xffa122))
            ctx.dot(bx + 6 * dir, by - 2 * s, 1.25 * s, rgb(0x41658a))
        }
        ctx.restoreGState()
        if slide < 1 {
            let angle = 5 * kick - 9 * jump + wobble * 24 + 76 * tilt
            let sx = dir * (1 + 0.14 * crouch), sy = s * (1 - 0.23 * crouch)
            let tr = CGAffineTransform.identity.zoom(sx / 3, sy / 3).move(-24 * sx, -25 * sy)
                .spin(facing * angle).move(x, feet - 22 * sy + s * (-kick + 7 * tilt)).concatenating(spin)
            ctx.sprite(call > 0.05 ? Art.calling : Art.penguin, 144, 144, tr, 1 - slide)
            if !bare { cap.worn(ctx, prone: false, body: tr, opacity: 1 - slide) }
        }
        if slide > 0 {
            let bob = sin(phase * 2 * .pi)
            let sx = dir * (1 + 0.12 * impact), sy = s * (1 - 0.26 * impact + 0.022 * bob)
            let tr = CGAffineTransform.identity.zoom(sx / 3, sy / 3).move(-32 * sx, -47 * sy)
                .spin(facing * (bob * 2 + 5 * impact)).move(x, feet).concatenating(spin)
            ctx.sprite(Art.belly, 192, 144, tr, slide)
            if !bare { cap.worn(ctx, prone: true, body: tr, opacity: slide) }
        }
        if call > 0.05 {
            // Outlined golden accents, readable on light and dark wallpapers.
            ctx.setLineCap(.round)
            for (dx, dy) in [(0.03, -1.0), (0.61, -0.80), (0.94, -0.34)] {
                let reach = 8 + 5 * call, length = 4 + 7 * call
                let from = CGPoint(x: x + (10 + dx * reach) * dir, y: feet - (35 - dy * reach) * s)
                let to = CGPoint(x: from.x + length * dx * dir, y: from.y + length * dy * s)
                for (width, hex) in [(4.6, UInt32(0x70331d)), (2.7, 0xffdc50)] {
                    ctx.setLineWidth(width * s)
                    ctx.setStrokeColor(rgb(hex, call * 4))
                    ctx.strokeLineSegments(between: [from, to])
                }
            }
        }
        if sparkle > 0 {
            let r = 3.5 * sparkle.squareRoot() * s
            let gold = rgb(0xffe071, sparkle.squareRoot())
            for (dx, dy) in [(-21.0, 40.0), (4, 51), (22, 37)] {
                let cx = x + dx * dir * (1.3 - 0.3 * sparkle)
                let cy = feet - (dy + 6 * (1 - sparkle)) * s
                ctx.oval(cx, cy, r, r * 0.28, gold)
                ctx.oval(cx, cy, r * 0.28, r * 1.3, gold)
            }
        }
    }
}

/// Everything needed to place the penguin and its loose cap for one frame.
struct SkateScene {
    /// When the penguin starts running and when Santa throws the cap.
    struct Intro {
        let leg: Route, toss: Double
        init(leg: Route, screen: CGRect) {
            self.leg = leg
            // Santa has crossed about three quarters of the display by now.
            toss = leg.release(screen.minX - 274 * leg.scale) + 0.38 + 3.06
        }
    }
    struct LooseCap { var x: Double, y: Double, angle: Double, zoom: Double }

    private var clock = SkateClock()
    let intro: Intro?

    init(intro: Intro?) { self.intro = intro }

    mutating func frame(bar: CGRect, scale s: Double, time: Double, seed: Seed, growth: Double)
        -> (Skater, LooseCap?)?
    {
        let start = intro.map { $0.toss - 3.06 } ?? Route.fallEnd
        let run = intro == nil ? 0 : 3.06 + 1.43
        let elapsed = time - start
        guard elapsed >= 0 else { return nil }
        // Enter at cruising speed, slow down to call, then resume skating.
        func skating(_ t: Double) -> Double {
            if run <= 0 { return t }
            func ramp(_ at: Double, _ duration: Double) -> Double {
                let dt = max(t - at, 0), u = min(dt, duration)
                return u * u / (2 * duration) + max(dt - duration, 0)
            }
            return 0.55 + t - ramp(0.26, 0.84) + ramp(2.96, 0.65)
        }
        let seconds = skating(min(elapsed, run)) + max(elapsed - run, 0)
        let width = bar.width / s
        var pose: Skater
        if run > 0, elapsed < run + 0.2 {
            pose = Skater(width: width, seconds: seconds)
            pose.intro(elapsed, elapsed - run)
        } else {
            pose = clock.pose(width: width, seconds: seconds, seed: seed, introEnd: skating(run) + 0.2)
        }
        pose.cap = .pick(seed)

        var cap: LooseCap?
        if let intro, time >= intro.toss, time < intro.toss + 1.43 {
            let from = intro.leg.sack(intro.toss)
            let u = (time - intro.toss) / 1.43
            let sx = from.x, sy = from.y + 11 * intro.leg.scale
            let dx = bar.minX + pose.x * s
            let dy = bar.minY + (pose.y * growth - 34 - pose.lift) * s
            cap = LooseCap(
                x: sx + (dx - sx) * ease(u) + 54 * s * sin(u * .pi),
                y: sy + (dy - sy) * u * u - 82 * s * u * (1 - u),
                angle: 22 * sin(u * 2 * .pi), zoom: 1 + 0.65 * (1 - u))
        } else if let chase = pose.chase {
            let x = pose.x + pose.facing * chase.gap
            cap = LooseCap(
                x: bar.minX + x * s, y: bar.minY - (skatingDepth(x) * growth + chase.height) * s,
                angle: chase.angle, zoom: 1)
        }
        return (pose, cap)
    }
}
