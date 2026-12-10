import CoreMotion
import SwiftUI
import UIKit

private let liarRed = Color(red: 0.9, green: 0.22, blue: 0.21)

private struct LiarHeader: View {
    @ObservedObject var vm: GameController
    let st: StateView
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("房號 \(st.code)・🗣️ 吹牛").font(.headline)
                Text("第 \(st.round) / \(st.rounds) 局").font(.footnote).foregroundColor(.secondary)
            }
            Spacer()
            Button("說明") { vm.showRules = true }
            Button("離開") { vm.leave() }.padding(.leading, 8)
        }
    }
}

/// The current bid, big: "電腦 1 喊 4 個 ⚄ 齋".
private struct BidBanner: View {
    let st: StateView
    var body: some View {
        VStack(spacing: 4) {
            if let b = st.bid {
                Text("\(st.nameOf(b.by)) 喊").font(.subheadline).foregroundColor(.secondary)
                HStack(spacing: 6) {
                    Text("\(b.count) 個").font(.system(size: 34, weight: .black)).foregroundColor(kGold)
                    DieView(value: b.face, size: 40, animateOnAppear: false)
                    if b.zhai { Text("齋").font(.system(size: 28, weight: .black)).foregroundColor(liarRed) }
                }
                Text(b.zhai ? "1 不算百搭" : (b.face == 1 ? "" : "1 可以當 \(b.face)")).font(.caption).foregroundColor(.secondary)
            } else {
                Text("還沒有人喊").foregroundColor(.secondary)
            }
            if st.bids.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(st.bids.dropLast().suffix(5).enumerated()), id: \.offset) { _, x in
                            Text("\(st.nameOf(x.by)):\(x.label)").font(.caption).foregroundColor(.secondary)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.2)))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.25)))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(kGold.opacity(st.bid == nil ? 0.3 : 1), lineWidth: 2))
    }
}

/// Smallest legal bid to start the picker from.
private func firstLegal(_ st: StateView) -> (Int, Int, Bool) {
    let start = st.bid?.count ?? 1
    for c in start...(start + 40) { for f in [2, 3, 4, 5, 6, 1] { for z in [false, true] where st.bidOk(c, f, z) {
        return (c, f, z || f == 1)
    } } }
    return (start, 2, false)
}

