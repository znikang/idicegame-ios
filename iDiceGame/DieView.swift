import SwiftUI
import UIKit


// MARK: a real 3D die: a cube rotated by a quaternion, projected with perspective, lit, with pips.
// Same math as the Android version so both look alike.

private typealias V3 = SIMD3<Double>
private func cross3(_ a: V3, _ b: V3) -> V3 {
    V3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

struct Quat {
    var w, x, y, z: Double
    static let identity = Quat(w: 1, x: 0, y: 0, z: 0)

    static func * (a: Quat, b: Quat) -> Quat {
        Quat(w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
             x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
             y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
             z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w)
    }

    fileprivate func rotate(_ v: V3) -> V3 {
        let q = V3(x, y, z)
        let t = 2 * cross3(q, v)
        return v + w * t + cross3(q, t)
    }

    static func axis(_ ax: Double, _ ay: Double, _ az: Double, _ deg: Double) -> Quat {
        let h = deg * .pi / 360, s = sin(h)
        return Quat(w: cos(h), x: ax * s, y: ay * s, z: az * s)
    }

    static func random() -> Quat {
        let u1 = Double.random(in: 0...1), u2 = Double.random(in: 0...1), u3 = Double.random(in: 0...1)
        let a = sqrt(1 - u1), b = sqrt(u1), t = 2 * Double.pi
        return Quat(w: a * sin(t * u2), x: a * cos(t * u2), y: b * sin(t * u3), z: b * cos(t * u3))
    }

    static func slerp(_ a: Quat, _ b0: Quat, _ t: Double) -> Quat {
        var b = b0
        var d = a.w * b.w + a.x * b.x + a.y * b.y + a.z * b.z
        if d < 0 { b = Quat(w: -b.w, x: -b.x, y: -b.y, z: -b.z); d = -d }
        if d > 0.9995 {
            let q = Quat(w: a.w + (b.w - a.w) * t, x: a.x + (b.x - a.x) * t,
                         y: a.y + (b.y - a.y) * t, z: a.z + (b.z - a.z) * t)
            let n = sqrt(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z)
            return Quat(w: q.w / n, x: q.x / n, y: q.y / n, z: q.z / n)
        }
        let th = acos(d), s = sin(th)
        let wa = sin((1 - t) * th) / s, wb = sin(t * th) / s
        return Quat(w: a.w * wa + b.w * wb, x: a.x * wa + b.x * wb, y: a.y * wa + b.y * wb, z: a.z * wa + b.z * wb)
    }
}

private struct Face { let value: Int; let n: V3; let u: V3; let v: V3 }

// y is up; +z faces the viewer. Opposite faces sum to 7. u = face "right", v = face "up".
private let FACES: [Face] = [
    Face(value: 1, n: V3(0, 0, 1), u: V3(1, 0, 0), v: V3(0, 1, 0)),
    Face(value: 6, n: V3(0, 0, -1), u: V3(-1, 0, 0), v: V3(0, 1, 0)),
    Face(value: 2, n: V3(1, 0, 0), u: V3(0, 0, -1), v: V3(0, 1, 0)),
    Face(value: 5, n: V3(-1, 0, 0), u: V3(0, 0, 1), v: V3(0, 1, 0)),
    Face(value: 3, n: V3(0, 1, 0), u: V3(1, 0, 0), v: V3(0, 0, -1)),
    Face(value: 4, n: V3(0, -1, 0), u: V3(1, 0, 0), v: V3(0, 0, 1)),
]

// resting pose: the value faces the viewer, tilted so the top and right faces show too
private let TILT = Quat.axis(1, 0, 0, 22) * Quat.axis(0, 1, 0, -28)
func restQuat(_ value: Int) -> Quat {
    let base: Quat
    switch value {
    case 6: base = .axis(0, 1, 0, 180)
    case 2: base = .axis(0, 1, 0, -90)
    case 5: base = .axis(0, 1, 0, 90)
    case 3: base = .axis(1, 0, 0, 90)
    case 4: base = .axis(1, 0, 0, -90)
    default: base = .identity
    }
    return TILT * base
}

private func pips(_ v: Int) -> [(Double, Double)] {
    let a = 0.5
    switch v {
    case 1: return [(0, 0)]
    case 2: return [(-a, a), (a, -a)]
    case 3: return [(-a, a), (0, 0), (a, -a)]
    case 4: return [(-a, a), (a, a), (-a, -a), (a, -a)]
    case 5: return [(-a, a), (a, a), (0, 0), (-a, -a), (a, -a)]
    case 6: return [(-a, a), (-a, 0), (-a, -a), (a, a), (a, 0), (a, -a)]
    default: return []
    }
}

private let LIGHT: V3 = { let l = V3(-0.35, 0.55, 0.76); return l / sqrt((l * l).sum()) }()

private struct RGB {
    var r, g, b: Double
    func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t) }
    func color(_ k: Double, _ alpha: Double) -> Color {
        Color(red: min(1, r * k), green: min(1, g * k), blue: min(1, b * k)).opacity(alpha)
    }
}
private let WHITE = RGB(r: 1, g: 1, b: 1)
private let ACCENT = RGB(r: 0.89, g: 0.71, b: 0.29)
private let ACCENT_DARK = RGB(r: 0.48, g: 0.33, b: 0.06)
private let RED = RGB(r: 0.83, g: 0.18, b: 0.18)

