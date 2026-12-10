import SwiftUI
import UIKit

private let redSuit = Color(red: 0.83, green: 0.18, blue: 0.18)
private let blackSuit = Color(red: 0.11, green: 0.14, blue: 0.20)

/// A playing card face: rank + suit in the corner, a big suit in the corner opposite.
struct CardFaceView: View {
    let card: Int
    var width: CGFloat = 46
    var selected = false

    var body: some View {
        if card == Cards.JOKER { joker } else { face }
    }

    private var joker: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
        let purple = Color(red: 0.48, green: 0.25, blue: 0.77)
        return ZStack {
            shape.fill(Color(red: 0.95, green: 0.91, blue: 1))
                .shadow(color: .black.opacity(selected ? 0.4 : 0.2), radius: selected ? 5 : 1.5, y: 1)
            shape.strokeBorder(selected ? kGold : purple, lineWidth: selected ? 2.5 : 1)
            VStack(spacing: 0) {
                Text("🃏").font(.system(size: width * 0.48))
                Text("鬼").font(.system(size: width * 0.28, weight: .black)).foregroundColor(purple)
            }
        }
        .frame(width: width, height: width * 1.42)
    }

    @ViewBuilder private var face: some View {
        let color = Cards.isRed(card) ? redSuit : blackSuit
        let shape = RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(selected ? Color(red: 1, green: 0.965, blue: 0.86) : .white)
                .shadow(color: .black.opacity(selected ? 0.4 : 0.2), radius: selected ? 5 : 1.5, y: 1)
            shape.strokeBorder(selected ? kGold : Color.black.opacity(0.2), lineWidth: selected ? 2.5 : 0.5)
            VStack(spacing: -width * 0.06) {
                Text(Cards.RANKS[Cards.rank(card)]).font(.system(size: width * 0.32, weight: .bold))
                    .kerning(-1)
                Text(Cards.SUITS[Cards.suit(card)]).font(.system(size: width * 0.26))
            }
            .foregroundColor(color)
            .padding(.leading, width * 0.07).padding(.top, width * 0.04)
            Text(Cards.SUITS[Cards.suit(card)]).font(.system(size: width * 0.55)).foregroundColor(color)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, width * 0.08).padding(.bottom, width * 0.02)
        }
        .frame(width: width, height: width * 1.42)
    }
}

/// The back of a card: wine red with a gold frame and lattice.
struct CardBackView: View {
    var width: CGFloat = 18
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.14, style: .continuous)
        ZStack {
            shape.fill(Color(red: 0.42, green: 0.10, blue: 0.16))
            Canvas { ctx, sz in
                let r = CGRect(origin: .zero, size: sz).insetBy(dx: sz.width * 0.1, dy: sz.width * 0.1)
                ctx.stroke(Path(r), with: .color(kGold.opacity(0.8)), lineWidth: 1)
                var p = Path()
                let step = r.width / 3
                var x = r.minX - r.height
                while x < r.maxX + r.height {
                    p.move(to: CGPoint(x: x, y: r.minY)); p.addLine(to: CGPoint(x: x + r.height, y: r.maxY))
                    p.move(to: CGPoint(x: x + r.height, y: r.minY)); p.addLine(to: CGPoint(x: x, y: r.maxY))
                    x += step
                }
                var c = ctx
                c.clip(to: Path(r))
                c.stroke(p, with: .color(kGold.opacity(0.35)), lineWidth: 0.7)
            }
            shape.strokeBorder(Color.white.opacity(0.8), lineWidth: 1)
        }
        .frame(width: width, height: width * 1.42)
        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
    }
}

/// Host's game picker in the lobby.
struct ModePickerView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    var body: some View {
        if st.amHost {
            Text("玩什麼").bold()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    Button("🎲 骰子") { vm.setMode(.dice) }.buttonStyle(.bordered).tint(st.mode == .dice ? kGold : .gray)
                    Button("🃏 大老二 2–4 人") { vm.setMode(.bigtwo) }.buttonStyle(.bordered).tint(st.mode == .bigtwo ? kGold : .gray)
                    Button("👻 抽鬼牌") { vm.setMode(.oldmaid) }.buttonStyle(.bordered).tint(st.mode == .oldmaid ? kGold : .gray)
                    Button("🗣️ 吹牛") { vm.setMode(.liar) }.buttonStyle(.bordered).tint(st.mode == .liar ? kGold : .gray)
                }
            }
        } else {
            Text("遊戲:" + modeLabel(st.mode)).bold()
        }
    }
}