struct PlayLiarView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    @State private var count = 1
    @State private var face = 2
    @State private var zhaiPick = false
    private let othersTick = Timer.publish(every: 0.16, on: .main, in: .common).autoconnect()

    private var z: Bool { zhaiPick || face == 1 || st.zhai }
    private var bidKey: String { "\(st.round)-\(st.bids.count)" }

    private func resetPicker() {
        let (c, f, zz) = firstLegal(st)
        count = c; face = f; zhaiPick = zz
    }

    private func hit(_ v: Int) -> Bool {
        guard let b = st.bid, (1...6).contains(v) else { return false }
        return v == b.face || (!st.zhai && b.face != 1 && v == 1)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                LiarHeader(vm: vm, st: st)
                Text(statusLine).font(.headline).foregroundColor(st.amTurn && st.allRolled ? kGold : .primary)
                BidBanner(st: st)
                if st.spectating {
                    Text("本局觀戰中,下一局自動加入").bold().foregroundColor(kGold)
                } else if let me = st.me {
                    Text("我的骰盅").font(.subheadline).bold()
                    MyCupView(vm: vm, st: st)
                    if st.amTurn && st.allRolled && !me.needsRoll {
                        picker
                    }
                }
                ForEach(st.players.filter { $0.connected && $0.inRound && $0.id != st.you }) { p in
                    HStack(spacing: 4) {
                        Text((p.bot ? "🤖 " : (p.host ? "👑 " : "")) + p.name + (p.id == st.turnId ? "・喊中" : ""))
                            .font(.subheadline).bold().lineLimit(1)
                        Spacer()
                        Text(p.shaking ? "搖骰中…" : (p.needsRoll ? "還沒搖" : "蓋好了")).font(.caption)
                            .foregroundColor(p.shaking ? kGold : .secondary)
                        OtherCupView(shaking: p.shaking, rolled: !p.needsRoll)
                    }
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 10).fill(p.id == st.turnId ? kGold.opacity(0.18) : .clear))
                }
            }
            .padding(16)
        }
        .onAppear { resetPicker() }
        .onChange(of: bidKey) { _ in
            resetPicker()
            if !st.bids.isEmpty { SoundKit.shared.playCard() }
            if st.amTurn { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        }
        .onReceive(othersTick) { _ in
            // hear the others' cups rattling (quietly)
            if st.players.contains(where: { $0.id != st.you && $0.connected && $0.inRound && $0.shaking }) {
                SoundKit.shared.playShakeTick(volume: 0.35)
            }
        }
        .onChange(of: st.players.filter { $0.id != st.you }.reduce(0) { $0 + $1.rolls }) { _ in SoundKit.shared.playSlam() }
    }

    private var statusLine: String {
        if !st.allRolled { return st.me?.needsRoll == true ? "大家一起搖骰盅!" : "等其他人搖好…" }
        if st.amTurn { return st.bid == nil ? "輪到你先喊" : "輪到你:喊更大,或「開」!" }
        return "等 \(st.nameOf(st.turnId)) 喊…"
    }

    @ViewBuilder private var picker: some View {
        let ok = st.bidOk(count, face, z)
        HStack {
            Button { if count > 1 { count -= 1 } } label: { Text("−").font(.title2).frame(width: 36) }.buttonStyle(.bordered)
            Text("\(count) 個").font(.system(size: 28, weight: .black)).padding(.horizontal, 10)
            Button { count += 1 } label: { Text("+").font(.title2).frame(width: 36) }.buttonStyle(.bordered)
            Spacer()
            Button { zhaiPick.toggle() } label: { Text("齋").bold() }
                .buttonStyle(.bordered).tint(z ? liarRed : .gray)
                .disabled(st.zhai || face == 1)
        }
        HStack {
            ForEach(1...6, id: \.self) { f in
                DieView(value: f, size: 44, selected: f == face, enabled: true, animateOnAppear: false) { face = f }
                    .frame(maxWidth: .infinity)
            }
        }
        HStack(spacing: 10) {
            if st.bid != nil {
                Button { vm.openBid() } label: {
                    Text("開!").font(.system(size: 20, weight: .black)).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent).tint(liarRed)
            }
            Button { vm.bid(count, face, z) } label: {
                Text("喊 \(BidView(by: "", count: count, face: face, zhai: z).label)").font(.headline)
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(GoldButtonStyle()).disabled(!ok)
        }
        if !ok {
            Text(st.zhai ? "已經齋了,只能喊齋;要比現在的大" : "要比現在的大(數量多,或同數量點數大,1 最大)")
                .font(.caption).foregroundColor(.secondary)
        }
    }
}