private struct DieStyle { var face: RGB; var pip: RGB; var redOne: Bool; var outline: Bool; var blank: Bool; var alpha: Double }

private func drawDie3D(_ ctx: GraphicsContext, q: Quat, cx: Double, cy: Double, half: Double, squash: Double, st: DieStyle) {
    let dist = 5.5
    func proj(_ p: V3) -> CGPoint {
        let r = q.rotate(p), k = dist / (dist - r.z)
        return CGPoint(x: cx + r.x * k * half * (2 - squash), y: cy - r.y * k * half * squash)
    }
    func pt(_ f: Face, _ a: Double, _ b: Double) -> V3 { f.n + f.u * a + f.v * b }
    func poly(_ ps: [CGPoint]) -> Path {
        var p = Path(); p.move(to: ps[0]); for q in ps.dropFirst() { p.addLine(to: q) }; p.closeSubpath(); return p
    }

    for f in FACES {
        let c0 = proj(pt(f, -1, -1)), c1 = proj(pt(f, 1, -1)), c2 = proj(pt(f, 1, 1)), c3 = proj(pt(f, -1, 1))
        let cross = (c1.x - c0.x) * (c3.y - c0.y) - (c1.y - c0.y) * (c3.x - c0.x)
        if cross >= 0 { continue }                       // facing away
        let nr = q.rotate(f.n)
        let lum = 0.6 + 0.4 * max(0, (nr * LIGHT).sum())
        // bevel: the full face in a darker tone, then a rounded inner face on top
        ctx.fill(poly([c0, c1, c2, c3]), with: .color(st.face.color(lum * 0.72, st.alpha)))
        let s = 0.88, r = 0.3, e = s - r
        var rounded: [CGPoint] = []
        for (k, ctr) in [(e, e), (-e, e), (-e, -e), (e, -e)].enumerated() {
            for i in 0...4 {
                let t = (Double(k) * 90 + Double(i) * 22.5) * .pi / 180
                rounded.append(proj(pt(f, ctr.0 + r * cos(t), ctr.1 + r * sin(t))))
            }
        }
        ctx.fill(poly(rounded), with: .color(st.face.color(lum, st.alpha)))
        if st.outline { ctx.stroke(poly([c0, c1, c2, c3]), with: .color(kGold), lineWidth: 2.5) }
        if st.blank { continue }
        for (a, b) in pips(f.value) {
            let pr = f.value == 1 ? 0.27 : 0.17
            let col = st.redOne && (f.value == 1 || f.value == 4) ? RED : st.pip
            let ring = (0..<14).map { i -> CGPoint in
                let t = Double(i) / 14 * 2 * .pi
                return proj(pt(f, a + pr * cos(t), b + pr * sin(t)))
            }
            ctx.fill(poly(ring), with: .color(col.color(0.75 + 0.25 * lum, st.alpha)))
        }
    }
}

/// Sample a keyframed tumble; global ease-out so it spins fast then settles.
private func sample(_ keys: [Quat], _ p: Double) -> Quat {
    guard keys.count > 1 else { return keys.first ?? .identity }
    let e = 1 - pow(1 - min(1, max(0, p)), 2.2)
    let segs = keys.count - 1
    let f = e * Double(segs)
    let i = min(segs - 1, Int(f))
    return Quat.slerp(keys[i], keys[i + 1], f - Double(i))
}

/// A 3D die. Tumbles whenever `value` changes: lifts off, spins through random orientations
/// (every face shows its real pips), slows down, lands on `value` and squashes.
/// `taken` dice are committed (grey); `selected` dice are picked this step.
private struct DieKey: Equatable { var value: Int; var taken: Bool; var rollKey: Int }

struct DieView: View {
    let value: Int
    var size: CGFloat = 56
    var taken: Bool = false
    var selected: Bool = false
    var enabled: Bool = false
    var animateOnAppear: Bool = true
    var delay: Double = 0        // stagger a row of dice
    var haptic: Bool = false
    var rollKey: Int = 0         // bumps when a covered (opponent) die is rolled
    var onTap: () -> Void = {}

