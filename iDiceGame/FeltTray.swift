import SwiftUI

private let feltLight = Color(red: 0.12, green: 0.50, blue: 0.28)
private let feltDark = Color(red: 0.04, green: 0.27, blue: 0.14)
private let wood = [Color(red: 0.60, green: 0.40, blue: 0.20), Color(red: 0.37, green: 0.23, blue: 0.11),
                    Color(red: 0.54, green: 0.34, blue: 0.16), Color(red: 0.31, green: 0.19, blue: 0.09)]

/// A green-felt dice table with a wooden rim. Dice can jump above it (no clipping).
struct FeltTray<Content: View>: View {
    var rim: CGFloat = 6
    var spacing: CGFloat = 8
    var vertical: CGFloat = 20
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: spacing) { content() }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 8)
            .padding(.vertical, vertical)
            .background(Felt())
            .padding(rim)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(LinearGradient(colors: wood, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
            )
    }
}

private struct Felt: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        GeometryReader { geo in
            shape
                .fill(RadialGradient(colors: [feltLight, feltDark], center: .center,
                                     startRadius: 4, endRadius: max(geo.size.width, geo.size.height) * 0.62))
                .overlay(
                    Canvas { ctx, sz in
                        // cloth texture: deterministic tiny specks
                        var seed: UInt64 = 0x9E3779B97F4A7C15
                        func rnd() -> CGFloat {
                            seed = seed &* 6364136223846793005 &+ 1442695040888963407
                            return CGFloat(seed >> 33) / CGFloat(UInt64(1) << 31)
                        }
                        for _ in 0..<320 {
                            let x = 6 + rnd() * (sz.width - 12), y = 6 + rnd() * (sz.height - 12)
                            let light = rnd() > 0.5
                            ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.8, height: 1.8)),
                                     with: .color(light ? .white.opacity(0.05) : .black.opacity(0.09)))
                        }
                    }
                )
                .overlay(shape.stroke(Color.black.opacity(0.35), lineWidth: 3).blur(radius: 1.5))
                .clipShape(shape)
        }
    }
}