struct RevealLiarView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    @State private var shown = 0
    @State private var tally = 0

    private var rows: [PlayerView] { st.players.filter { $0.connected && $0.inRound } }
    private func match(_ v: Int) -> Bool {
        guard let b = st.bid else { return false }
        return v == b.face || (!b.zhai && b.face != 1 && v == 1)
    }
    private var done: Bool { shown >= rows.count }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    LiarHeader(vm: vm, st: st)
                    Text("\(st.nameOf(st.openBy)) 開 \(st.bid.map { st.nameOf($0.by) } ?? "")!")
                        .font(.system(size: 22, weight: .black)).foregroundColor(liarRed)
                    if let b = st.bid {
                        HStack(spacing: 4) {
                            Text("喊 \(b.count) 個").font(.headline)
                            DieView(value: b.face, size: 30, animateOnAppear: false)
                            if b.zhai { Text("齋").font(.headline).foregroundColor(liarRed) }
                            Spacer()
                            Text("數到 \(tally) 個").font(.system(size: 26, weight: .black))
                                .foregroundColor(tally >= b.count ? kGold : .primary)
                        }
                    }
                    if done {
                        Text("😵 \(st.nameOf(st.loserId)) 輸了!").font(.system(size: 26, weight: .black)).foregroundColor(liarRed)
                        if let b = st.bid {
                            Text(st.actual >= b.count ? "真的有 \(st.actual) 個,喊的人沒吹牛" : "只有 \(st.actual) 個,被抓到吹牛了")
                                .foregroundColor(.secondary)
                        }
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, p in
                        let open = idx < shown
                        let lose = done && p.id == st.loserId
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text((lose ? "😵 " : "") + p.name).bold()
                                Spacer()
                                if open { Text("\(p.dice.filter(match).count) 個").bold().foregroundColor(kGold) }
                                Text("輸 \(-p.score) 次").font(.caption).foregroundColor(.secondary)
                            }
                            HStack(spacing: 6) {
                                ForEach(0..<p.dice.count, id: \.self) { i in
                                    DieView(value: open ? p.dice[i] : -1, size: 34, selected: open && match(p.dice[i]), animateOnAppear: false)
                                }
                            }
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.25)))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(lose ? liarRed : .clear, lineWidth: 2))
                    }
                    if done {
                        if st.amHost {
                            Button { vm.nextRound() } label: {
                                Text(st.round >= st.rounds ? "看總結果" : "下一局(\(st.nameOf(st.loserId)) 先喊)")
                                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                            }.buttonStyle(GoldButtonStyle()).padding(.top, 8)
                        } else { Text("等房主繼續…").foregroundColor(.secondary) }
                    }
                }.padding(20)
            }
            if done { ConfettiView() }
        }
        .onAppear { countUp() }
    }

    /// Count the table player by player for suspense.
    private func countUp() {
        shown = 0; tally = 0
        let list = rows
        for (k, r) in list.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6 + Double(k) * 0.7) {
                withAnimation(.easeOut(duration: 0.25)) {
                    shown = k + 1
                    tally += r.dice.filter(match).count
                }
                SoundKit.shared.playCard()
                if k == list.count - 1 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        if st.loserId == st.you { UINotificationFeedbackGenerator().notificationOccurred(.error) }
                        else { SoundKit.shared.playWin() }
                    }
                }
            }
        }
    }
}

// MARK: - 骰盅 (dice cup)


/// Streams accelerometer jolts (gravity removed) to the controller while the cup view is on screen.
final class MotionFeed: ObservableObject {
    private let mm = CMMotionManager()
    func start(_ onJolt: @escaping (Double) -> Void) {
        guard mm.isDeviceMotionAvailable, !mm.isDeviceMotionActive else { return }
        mm.deviceMotionUpdateInterval = 1.0 / 50
        mm.startDeviceMotionUpdates(to: .main) { m, _ in
            guard let a = m?.userAcceleration else { return }
            onJolt((a.x * a.x + a.y * a.y + a.z * a.z).squareRoot())
        }
    }
    func stop() { mm.stopDeviceMotionUpdates() }
}

/// A 骰盅: black lacquer with gold bands, a domed lid and a gold knob, lit from the upper left.
struct DiceCupView: View {
    var width: CGFloat

