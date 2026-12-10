import SwiftUI
import UIKit

let EMOTES = ["😏", "😱", "🙏", "😂", "🤫", "😈"]

/// Shows a player's latest quick reaction for a couple of seconds (keyed by its sequence number).
struct EmoteBubble: View {
    let p: PlayerView?
    var size: CGFloat = 26
    @State private var shown = false
    @State private var seen: Int?

    var body: some View {
        let seq = p?.emoteSeq ?? 0
        Text(p?.emote ?? "")
            .font(.system(size: size))
            .scaleEffect(shown ? 1 : 0.3)
            .opacity(shown ? 1 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.45), value: shown)
            .onAppear { seen = seq }
            .onChange(of: seq) { s in
                guard s != seen else { return }
                seen = s
                shown = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if seen == s { shown = false } }
            }
            .allowsHitTesting(false)
    }
}

private struct OldMaidHeader: View {
    @ObservedObject var vm: GameController
    let st: StateView
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("房號 \(st.code)・👻 抽鬼牌").font(.headline)
                Text("第 \(st.round) / \(st.rounds) 局").font(.footnote).foregroundColor(.secondary)
            }
            Spacer()
            Button("說明") { vm.showRules = true }
            Button("離開") { vm.leave() }.padding(.leading, 8)
        }
    }
}

private struct SeatChip: View {
    let p: PlayerView
    let st: StateView
    var body: some View {
        let drawing = p.id == st.turnId
        let target = p.id == st.target
        let hl = drawing || target
        let pink = Color(red: 1, green: 0.54, blue: 0.5)
        VStack(spacing: 4) {
            Text((p.bot ? "🤖 " : (p.host ? "👑 " : "")) + p.name).font(.caption).bold().lineLimit(1)
            if p.place >= 0 {
                Text("✅ 第 \(p.place + 1) 個出完").font(.caption2).foregroundColor(kGold)
            } else {
                HStack(spacing: 4) {
                    CardBackView(width: 18)
                    Text("× \(p.count)").font(.subheadline).bold()
                }
            }
            Text(drawing ? "抽牌中…" : (target ? "被抽" : " "))
                .font(.caption2).foregroundColor(hl ? kGold : .secondary)
        }
        .frame(width: 88)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(hl ? kGold.opacity(0.22) : Color.black.opacity(0.3)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(drawing ? kGold : (target ? pink : .clear), lineWidth: 2))
        .overlay(alignment: .topTrailing) { EmoteBubble(p: p).offset(x: 6, y: -12) }
    }
}

/// A row of cards (nil = face down), overlapped to fit; the card at `aim` rises with a pointing finger.
private struct CardRowView: View {
    let cards: [Int?]
    let cw: CGFloat
    let aim: Int?
    let aimColor: Color
    var onTap: ((Int) -> Void)?

