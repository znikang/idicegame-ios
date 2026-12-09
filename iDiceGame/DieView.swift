import SwiftUI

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
    var onTap: () -> Void = {}

    @State private var shown: Int = 1
    @State private var rot: Double = 0
    @State private var bob: CGFloat = 0
    @State private var squash: CGFloat = 1

    private var face: Color { selected ? kAccent.opacity(0.16) : (taken ? Color(white: 0.92) : .white) }
    private var border: Color { selected ? kAccent : Color.black.opacity(0.13) }
    private var pip: Color { taken ? Color(white: 0.55) : (selected ? kAccent : Color(red: 0.11, green: 0.14, blue: 0.20)) }

    var body: some View {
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
        .scaleEffect(x: 2 - squash, y: squash)
        .rotationEffect(.degrees(rot))
        .offset(y: bob)
        .opacity(taken ? 0.75 : 1)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { onTap() } }
        .onAppear { shown = value; if animateOnAppear && !taken { tumble() } }
        .onChange(of: value) { _ in tumble() }
    }

    private func tumble() {
        let ticks = 10
        Task { @MainActor in
            for _ in 0..<ticks { shown = Int.random(in: 1...6); try? await Task.sleep(nanoseconds: 55_000_000) }
            shown = value
        }
        let dir: Double = Bool.random() ? 1 : -1
        withAnimation(.easeOut(duration: 0.15)) { rot = dir * 30; bob = -size * 0.4 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.45)) { rot = 0; bob = 0 }
            withAnimation(.easeIn(duration: 0.07)) { squash = 0.84 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { squash = 1 }
            }
        }
    }
}
