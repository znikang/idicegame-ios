import SwiftUI

let kGold = Color(red: 0.89, green: 0.71, blue: 0.29)

/// Casino room backdrop: wine-red gradient, a warm overhead light, a faint gold diamond
/// lattice, and a dark vignette at the edges.
struct CasinoBackground: View {
    var body: some View {
        Canvas { ctx, sz in
            let rect = CGRect(origin: .zero, size: sz)
            ctx.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [Color(red: 0.23, green: 0.04, blue: 0.08),
                                  Color(red: 0.13, green: 0.02, blue: 0.05),
                                  Color(red: 0.08, green: 0.016, blue: 0.04)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: sz.height)))
            // warm overhead light
            ctx.fill(Path(rect), with: .radialGradient(
                Gradient(colors: [Color(red: 1, green: 0.62, blue: 0.42).opacity(0.30), .clear]),
                center: CGPoint(x: sz.width / 2, y: sz.height * 0.16), startRadius: 0, endRadius: sz.width * 0.95))
            // faint gold diamond lattice
            let step: CGFloat = 34
            var lines = Path()
            var k = (-sz.height / step).rounded(.down) * step
            while k <= sz.width + sz.height {
                lines.move(to: CGPoint(x: k, y: 0)); lines.addLine(to: CGPoint(x: k + sz.height, y: sz.height))
                lines.move(to: CGPoint(x: k, y: 0)); lines.addLine(to: CGPoint(x: k - sz.height, y: sz.height))
                k += step
            }
            ctx.stroke(lines, with: .color(kGold.opacity(0.06)), lineWidth: 1)
            var gems = Path()
            var y: CGFloat = 0
            while y <= sz.height {
                var x: CGFloat = 0
                while x <= sz.width {
                    gems.move(to: CGPoint(x: x, y: y - 3)); gems.addLine(to: CGPoint(x: x + 3, y: y))
                    gems.addLine(to: CGPoint(x: x, y: y + 3)); gems.addLine(to: CGPoint(x: x - 3, y: y)); gems.closeSubpath()
                    x += step
                }
                y += step
            }
            ctx.fill(gems, with: .color(kGold.opacity(0.12)))
            // vignette
            ctx.fill(Path(rect), with: .radialGradient(
                Gradient(colors: [.clear, .black.opacity(0.55)]),
                center: CGPoint(x: sz.width / 2, y: sz.height * 0.45), startRadius: min(sz.width, sz.height) * 0.35,
                endRadius: max(sz.width, sz.height) * 0.8))
        }
    }
}

/// Gold casino button.
struct GoldButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundColor(Color(red: 0.17, green: 0.10, blue: 0.02))
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.98, green: 0.84, blue: 0.47),
                                                  Color(red: 0.80, green: 0.58, blue: 0.18)],
                                         startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            )
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.25), lineWidth: 1))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

/// Dark translucent panel with a thin gold edge.
extension View {
    func casinoPanel(highlight: Bool = false) -> some View {
        self.background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(highlight ? kGold.opacity(0.22) : Color.black.opacity(0.35))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(kGold.opacity(highlight ? 0.6 : 0.25), lineWidth: 1))
        )
    }
}