    @State private var keys: [Quat] = []
    @State private var start: Date?
    @State private var running = false
    @State private var rollID = 0
    @State private var last = DieKey(value: 0, taken: false, rollKey: 0)
    private static let dur = 0.9

    private var style: DieStyle {
        if value == -1 {   // rolled but covered (an opponent's die)
            return DieStyle(face: RGB(r: 0.42, g: 0.10, b: 0.16), pip: WHITE, redOne: false, outline: false, blank: true, alpha: 1)
        }
        let blank = !(1...6).contains(value)
        let face = selected ? WHITE.mix(ACCENT, 0.22) : (taken ? RGB(r: 0.85, g: 0.85, b: 0.85) : WHITE)
        let pip = taken ? RGB(r: 0.55, g: 0.55, b: 0.55) : (selected ? ACCENT_DARK : RGB(r: 0.11, g: 0.14, b: 0.20))
        return DieStyle(face: face, pip: pip, redOne: !taken && !selected, outline: selected,
                        blank: blank, alpha: blank ? 0.55 : 1)
    }

    var body: some View {
        Group {
            if running {
                // a fresh, always-ticking timeline while the die is in the air
                TimelineView(.animation) { tl in scene(pose(at: tl.date)) }
            } else {
                scene((restQuat(max(0, value)), 0, 1))   // at rest: always show the real value
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap() } }
        .onAppear {
            last = DieKey(value: value, taken: taken, rollKey: rollKey)
            keys = [restQuat(value)]
            if animateOnAppear && !taken && Self.animatable(value) { tumble(to: value) }
        }
        // Decide only from the values handed to us here: inside onChange, `self` can still be
        // the previous render, so reading value/taken directly made dice tumble when they were
        // merely taken out or cleared (and landed on the old face).
        .onChange(of: DieKey(value: value, taken: taken, rollKey: rollKey)) { k in
            let prev = last
            last = k
            if k.taken || !Self.animatable(k.value) {
                rollID += 1; running = false; start = nil; keys = [restQuat(k.value)]
            } else if prev.value != k.value || prev.rollKey != k.rollKey {
                tumble(to: k.value)
            }
        }
    }

    private func scene(_ pose: (q: Quat, lift: Double, squash: Double)) -> some View {
        let st = style
        let s = Double(size)
        return Canvas { ctx, sz in
            let half = s * 0.27
            let cx = Double(sz.width) / 2, baseCy = Double(sz.height) / 2
            let ground = baseCy + half * 1.25
            let sw = half * 2.4 * (1 - 0.35 * pose.lift), sh = half * 0.5
            ctx.fill(Path(ellipseIn: CGRect(x: cx - sw / 2, y: ground - sh / 2, width: sw, height: sh)),
                     with: .color(.black.opacity(0.28 * (1 - 0.6 * pose.lift) * st.alpha)))
            drawDie3D(ctx, q: pose.q, cx: cx, cy: baseCy - pose.lift * s * 0.55, half: half,
                      squash: pose.squash, st: st)
        }
        // a larger canvas than the layout box so a jumping / spinning die is never clipped
        .frame(width: size * 1.8, height: size * 2.6)
        .allowsHitTesting(false)
    }

    private static func animatable(_ v: Int) -> Bool { v == -1 || (1...6).contains(v) }

    private func pose(at now: Date) -> (q: Quat, lift: Double, squash: Double) {
        guard let start, keys.count > 1 else { return (keys.first ?? restQuat(value), 0, 1) }
        let d = Self.dur
        let e = now.timeIntervalSince(start) - delay
        let q = sample(keys, e / d)
        var lift = 0.0
        if e > 0 && e < d {
            if e < 0.18 { let k = e / 0.18; lift = 1 - (1 - k) * (1 - k) }
            else if e < d - 0.2 { lift = 1 - 0.2 * (e - 0.18) / (d - 0.38) }
            else { let k = (e - (d - 0.2)) / 0.2; lift = 0.8 * (1 - k * k) }
        }
        var squash = 1.0
        let x = e - d
        if x >= 0 && x < 0.4 { squash = 1 - 0.16 * exp(-10 * x) * cos(20 * x) }
        return (q, lift, squash)
    }

    private func tumble(to target: Int) {
        rollID += 1
        let my = rollID
        let q0 = pose(at: Date()).q
        keys = [q0, .random(), .random(), restQuat(target)]
        start = Date()
        running = true
        let end = delay + Self.dur
        if haptic {
            DispatchQueue.main.asyncAfter(deadline: .now() + end) {
                if my == rollID { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + end + 0.45) { if my == rollID { running = false } }
    }
}
