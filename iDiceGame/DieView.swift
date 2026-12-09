import SwiftUI
import UIKit

let kAccent = Color(red: 0.231, green: 0.431, blue: 0.961)   // 0x3B6EF5

/// One die face drawn with pips, with a tumble animation when its value changes.
/// `taken` dice are committed (dimmed, not animated); `selected` dice are picked this step.
struct DieView: View {
    let value: Int
    var size: CGFloat = 56
    var taken: Bool = false
    var selected: Bool = false
    var enabled: Bool = false
    var animateOnAppear: Bool = true
    var delay: Double = 0        // stagger a row of dice
    var haptic: Bool = false
    var onTap: () -> Void = {}

    @State private var shown: Int = 1
    @State private var rx: Double = 0
    @State private var ry: Double = 0
    @State private var rz: Double = 0
    @State private var lift: CGFloat = 0     // 0 = on the table, 1 = top of the throw
    @State private var squash: CGFloat = 1
    @State private var rollID = 0

    private var face: Color { selected ? kAccent.opacity(0.16) : (taken ? Color(white: 0.92) : .white) }
    private var border: Color { selected ? kAccent : Color.black.opacity(0.13) }
    private var pip: Color { taken ? Color(white: 0.55) : (selected ? kAccent : Color(red: 0.11, green: 0.14, blue: 0.20)) }

    var body: some View {
        ZStack {
            // ground shadow: shrinks and fades as the die rises
            Ellipse()
                .fill(Color.black.opacity(0.22 * (1 - 0.6 * Double(lift))))
                .frame(width: size * (0.85 - 0.3 * lift), height: size * 0.16)
                .offset(y: size * 0.5)
                .opacity(lift > 0.01 ? 1 : 0)
            dieFace
                .rotation3DEffect(.degrees(rx), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                .rotation3DEffect(.degrees(ry), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                .rotationEffect(.degrees(rz))
                .scaleEffect(x: (2 - squash) * (1 + 0.12 * lift), y: squash * (1 + 0.12 * lift))
                .offset(y: -lift * size * 0.55)
        }
        .frame(width: size, height: size)
        .opacity(taken ? 0.75 : 1)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap() } }
        .onAppear { shown = value; if animateOnAppear && !taken && (1...6).contains(value) { tumble() } }
        .onChange(of: value) { _ in
            if taken || !(1...6).contains(value) { rollID += 1; rx = 0; ry = 0; lift = 0; shown = value } else { tumble() }
        }
    }

    private var dieFace: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(face)
                .overlay(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .strokeBorder(border, lineWidth: selected ? 3 : 1))
                .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
            Canvas { ctx, sz in
                guard (1...6).contains(shown) else { return }
                let s = min(sz.width, sz.height)
                let r = s * 0.085, a = s * 0.26, c = s / 2
                func dot(_ dx: CGFloat, _ dy: CGFloat) {
                    ctx.fill(Path(ellipseIn: CGRect(x: c + dx - r, y: c + dy - r, width: 2 * r, height: 2 * r)),
                             with: .color(pip))
                }
                let L = -a, R = a, M: CGFloat = 0
                switch shown {
                case 1: dot(M, M)
                case 2: dot(L, L); dot(R, R)
                case 3: dot(L, L); dot(M, M); dot(R, R)
                case 4: dot(L, L); dot(R, L); dot(L, R); dot(R, R)
                case 5: dot(L, L); dot(R, L); dot(M, M); dot(L, R); dot(R, R)
                default: dot(L, L); dot(R, L); dot(L, M); dot(R, M); dot(L, R); dot(R, R)
                }
            }
            .padding(size * 0.06)
        }
        .frame(width: size, height: size)
    }

    private func nap(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
    }

    /// Tumble like a real cube: lift off, flip around X/Y (the face swaps while edge-on),
    /// slow down, drop, and squash on landing.
    private func tumble() {
        rollID += 1
        let my = rollID
        rx = 0; ry = 0; squash = 1
        Task { @MainActor in
            await nap(delay)
            guard my == rollID else { return }
            let flips: [Double] = [0.07, 0.08, 0.095, 0.115, 0.145, 0.19]   // each flip slower
            let total = flips.reduce(0, +)
            rz = (Bool.random() ? 1 : -1) * 24
            withAnimation(.easeOut(duration: total)) { rz = 0 }
            withAnimation(.easeOut(duration: 0.17)) { lift = 1 }
            Task { @MainActor in
                await nap(total - 0.2)
                guard my == rollID else { return }
                withAnimation(.easeIn(duration: 0.2)) { lift = 0 }
            }
            for (n, d) in flips.enumerated() {
                let half = d / 2
                let onX = n % 2 == 0
                withAnimation(.linear(duration: half)) { if onX { rx = 90 } else { ry = 90 } }
                await nap(half)
                guard my == rollID else { return }
                shown = n == flips.count - 1 ? value : Int.random(in: 1...6)
                withAnimation(.linear(duration: half)) { if onX { rx = 0 } else { ry = 0 } }
                await nap(half)
                guard my == rollID else { return }
            }
            if haptic { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            withAnimation(.easeIn(duration: 0.06)) { squash = 0.84 }
            await nap(0.07)
            guard my == rollID else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { squash = 1 }
        }
    }
}