    private static func c(_ hex: UInt32, _ a: Double = 1) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255).opacity(a)
    }
    private static let bodyStops: [Gradient.Stop] = [
        .init(color: c(0x29292F), location: 0), .init(color: c(0x0D0D0F), location: 0.04), .init(color: c(0x1A1A1F), location: 0.16),
        .init(color: c(0x5C5C66), location: 0.27), .init(color: c(0xC7C7D1), location: 0.30), .init(color: c(0x52525C), location: 0.33),
        .init(color: c(0x1F1F24), location: 0.45), .init(color: c(0x0A0A0D), location: 0.70), .init(color: c(0x121214), location: 0.90),
        .init(color: c(0x33333B), location: 0.97), .init(color: c(0x0F0F12), location: 1),
    ]
    private static let goldStops: [Gradient.Stop] = [
        .init(color: c(0x664210), location: 0), .init(color: c(0x9E7024), location: 0.12), .init(color: c(0xFADB85), location: 0.27),
        .init(color: c(0xFFF7D1), location: 0.31), .init(color: c(0xE6B347), location: 0.36), .init(color: c(0xA87521), location: 0.6),
        .init(color: c(0x754D12), location: 0.88), .init(color: c(0xBF8F38), location: 0.96), .init(color: c(0x59380D), location: 1),
    ]

    var body: some View {
        Canvas { ctx, size in
            let W = size.width
            func rect(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGRect { CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2) }
            func hgrad(_ stops: [Gradient.Stop], _ x0: CGFloat, _ x1: CGFloat) -> GraphicsContext.Shading {
                .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: x0, y: 0), endPoint: CGPoint(x: x1, y: 0))
            }
            /// Half an ellipse from angle a0 to a1 (degrees, clockwise on screen like Android's arcTo).
            func arc(_ p: inout Path, _ r: CGRect, _ a0: Double, _ sweep: Double, move: Bool) {
                let n = 24
                for i in 0...n {
                    let a = (a0 + sweep * Double(i) / Double(n)) * .pi / 180
                    let pt = CGPoint(x: r.midX + r.width / 2 * CGFloat(cos(a)), y: r.midY + r.height / 2 * CGFloat(sin(a)))
                    if i == 0 && move { p.move(to: pt) } else { p.addLine(to: pt) }
                }
            }
            let oy = -0.13 * W
            let rt = 0.37 * W, rb = 0.47 * W, et = 0.115 * W, eb = 0.14 * W
            let cx = W / 2
            let yt = oy + et * 2.6 + W * 0.05
            let yb = oy + W * 0.82 + et * 1.6 - eb
            // cast shadow + contact shadow
            let sc = CGPoint(x: cx + W * 0.06, y: yb + eb * 0.15)
            var sh = ctx
            sh.translateBy(x: sc.x, y: sc.y); sh.scaleBy(x: 1, y: 0.32)
            sh.fill(Path(ellipseIn: rect(0, 0, rb * 1.35, rb * 1.35)), with: .radialGradient(
                Gradient(stops: [.init(color: .black.opacity(0.6), location: 0.45), .init(color: .clear, location: 1)]),
                center: .zero, startRadius: 0, endRadius: rb * 1.35))
            ctx.fill(Path(ellipseIn: rect(cx, yb, rb * 1.02, eb * 1.05)), with: .color(.black.opacity(0.55)))
            func section(_ f0: CGFloat, _ f1: CGFloat, _ stops: [Gradient.Stop], bevel: Bool) {
                let y0 = yt + (yb - yt) * f0, y1 = yt + (yb - yt) * f1
                let r0 = rt + (rb - rt) * f0, r1 = rt + (rb - rt) * f1
                let e0 = et + (eb - et) * f0, e1 = et + (eb - et) * f1
                var p = Path()
                arc(&p, rect(cx, y0, r0, e0), 0, 180, move: true)
                p.addLine(to: CGPoint(x: cx - r1, y: y1))
                arc(&p, rect(cx, y1, r1, e1), 180, -180, move: false)
                p.closeSubpath()
                ctx.fill(p, with: hgrad(stops, cx - r1, cx + r1))
                if bevel {
                    var top = Path(); arc(&top, rect(cx, y0, r0, e0), 0, 180, move: true)
                    ctx.stroke(top, with: .color(DiceCupView.c(0xFFF2BF, 0.9)), lineWidth: W * 0.006)
                    var bot = Path(); arc(&bot, rect(cx, y1, r1, e1), 0, 180, move: true)
                    ctx.stroke(bot, with: .color(DiceCupView.c(0x331F05, 0.8)), lineWidth: W * 0.008)
                }
            }
            section(0, 1, DiceCupView.bodyStops, bevel: false)
            section(0, 0.09, DiceCupView.goldStops, bevel: true)
            section(0.86, 0.97, DiceCupView.goldStops, bevel: true)
            // embossed gold die face
            let ey = yt + (yb - yt) * 0.53, er = W * 0.1, ex = cx - W * 0.03
            ctx.stroke(Path(ellipseIn: rect(ex + W * 0.004, ey + W * 0.006, er, er)), with: .color(.black.opacity(0.5)), lineWidth: W * 0.016)
            ctx.stroke(Path(ellipseIn: rect(ex, ey, er, er)), with: hgrad(DiceCupView.goldStops, ex - er, ex + er), lineWidth: W * 0.014)
            for (dx, dy) in [(-1.0, -1.0), (1, 1), (0, 0), (1, -1), (-1, 1)] {
                let px = ex + CGFloat(dx) * er * 0.42, py = ey + CGFloat(dy) * er * 0.42
                ctx.fill(Path(ellipseIn: rect(px, py, er * 0.15, er * 0.15)), with: .radialGradient(
                    Gradient(colors: [DiceCupView.c(0xFFF2BF), DiceCupView.c(0x996B1F)]),
                    center: CGPoint(x: px - er * 0.04, y: py - er * 0.04), startRadius: 0, endRadius: er * 0.15))
            }
            // gold lip, then the domed lid
            ctx.fill(Path(ellipseIn: rect(cx, yt, rt, et)), with: hgrad(DiceCupView.goldStops, cx - rt, cx + rt))
            let dr = rt * 0.9, de = et * 0.82, dh = et * 1.15
            var dome = Path()
            arc(&dome, rect(cx, yt, dr, de), 0, 180, move: true)
            arc(&dome, rect(cx, yt, dr, de + dh), 180, 180, move: false)
            dome.closeSubpath()
            ctx.fill(dome, with: .radialGradient(
                Gradient(stops: [.init(color: DiceCupView.c(0xD9D9E6), location: 0), .init(color: DiceCupView.c(0x61616B), location: 0.12),
                                 .init(color: DiceCupView.c(0x1F1F24), location: 0.45), .init(color: DiceCupView.c(0x08080A), location: 1)]),
                center: CGPoint(x: cx - dr * 0.35, y: yt - dh * 0.75), startRadius: 0, endRadius: dr * 1.05))
            // knob
            let kx = cx, ky = yt - dh * 0.95, kr = rt * 0.17
            ctx.fill(Path(ellipseIn: rect(kx + W * 0.01, ky + kr * 0.55, kr * 1.05, kr * 0.45)), with: .color(.black.opacity(0.45)))
            ctx.fill(Path(ellipseIn: rect(kx, ky, kr, kr * 0.8)), with: .radialGradient(
                Gradient(stops: [.init(color: DiceCupView.c(0xFFF7D1), location: 0), .init(color: DiceCupView.c(0xF2C254), location: 0.35),
                                 .init(color: DiceCupView.c(0x734A0F), location: 1)]),
                center: CGPoint(x: kx - kr * 0.4, y: ky - kr * 0.4), startRadius: 0, endRadius: kr * 1.1))
        }
        .frame(width: width, height: width * 0.92)
    }
}