    var body: some View {
        GeometryReader { geo in
            let n = cards.count
            let step = n <= 1 ? 0 : min(cw * 0.8, (geo.size.width - cw) / CGFloat(n - 1))
            let left = (geo.size.width - cw - step * CGFloat(max(0, n - 1))) / 2
            ZStack(alignment: .topLeading) {
                ForEach(Array(cards.enumerated()), id: \.offset) { i, c in
                    let aimed = i == aim
                    ZStack {
                        if let c { CardFaceView(card: c, width: cw) } else { CardBackView(width: cw) }
                        if aimed {
                            RoundedRectangle(cornerRadius: cw * 0.14).strokeBorder(aimColor, lineWidth: 3)
                                .frame(width: cw, height: cw * 1.42)
                        }
                    }
                    .offset(x: left + step * CGFloat(i), y: aimed ? 0 : 22)
                    .animation(.spring(response: 0.3, dampingFraction: 0.55), value: aimed)
                    .onTapGesture { onTap?(i) }
                    if aimed {
                        Text("👆").font(.system(size: 22))
                            .offset(x: left + step * CGFloat(i) + cw * 0.25, y: cw * 1.42 + 4)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
        .frame(height: cw * 1.42 + 34)
    }
}

struct PlayOldMaidView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    @State private var picked: Int?     // your own pick shows instantly; tap it again to pull it out

    private var shownAim: Int? { st.amTurn ? (picked ?? st.aim) : st.aim }
    private func pick(_ i: Int) {
        if i == shownAim { vm.draw(i); picked = nil }
        else { picked = i; vm.aim(i); UISelectionFeedbackGenerator().selectionChanged() }
    }

    private var target: PlayerView? { st.players.first { $0.id == st.target } }
    private let pink = Color(red: 1, green: 0.54, blue: 0.5)

    private var lastLine: String? {
        guard st.drawSeq > 0 else { return nil }
        let cardName = st.drawCard.map { Cards.name($0) } ?? ""
        if st.drawBy == st.you {
            if st.drawCard == Cards.JOKER { return "你抽到鬼牌了 😱" }
            return st.drawPair.isEmpty ? "你抽到 \(cardName),沒配對" : "你抽到 \(cardName),配成一對丟掉!"
        }
        if st.drawFrom == st.you {
            if st.drawCard == Cards.JOKER { return "\(st.nameOf(st.drawBy)) 抽走了你的鬼牌 😏" }
            return "\(st.nameOf(st.drawBy)) 抽走了你的 \(cardName)" + (st.drawPair.isEmpty ? "" : ",他配成一對")
        }
        return "\(st.nameOf(st.drawBy)) 抽了 \(st.nameOf(st.drawFrom)) 一張," + (st.drawPair.isEmpty ? "沒配對" : "配成一對丟掉")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            OldMaidHeader(vm: vm, st: st)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(st.players.filter { $0.connected && $0.inRound && $0.id != st.you }) { SeatChip(p: $0, st: st) }
                }
                .padding(.top, 12).padding(.trailing, 8)
            }
            Text(st.amTurn ? "輪到你:抽 \(target?.name ?? "") 的一張牌"
                 : (st.amTarget ? "\(st.nameOf(st.turnId)) 要抽你的牌!" : "\(st.nameOf(st.turnId)) 正在抽 \(target?.name ?? "") 的牌"))
                .font(.subheadline).bold().foregroundColor(st.amTurn || st.amTarget ? kGold : .primary)
            FeltTray(spacing: 4, vertical: 14) {
                if let t = target, !st.amTarget {
                    CardRowView(cards: Array(repeating: nil, count: t.count), cw: 44, aim: shownAim, aimColor: kGold,
                                onTap: st.amTurn ? { (i: Int) in pick(i) } : nil)
                } else {
                    Text(st.amTarget ? "他正在挑你的牌 👇" : " ").foregroundColor(.white.opacity(0.75)).frame(height: 40)
                }
            }
            if let line = lastLine {
                HStack(spacing: 2) {
                    Text(line).font(.subheadline)
                    Spacer()
                    ForEach(st.drawPair, id: \.self) { CardFaceView(card: $0, width: 26) }
                }
            }
            if st.amTurn {
                Button { if let a = shownAim { vm.draw(a); picked = nil } } label: {
                    Text(shownAim == nil ? "先選一張牌" : "抽這張!(或再點一下那張牌)").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(GoldButtonStyle()).disabled(shownAim == nil)
            }
            Spacer(minLength: 0)
            if let me = st.me, !st.spectating {
                HStack {
                    Text(me.place >= 0 ? "✅ 你第 \(me.place + 1) 個出完了" : "我的牌(\(me.cards?.count ?? 0))").bold()
                    EmoteBubble(p: me, size: 22)
                    Spacer()
                    if me.place < 0 { Button(st.amTarget ? "🔀 洗牌!" : "🔀 洗牌") { vm.shuffleHand() } }
                }
                if me.place < 0 {
                    CardRowView(cards: (me.cards ?? []).map { Optional($0) }, cw: 46, aim: st.amTarget ? st.aim : nil, aimColor: Color(red: 1, green: 0.32, blue: 0.32))
                }
                if st.amTarget && st.aim != nil {
                    Text("👆 \(st.nameOf(st.turnId)) 正指著這張").font(.footnote).foregroundColor(pink)
                }
                HStack {
                    ForEach(EMOTES, id: \.self) { e in
                        Button { vm.emote(e) } label: {
                            Text(e).font(.system(size: 26)).padding(6)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.15)))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(16)
        .overlay { DrawRevealView(st: st) }
        .onChange(of: st.drawSeq) { _ in
            picked = nil
            SoundKit.shared.playCard()
            if st.drawCard == Cards.JOKER { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
        }
        .onChange(of: st.turnId) { _ in picked = nil }
        .onChange(of: st.aim) { a in
            if a == nil { picked = nil }
            if st.amTarget && a != nil { UISelectionFeedbackGenerator().selectionChanged() }   // feel the finger on your cards
        }
    }
}

/// The moment of the draw: the card is pulled out face down, then flips — for the drawer (what you got)
/// and the one drawn from (what you lost). Everyone else sees the back slide by. Keyed by drawSeq.
private struct DrawRevealView: View {
    let st: StateView
    @State private var shownSeq: Int?
    @State private var active = false
    @State private var rise: CGFloat = 0
    @State private var flipped = false
    @State private var fade: Double = 1

    private var mine: Bool { st.drawBy == st.you || st.drawFrom == st.you }

    var body: some View {
        ZStack {
            if active {
                let card = st.drawCard
                let joker = card == Cards.JOKER && mine
                (joker ? Color(red: 0.48, green: 0.25, blue: 0.77).opacity(0.6) : Color.black.opacity(0.4)).ignoresSafeArea()
                VStack(spacing: 20) {
                    ZStack {
                        if flipped, let c = card { CardFaceView(card: c, width: 110) } else { CardBackView(width: 110) }
                    }
                    .rotation3DEffect(.degrees(flipped ? 0 : 180), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                    .scaleEffect(0.6 + 0.6 * rise)
                    .offset(y: (1 - rise) * 420)
                    Text(caption(joker: joker)).font(.system(size: 24, weight: .black)).foregroundColor(.white)
                    if flipped && st.drawBy == st.you && !st.drawPair.isEmpty {
                        HStack(spacing: 6) { ForEach(st.drawPair, id: \.self) { CardFaceView(card: $0, width: 46) } }
                    }
                }
            }
        }
        .opacity(fade)
        .allowsHitTesting(false)
        .onAppear { shownSeq = st.drawSeq }
        .onChange(of: st.drawSeq) { seq in
            guard seq != shownSeq, seq > 0 else { return }
            shownSeq = seq
            run(seq)
        }
    }

    private func caption(joker: Bool) -> String {
        if !mine { return "\(st.nameOf(st.drawBy)) 抽走 \(st.nameOf(st.drawFrom)) 一張" + (st.drawPair.isEmpty ? "" : " → 配對!") }
        if !flipped { return st.drawBy == st.you ? "抽到…" : "被抽走…" }
        if joker { return st.drawBy == st.you ? "😱 鬼牌!" : "😏 鬼牌送出去了!" }
        if st.drawBy == st.you { return st.drawPair.isEmpty ? "沒配到…" : "配對!丟掉一對 ✨" }
        return "被抽走了"
    }

    private func run(_ seq: Int) {
        rise = 0; flipped = false; fade = 1; active = true
        withAnimation(.easeOut(duration: 0.38)) { rise = 1 }
        let canFlip = mine && st.drawCard != nil
        if canFlip {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.63) {
                guard shownSeq == seq else { return }
                withAnimation(.easeInOut(duration: 0.42)) { flipped = true }
            }
        }
        let hold = (canFlip ? 1.05 : 0.63) + (st.drawCard == Cards.JOKER ? 1.3 : 1.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
            guard shownSeq == seq else { return }
            withAnimation(.easeIn(duration: 0.3)) { fade = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + hold + 0.32) {
            if shownSeq == seq { active = false }
        }
    }
}

struct RevealOldMaidView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    private let purple = Color(red: 0.81, green: 0.58, blue: 0.85)

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    OldMaidHeader(vm: vm, st: st)
                    Text("👻 \(st.nameOf(st.loserId)) 拿著鬼牌!").font(.title2).bold().foregroundColor(purple)
                    if st.winnerId != nil {
                        Text("🏆 \(st.nameOf(st.winnerId)) 最先出完").bold().foregroundColor(kGold)
                    }
                    ForEach(st.players.filter { $0.connected && $0.inRound }.sorted { ($0.place < 0 ? 99 : $0.place) < ($1.place < 0 ? 99 : $1.place) }) { p in
                        let lose = p.id == st.loserId
                        let win = p.id == st.winnerId
                        HStack {
                            Text(lose ? "👻" : "\(p.place + 1)").bold().frame(width: 30, alignment: .leading)
                            Text(p.name).bold()
                            Spacer()
                            if lose { CardFaceView(card: Cards.JOKER, width: 26).padding(.trailing, 6) }
                            Text("+\(p.delta)").font(.title3).bold().foregroundColor(p.delta > 0 ? kGold : .secondary)
                            Text("總分 \(p.score)").font(.footnote).foregroundColor(.secondary)
                        }
                        .padding(12)
                        .casinoPanel(highlight: win)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(lose ? purple : .clear, lineWidth: 2))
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
