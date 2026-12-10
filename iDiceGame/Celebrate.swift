import SwiftUI
import UIKit

/// Confetti: a burst from the top centre, or (rain) a curtain falling from the top edge.
struct ConfettiView: View {
    var rain = false
    var count = 110
    var duration = 4.0

    private struct Piece {
        var x, vx, vy, rot, vr, w, h, delay, sway: Double
        var color: Color
        var round: Bool
    }

    @State private var start = Date()
    @State private var pieces: [Piece] = []
    @State private var done = false

    private static let colors: [Color] = [
        Color(red: 0.98, green: 0.82, blue: 0.35), Color(red: 0.89, green: 0.71, blue: 0.29),
        Color(red: 0.86, green: 0.20, blue: 0.24), Color(red: 0.20, green: 0.72, blue: 0.42),
        Color(red: 0.30, green: 0.55, blue: 0.98), .white,
    ]

    var body: some View {
        Group {
            if !done {
                TimelineView(.animation) { tl in
                    Canvas { ctx, sz in
                        let t = tl.date.timeIntervalSince(start)
                        for p in pieces {
                            let lt = t - p.delay
                            guard lt > 0, lt < duration else { continue }
                            let x: Double, y: Double
                            if rain {
                                x = p.x * sz.width + sin(lt * 3 + p.sway) * 18
                                y = -20 + p.vy * lt + 60 * lt * lt
                            } else {
                                x = sz.width / 2 + p.x * 40 + p.vx * lt
                                y = sz.height * 0.38 + p.vy * lt + 0.5 * 650 * lt * lt   // pops up, then drifts down through the screen
                            }
                            guard y < sz.height + 30 else { continue }
                            let fade = min(1, (duration - lt) / 0.8)
                            var c = ctx
                            c.translateBy(x: x, y: y)
                            c.rotate(by: .degrees(p.rot + p.vr * lt))
                            // fake 3D flutter: squash the width as the piece spins
                            let flutter = abs(cos((p.rot + p.vr * lt) * .pi / 90))
                            let rect = CGRect(x: -p.w / 2, y: -p.h / 2, width: p.w * max(0.2, flutter), height: p.h)
                            c.fill(p.round ? Path(ellipseIn: rect) : Path(rect), with: .color(p.color.opacity(fade)))
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            start = Date()
            pieces = (0..<count).map { _ in
                Piece(x: rain ? Double.random(in: 0...1) : Double.random(in: -1...1),
                      vx: Double.random(in: -260...260), vy: rain ? Double.random(in: 120...260) : Double.random(in: -620 ... -240),
                      rot: Double.random(in: 0...360), vr: Double.random(in: -540...540),
                      w: Double.random(in: 7...12), h: Double.random(in: 10...16),
                      delay: rain ? Double.random(in: 0...(duration * 0.5)) : Double.random(in: 0...0.15),
                      sway: Double.random(in: 0...6),
                      color: Self.colors.randomElement()!, round: Int.random(in: 0..<5) == 0)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + duration + (rain ? duration * 0.5 : 0.2)) { done = true }
        }
    }
}

/// A soft pulsing gold glow around the winner's card.
struct WinnerGlow: ViewModifier {
    var on: Bool
    @State private var pulse = false
    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(kGold, lineWidth: on ? 2.5 : 0)
                    .shadow(color: kGold.opacity(on ? (pulse ? 0.9 : 0.35) : 0), radius: pulse ? 14 : 6)
            )
            .scaleEffect(on && pulse ? 1.02 : 1)
            .onChange(of: on) { v in
                if v { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true } }
            }
    }
}

enum Celebrate {
    static func haptic() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