/// Keeps changing an angle + sideways jitter while `on`.
struct Wobble: ViewModifier {
    let on: Bool
    var scale: CGFloat = 1
    @State private var angle: Double = 0
    @State private var dx: CGFloat = 0
    @State private var k = 0
    private let timer = Timer.publish(every: 0.085, on: .main, in: .common).autoconnect()
    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle * 0.9), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.5)
            .rotation3DEffect(.degrees(Double(dx) * 1.2 * Double(scale)), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .rotationEffect(.degrees(angle), anchor: .bottom)
            .offset(x: dx * scale)
            .animation(.linear(duration: 0.06), value: angle)
            .onReceive(timer) { _ in
                guard on else { if angle != 0 || dx != 0 { angle = 0; dx = 0 }; return }
                k += 1
                angle = Double(k % 2 == 0 ? 1 : -1) * Double.random(in: 7...16)
                dx = CGFloat.random(in: -10...10)
            }
    }
}

/// Your cup over your dice. Shake the phone (or hold the button) and it rattles; stop and it slams down.
/// Tap the cup to lift it and peek, tap again to cover.
struct MyCupView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    @StateObject private var motion = MotionFeed()
    @State private var lifted = false
    @State private var squash: CGFloat = 1
    @State private var drop: CGFloat = 0
    @State private var seenSlams = 0
    @State private var pressed = false
    private let tick = Timer.publish(every: 0.12, on: .main, in: .common).autoconnect()

    var body: some View {
        let me = st.me
        let needsRoll = me?.needsRoll ?? false
        VStack(spacing: 8) {
            ZStack(alignment: .bottom) {
                FeltTray(spacing: 8, vertical: 20) {
                    ForEach(0..<(me?.dice.count ?? 0), id: \.self) { i in
                        let v = me?.dice[i] ?? 0
                        DieView(value: v, size: 38, selected: hit(v), animateOnAppear: false, delay: Double(i) * 0.05)
                    }
                }
                DiceCupView(width: 250)
                    .scaleEffect(x: 2 - squash, y: squash, anchor: .bottom)
                    .modifier(Wobble(on: vm.cupShaking))
                    .offset(y: (lifted && !needsRoll ? -125 : 0) + drop)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: lifted)
                    .onTapGesture {
                        guard !needsRoll else { return }
                        lifted.toggle()
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
            }
            .frame(height: 240, alignment: .bottom)
            if needsRoll {
                Text(vm.cupShaking ? "🫨 搖搖搖…停下來就蓋下去!" : "搖手機搖骰盅!(或按住下面的按鈕)")
                    .bold().foregroundColor(kGold).frame(maxWidth: .infinity)
                Text(pressed ? "放開就蓋下!" : "✊ 按住搖骰")
                    .font(.title3).bold().foregroundColor(.black)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(kGold.opacity(pressed ? 0.75 : 1)))
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { _ in if !pressed { pressed = true; vm.cupHold(true) } }
                        .onEnded { _ in pressed = false; vm.cupHold(false) })
            } else {
                Text(lifted ? "點骰盅蓋回去" : "點骰盅偷看你的骰子 👀").font(.footnote).foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .onAppear { seenSlams = vm.cupSlams; motion.start { vm.motion($0) } }
        .onDisappear { motion.stop() }
        .onChange(of: st.round) { _ in lifted = false }
        .onReceive(tick) { _ in
            guard vm.cupShaking else { return }
            SoundKit.shared.playShakeTick()
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.5)
        }
        .onChange(of: vm.cupSlams) { n in
            guard n != seenSlams else { return }
            seenSlams = n
            drop = -40
            withAnimation(.easeIn(duration: 0.11)) { drop = 0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
                SoundKit.shared.playSlam()
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                squash = 0.86
                withAnimation(.spring(response: 0.25, dampingFraction: 0.35)) { squash = 1 }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { lifted = true }
        }
    }

    private func hit(_ v: Int) -> Bool {
        guard let b = st.bid, (1...6).contains(v) else { return false }
        return v == b.face || (!st.zhai && b.face != 1 && v == 1)
    }
}

/// Someone else's cup, small: wobbles while they shake.
struct OtherCupView: View {
    let shaking: Bool
    let rolled: Bool
    var body: some View {
        DiceCupView(width: 48)
            .modifier(Wobble(on: shaking, scale: 0.3))
            .opacity(rolled || shaking ? 1 : 0.45)
    }
}
