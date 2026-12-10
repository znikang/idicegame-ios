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
                    Text("我的骰子(只有你看得到)").font(.subheadline).bold()
                    FeltTray(spacing: 8, vertical: 20) {
                        ForEach(0..<me.dice.count, id: \.self) { i in
                            DieView(value: me.dice[i], size: 48, selected: hit(me.dice[i]), delay: Double(i) * 0.07, haptic: true)
                        }
                    }
                    if me.needsRoll {
                        Button { vm.roll() } label: { Text("🎲 擲骰(或搖手機)").font(.title3).frame(maxWidth: .infinity).padding(.vertical, 6) }
                            .buttonStyle(GoldButtonStyle())
                    } else if st.amTurn && st.allRolled {
                        picker
                    }
                }
                ForEach(st.players.filter { $0.connected && $0.inRound && $0.id != st.you }) { p in
                    HStack(spacing: 4) {
                        Text((p.bot ? "🤖 " : (p.host ? "👑 " : "")) + p.name + (p.id == st.turnId ? "・喊中" : ""))
                            .font(.subheadline).bold().lineLimit(1)
                        Spacer()
                        if p.needsRoll { Text("…擲骰中").font(.caption).foregroundColor(.secondary) }
                        ForEach(0..<p.dice.count, id: \.self) { i in
                            DieView(value: p.dice[i], size: 26, animateOnAppear: false, delay: Double(i) * 0.04, rollKey: p.rolls)
                        }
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
        .onChange(of: st.me?.dice ?? []) { d in
            if st.me?.needsRoll == false && d.contains(where: { (1...6).contains($0) }) { SoundKit.shared.playRoll() }
        }
    }

    private var statusLine: String {
        if !st.allRolled { return st.me?.needsRoll == true ? "搖手機或按「擲骰」" : "等其他人擲骰…" }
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