func modeLabel(_ m: Mode) -> String {
    switch m { case .dice: return "🎲 骰子"; case .bigtwo: return "🃏 大老二"; case .oldmaid: return "👻 抽鬼牌"; case .liar: return "🗣️ 吹牛" }
}

/// Lobby helper: why the host can't start yet (nil = OK).
func startHint(_ st: StateView) -> String? {
    let n = st.players.filter { $0.connected }.count
    if st.mode == .bigtwo && n > BIGTWO_MAX { return "大老二最多 \(BIGTWO_MAX) 人,請移除一些玩家" }
    if n < 2 { return "至少要 2 位玩家才能開始,等其他人加入…" }
    return nil
}

private struct BigTwoHeader: View {
    @ObservedObject var vm: GameController
    let st: StateView
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("房號 \(st.code)・🃏 大老二").font(.headline)
                Text("第 \(st.round) / \(st.rounds) 局").font(.footnote).foregroundColor(.secondary)
            }
            Spacer()
            Button("說明") { vm.showRules = true }
            Button("離開") { vm.leave() }.padding(.leading, 8)
        }
    }
}

private struct OpponentChip: View {
    let p: PlayerView
    let isTurn: Bool
    var body: some View {
        VStack(spacing: 4) {
            Text((p.bot ? "🤖 " : (p.host ? "👑 " : "")) + p.name).font(.caption).bold().lineLimit(1)
            HStack(spacing: 4) {
                CardBackView(width: 18)
                Text("× \(p.count)").font(.subheadline).bold()
            }
            Text(isTurn ? "出牌中…" : (p.passed ? "過" : " "))
                .font(.caption2).foregroundColor(isTurn ? kGold : .secondary)
        }
        .frame(width: 88)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(isTurn ? kGold.opacity(0.22) : Color.black.opacity(0.3)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isTurn ? kGold : .clear, lineWidth: 2))
    }
}

struct PlayBigTwoView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    @State private var sel: Set<Int> = []
    @State private var bySuit = false
    @State private var hintIdx = 0

    private var hand: [Int] {
        let h = st.me?.cards ?? []
        return bySuit ? h.sorted { (Cards.suit($0), $0) < (Cards.suit($1), $1) } : h.sorted()
    }
    private var last: Combo? { st.lastCards.isEmpty ? nil : BigTwo.classify(st.lastCards) }
    private var combo: Combo? { BigTwo.classify(Array(sel)) }
    private var canPlay: Bool {
        guard st.amTurn, let c = combo else { return false }
        if let m = st.must, !c.cards.contains(m) { return false }
        if let l = last, !c.beats(l) { return false }
        return true
    }
    private var tableLine: String {
        if let l = last { return "\(st.nameOf(st.lastBy)) 出了 \(st.lastKind ?? l.kind.label)" }
        if let m = st.must { return "\(st.nameOf(st.turnId)) 先出,要包含 \(Cards.name(m))" }
        return "\(st.nameOf(st.turnId)) 自由出牌"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BigTwoHeader(vm: vm, st: st)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(st.players.filter { $0.connected && $0.inRound && $0.id != st.you }) { p in
                        OpponentChip(p: p, isTurn: p.id == st.turnId)
                    }
                }
            }
            Text(tableLine).font(.subheadline).bold()
            FeltTray(spacing: 4, vertical: 22) {
                if st.lastCards.isEmpty {
                    Text("(桌上沒有牌)").foregroundColor(.white.opacity(0.6)).frame(height: 64)
                } else {
                    ForEach(st.lastCards.sorted(), id: \.self) { CardFaceView(card: $0, width: 46) }
                }
            }
            Text(statusLine).bold().foregroundColor(st.amTurn ? kGold : .secondary)
            Spacer(minLength: 0)
            if st.me != nil && !st.spectating {
                HStack {
                    Text("我的牌(\(hand.count))").bold()
                    Spacer()
                    Button(bySuit ? "依點數排" : "依花色排") { bySuit.toggle() }
                }
                HandFanView(hand: hand, sel: sel) { c in
                    if sel.contains(c) { sel.remove(c) } else { sel.insert(c) }
                }
                HStack(spacing: 8) {
                    Button {
                        let legal = BigTwo.legalPlays(hand, last: last, must: st.must)
                        if !legal.isEmpty { sel = Set(legal[hintIdx % legal.count].cards); hintIdx += 1 }
                    } label: { Text("提示").frame(maxWidth: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.bordered).disabled(!st.amTurn)
                    Button { vm.pass(); sel = [] } label: { Text("過").frame(maxWidth: .infinity).padding(.vertical, 6) }
                        .buttonStyle(.bordered).disabled(!st.amTurn || last == nil)
                    Button { vm.play(Array(sel)); sel = [] } label: {
                        Text(combo != nil && !sel.isEmpty ? "出 \(combo!.kind.label)" : "出牌").frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(GoldButtonStyle()).disabled(!canPlay)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .onChange(of: st.me?.cards ?? []) { cards in sel = sel.intersection(cards) }
        .onChange(of: st.lastCards) { cards in
            hintIdx = 0
            if !cards.isEmpty { SoundKit.shared.playCard() }
        }
    }

    private var statusLine: String {
        if st.spectating { return "本局觀戰中,下一局自動加入" }
        if st.amTurn { return last == nil ? "輪到你了:自由出牌" : "輪到你了:出更大的 \(last!.kind.label),或按「過」" }
        return "等 \(st.nameOf(st.turnId)) 出牌…"
    }
}

/// My cards, overlapped to fit the width; tapped cards rise.
private struct HandFanView: View {
    let hand: [Int]
    let sel: Set<Int>
    var onTap: (Int) -> Void
    var body: some View {
        GeometryReader { geo in
            let cw: CGFloat = 48
            let n = hand.count
            let step = n <= 1 ? 0 : min(cw * 0.78, (geo.size.width - cw) / CGFloat(n - 1))
            ZStack(alignment: .topLeading) {
                ForEach(Array(hand.enumerated()), id: \.element) { i, c in
                    CardFaceView(card: c, width: cw, selected: sel.contains(c))
                        .offset(x: step * CGFloat(i), y: sel.contains(c) ? 0 : 18)
                        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: sel.contains(c))
                        .onTapGesture { onTap(c) }
                }
            }
        }
        .frame(height: 96)
    }
}

struct RevealBigTwoView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    BigTwoHeader(vm: vm, st: st)
                    Text("🏆 \(st.nameOf(st.winnerId)) 先出完了!").font(.title2).bold().foregroundColor(kGold)
                        .shadow(color: kGold.opacity(0.7), radius: 8)
                    ForEach(st.players.filter { $0.connected && $0.inRound }.sorted { $0.delta > $1.delta }) { p in
                        let win = p.id == st.winnerId
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text((win ? "🏆 " : "") + p.name).bold()
                                Spacer()
                                Text((p.delta > 0 ? "+" : "") + "\(p.delta)").font(.title3).bold()
                                    .foregroundColor(p.delta >= 0 ? kGold : Color(red: 1, green: 0.54, blue: 0.5))
                                Text("總分 \(p.score)").font(.footnote).foregroundColor(.secondary)
                            }
                            let left = (p.cards ?? []).sorted()
                            if !left.isEmpty {
                                Text("剩 \(left.count) 張").font(.caption).foregroundColor(.secondary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: -10) { ForEach(left, id: \.self) { CardFaceView(card: $0, width: 30) } }
                                }
                            }
                        }
                        .padding(12)
                        .casinoPanel(highlight: win)
                    }
                    if st.amHost {
                        Button { vm.nextRound() } label: {
                            Text(st.round >= st.rounds ? "看總結果" : "下一局").frame(maxWidth: .infinity).padding(.vertical, 6)
                        }.buttonStyle(GoldButtonStyle()).padding(.top, 8)
                    } else { Text("等房主繼續…").foregroundColor(.secondary) }
                }.padding(20)
            }
            ConfettiView()
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                SoundKit.shared.playWin()
                Celebrate.haptic()
            }
        }
    }
}
