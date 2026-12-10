import SwiftUI

struct ContentView: View {
    @StateObject private var vm = GameController()
    @AppStorage("name") private var name = ""
    @State private var scanning = false

    var body: some View {
        Group {
            if vm.role == .none {
                HomeView(name: $name, onHost: { vm.host(name.isEmpty ? "房主" : name) }, onBrowse: { vm.browse() },
                         onRules: { vm.showRules = true }, onScan: { scanning = true }, status: vm.status)
            } else if vm.role == .joining {
                RoomListView(rooms: vm.rooms, status: vm.status,
                             onJoin: { vm.join($0, name: name.isEmpty ? "玩家" : name) },
                             onBack: { vm.leave() }, onScan: { scanning = true })
            } else if let st = vm.state {
                switch st.phase {
                case .LOBBY: LobbyView(vm: vm, st: st)
                case .ROLLING: PlayView(vm: vm, st: st)
                case .PLAYING:
                    if st.mode == .oldmaid { PlayOldMaidView(vm: vm, st: st) }
                    else if st.mode == .liar { PlayLiarView(vm: vm, st: st) }
                    else { PlayBigTwoView(vm: vm, st: st) }
                case .REVEAL:
                    if st.mode == .bigtwo { RevealBigTwoView(vm: vm, st: st) }
                    else if st.mode == .oldmaid { RevealOldMaidView(vm: vm, st: st) }
                    else if st.mode == .liar { RevealLiarView(vm: vm, st: st) }
                    else { RevealView(vm: vm, st: st) }
                case .OVER: OverView(vm: vm, st: st)
                }
            } else {
                VStack { ProgressView(); Text(vm.status.isEmpty ? "連線中…" : vm.status).padding(.top, 8) }
            }
        }
        .tint(kGold)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CasinoBackground().ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sheet(isPresented: $vm.showRules) { RulesView() }
        .fullScreenCover(isPresented: $scanning) {
            ScanSheet { code in
                scanning = false
                vm.joinFromText(code, name: name.isEmpty ? "玩家" : name)
            }
        }
        // a room QR scanned with the iPhone Camera app opens idice://join?…
        .onOpenURL { url in vm.joinFromText(url.absoluteString, name: name.isEmpty ? "玩家" : name) }
    }
}

// MARK: Home

/// e.g. "build 57 (a1b2c3d)" — written into Info.plist by the build-info script phase.
let buildInfo: String = {
    let info = Bundle.main.infoDictionary ?? [:]
    let n = info["CFBundleVersion"] as? String ?? "?"
    let h = info["GitCommit"] as? String ?? ""
    return h.isEmpty ? "build \(n)" : "build \(n) (\(h))"
}()

struct HomeView: View {
    @Binding var name: String
    var onHost: () -> Void
    var onBrowse: () -> Void
    var onRules: () -> Void
    var onScan: () -> Void
    var status: String
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Text("🎲 骰子對戰").font(.system(size: 38, weight: .black)).foregroundColor(kGold)
                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
            Text("同一個 Wi-Fi 就能一起玩・拿出比牌").foregroundColor(.secondary)
            TextField("你的名字", text: $name)
                .textFieldStyle(.roundedBorder).padding(.top, 20)
            Button(action: onHost) {
                Text("開房間(當房主)").font(.title3).frame(maxWidth: .infinity).padding(.vertical, 8)
            }.buttonStyle(GoldButtonStyle())
            Button(action: onBrowse) {
                Text("找房間加入").font(.title3).frame(maxWidth: .infinity).padding(.vertical, 8)
            }.buttonStyle(.bordered)
            Button(action: onScan) {
                Text("📷 掃描 QR 加入").font(.title3).frame(maxWidth: .infinity).padding(.vertical, 8)
            }.buttonStyle(.bordered)
            if !status.isEmpty {
                Text(status).font(.footnote).multilineTextAlignment(.center)
                    .foregroundColor(Color(red: 1, green: 0.54, blue: 0.5))
            }
            Button("📖 玩法說明", action: onRules).padding(.top, 4)
            Spacer()
            Text("版本 v\(GAME_VERSION)・iOS \(buildInfo)").font(.caption).foregroundColor(.secondary)
        }.padding(24)
    }
}

// MARK: Room list

struct RoomListView: View {
    let rooms: [Room]
    let status: String
    var onJoin: (Room) -> Void
    var onBack: () -> Void
    var onScan: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Button("← 返回", action: onBack); Spacer(); Button("📷 掃描 QR", action: onScan) }
            Text("附近的房間").font(.title2).bold()
            Text(status).font(.footnote).foregroundColor(.secondary)
            if rooms.isEmpty { HStack { Spacer(); ProgressView().padding(.top, 40); Spacer() } }
            ForEach(rooms) { r in
                Button { onJoin(r) } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("\(r.hostName) 的房間").font(.headline)
                            Text("房號 \(r.code)").font(.footnote).foregroundColor(.secondary)
                        }
                        Spacer(); Text("加入 →").foregroundColor(kGold)
                    }.padding().casinoPanel()
                }.buttonStyle(.plain)
            }
            Spacer()
        }.padding(24)
    }
}

// MARK: shared header

private struct HeaderView: View {
    let st: StateView
    var onLeave: () -> Void
    var onRules: () -> Void = {}
    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("房號 \(st.code)").font(.headline)
                if st.phase != .LOBBY {
                    Text("第 \(st.round) / \(st.rounds) 局・還有 \(st.remaining) 顆要拿出")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
            Spacer(); Button("說明", action: onRules); Button("離開", action: onLeave).padding(.leading, 8)
        }
        if st.hostVer != GAME_VERSION {
            Text("⚠ 版本不同:房主 \(st.hostVer.isEmpty ? "是舊版" : "v" + st.hostVer),你 v\(GAME_VERSION)。請大家都更新到最新版,否則可能不同步。")
                .font(.footnote).foregroundColor(Color(red: 1, green: 0.54, blue: 0.5))
        }
    }
}

// MARK: Lobby

struct LobbyView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    @AppStorage("hotspotOn") private var hotspotOn = false
    @AppStorage("hotspotSSID") private var hotspotSSID = ""
    @AppStorage("hotspotPass") private var hotspotPass = ""
    @State private var showHotspot = false
    private var hotspotKey: String { hotspotOn ? hotspotSSID + "\u{1}" + hotspotPass : "" }
    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 14) {
            HeaderView(st: st, onLeave: { vm.leave() }, onRules: { vm.showRules = true })
            if st.amHost {
                VStack(spacing: 8) {
                    if let inv = vm.invite {
                        QRImage(text: inv.url)
                            .frame(width: 200, height: 200)
                            .padding(10).background(Color.white).cornerRadius(12)
                        Text("其他人用 App 或相機掃這個 QR code 就能加入").font(.footnote).foregroundColor(.secondary)
                        if let s = inv.ssid {
                            Text("掃了會自動連上熱點「\(s)」").font(.caption).foregroundColor(kGold)
                        }
                    } else {
                        Text("取得網路位址中…").foregroundColor(.secondary)
                    }
                    DisclosureGroup(isExpanded: $showHotspot) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("1. 到「設定 → 個人熱點」打開「允許其他人加入」。\n2. 在下面填熱點名稱(就是這支 iPhone 的名稱)和密碼,App 會記住。\n3. 打開下面的開關,別人掃 QR code 就會自動連上你的熱點並進房。")
                                .font(.caption).foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            TextField("熱點名稱(iPhone 名稱)", text: $hotspotSSID)
                                .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                            TextField("熱點密碼", text: $hotspotPass)
                                .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                            Toggle("QR code 帶入我的熱點", isOn: $hotspotOn)
                        }
                        .padding(.top, 6)
                    } label: {
                        Text("沒有 Wi-Fi?用 iPhone 個人熱點").font(.subheadline)
                    }
                    .tint(kGold)
                    Button("更新 QR") { vm.refreshInvite() }.buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity)
                .onAppear { vm.refreshInvite(); showHotspot = hotspotOn }
                .onChange(of: hotspotKey) { _ in vm.refreshInvite() }
            }
            Text("玩家(\(st.players.filter { $0.connected }.count))").bold()
            ForEach(st.players.filter { $0.connected }) { p in
                HStack {
                    Text(p.host ? "👑" : (p.bot ? "🤖" : "🎲"))
                    Text(p.name + (p.id == st.you ? "(你)" : "")).font(.body)
                    Spacer()
                    if p.bot {
                        if st.amHost { Button("移除") { vm.removeBot(p.id) }.font(.caption) }
                    } else {
                        Text(p.ver.isEmpty ? "舊版" : "v\(p.ver)").font(.caption)
                            .foregroundColor(p.ver == st.hostVer ? .secondary : Color(red: 1, green: 0.54, blue: 0.5))
                    }
                }
            }
            ModePickerView(vm: vm, st: st).padding(.top, 8)
            if st.amHost && st.players.filter({ $0.connected }).count < (st.mode == .bigtwo ? BIGTWO_MAX : Game.MAX_PLAYERS) {
                Button("＋ 加電腦玩家") { vm.addBot() }.buttonStyle(.bordered)
                Text("一個人也能玩:加電腦玩家當對手。").font(.caption).foregroundColor(.secondary)
            }
            Spacer(minLength: 12)
            if st.amHost {
                Text("幾局分勝負").bold()
                HStack {
                    ForEach([1, 3, 5, 10], id: \.self) { n in
                        Button("\(n) 局") { vm.setRounds(n) }
                            .buttonStyle(.bordered)
                            .tint(st.rounds == n ? kGold : .gray)
                    }
                }
                let hint = startHint(st)
                let enough = hint == nil
                if let hint { Text(hint).foregroundColor(.secondary) }
                Button { vm.startGame() } label: {
                    Text("開始遊戲").font(.title3).frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(GoldButtonStyle()).padding(.top, 8).disabled(!enough)
            } else {
                Text("等房主開始…").foregroundColor(.secondary)
            }
        }.padding(24)
        }
    }
}

// MARK: Play

private struct MyRoll: Equatable { var dice: [Int]; var needsRoll: Bool; var round: Int }

struct PlayView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    @State private var picks: Set<Int> = []

    private var me: PlayerView? { st.me }
    private var stepKey: String { "\(st.round)-\(st.remaining)-\(st.pendingCall ?? -1)" }
    private var needsRoll: Bool { st.pendingCall == nil && (me?.needsRoll ?? false) }
    private var canRegret: Bool { st.amCaller && st.pendingCall == nil && st.allRolled && !(me?.usedRegret ?? true) }
    private var myRoll: MyRoll { MyRoll(dice: me?.dice ?? [], needsRoll: me?.needsRoll ?? true, round: st.round) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HeaderView(st: st, onLeave: { vm.leave() }, onRules: { vm.showRules = true })
                if st.spectating {
                    Text("本局觀戰中,下一局自動加入").font(.headline).foregroundColor(kGold)
                } else {
                    banner
                    myArea
                }
                Divider().padding(.vertical, 4)
                Text("其他玩家").font(.subheadline).bold().foregroundColor(.secondary)
                ForEach(st.players.filter { $0.connected && $0.inRound && $0.id != st.you }) { p in
                    OpponentRow(p: p, isCaller: p.id == st.callerId, pending: st.pendingCall != nil)
                }
            }.padding(20)
        }
        .onChange(of: myRoll) { r in   // use the new value, not `self` (may be the previous render)
            if !r.needsRoll && r.dice.contains(where: { (1...6).contains($0) }) { SoundKit.shared.playRoll() }
        }
        .onChange(of: stepKey) { _ in picks = [] }
        .onShake { vm.shakeRoll() }
    }

    @ViewBuilder private var banner: some View {
        if st.pendingCall == nil && !st.allRolled {
            if needsRoll { Text("搖手機或按「擲骰」").font(.headline) }
            else { Text("等其他人擲骰…").font(.headline).foregroundColor(.secondary) }
        } else if st.pendingCall == nil {
            if st.amCaller { Text("輪到你喊:要大家拿出幾顆?").font(.headline) }
            else { Text("等 \(st.callerName) 喊要拿出幾顆…").font(.headline).foregroundColor(.secondary) }
        } else {
            let k = st.pendingCall ?? 0
            Text("\(st.callerName) 喊拿出 \(k) 顆").font(.headline)
        }
    }

    @ViewBuilder private var myArea: some View {
        if let me {
            FeltTray(spacing: 8, vertical: 24) {
                ForEach(0..<me.dice.count, id: \.self) { i in
                    DieView(value: me.dice[i], size: 52,
                            taken: me.taken[i],
                            selected: picks.contains(i),
                            enabled: selectable(me, i),
                            delay: Double(i) * 0.07, haptic: true) {
                        if picks.contains(i) { picks.remove(i) }
                        else if picks.count < (st.pendingCall ?? 0) { picks.insert(i) }
                    }
                }
            }
            myButtons(me)
        }
    }

    private func selectable(_ me: PlayerView, _ i: Int) -> Bool {
        st.pendingCall != nil && !me.stepped && !me.taken[i]
    }

    @ViewBuilder private func myButtons(_ me: PlayerView) -> some View {
        if st.pendingCall == nil && me.needsRoll {
            Button { vm.roll() } label: {
                Text("🎲 擲骰(或搖手機)").font(.title3).frame(maxWidth: .infinity).padding(.vertical, 8)
            }.buttonStyle(GoldButtonStyle())
        } else if st.pendingCall == nil {
            if st.amCaller && st.allRolled {
                if !me.usedRegret {
                    Button { vm.regret() } label: {
                        Label("骰得不好?搖手機或點這裡重擲一次(整局限一次)", systemImage: "arrow.clockwise")
                    }.buttonStyle(.bordered)
                }
                Text("喊要大家拿出幾顆(每次最多 \(MAX_TAKE) 顆):").font(.subheadline).foregroundColor(.secondary)
                HStack {
                    ForEach(1...max(1, min(MAX_TAKE, st.remaining)), id: \.self) { k in
                        Button("\(k) 顆") { vm.call(k) }.buttonStyle(GoldButtonStyle())
                    }
                }
            }
        } else if me.stepped {
            Text("已拿出,等其他人…").foregroundColor(.secondary)
        } else {
            let k = st.pendingCall ?? 0
            Button { vm.take(Array(picks)); picks = [] } label: {
                Text("拿出這 \(picks.count) 顆").frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(GoldButtonStyle())
            .disabled(picks.count != k)
        }
    }
}

private struct OpponentRow: View {
    let p: PlayerView
    let isCaller: Bool
    let pending: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text((p.host ? "👑 " : "") + p.name + (isCaller ? "・喊" : "")).font(.subheadline).bold()
                Spacer()
                if !pending && p.needsRoll { Text("…尚未擲骰").font(.caption).foregroundColor(.secondary) }
                if pending { Text(p.stepped ? "✅ 已拿出" : "…選擇中").font(.caption).foregroundColor(.secondary) }
            }
            FeltTray(rim: 4, spacing: 6, vertical: 12) {
                ForEach(0..<p.dice.count, id: \.self) { i in
                    DieView(value: p.dice[i], size: 34, taken: p.taken[i], animateOnAppear: false, delay: Double(i) * 0.04, rollKey: p.rolls)
                }
            }
        }
    }
}

// MARK: Reveal

struct RevealView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    /// Suspense: rows flip open from last place up to the winner, one beat at a time.
    @State private var step = 0
    @State private var celebrate = false

    private var ranked: [PlayerView] {
        st.players.filter { $0.connected && $0.inRound }.sorted {
            if $0.id == st.winnerId { return true }
            if $1.id == st.winnerId { return false }
            return $0.rank > $1.rank || ($0.rank == $1.rank && $0.dice.reduce(0, +) > $1.dice.reduce(0, +))
        }
    }

    var body: some View {
        let rows = ranked
        let n = rows.count
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HeaderView(st: st, onLeave: { vm.leave() }, onRules: { vm.showRules = true })
                    Group {
                        if celebrate {
                            Text(st.tie ? "平手!" : "🏆 這局贏家:" + (st.players.first { $0.id == st.winnerId }?.name ?? ""))
                                .font(.title2).bold().foregroundColor(st.tie ? .primary : kGold)
                                .shadow(color: kGold.opacity(st.tie ? 0 : 0.7), radius: 8)
                                .transition(.scale(scale: 0.3).combined(with: .opacity))
                        } else {
                            Text("開牌中…").font(.title2).bold().foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, p in
                        let k = n - 1 - i            // reveal order: last place first
                        RevealRow(p: p, win: p.id == st.winnerId,
                                  open: step >= 2 * k + 1, showHand: step >= 2 * k + 2,
                                  glow: celebrate && p.id == st.winnerId)
                    }
                    if st.amHost {
                        Button { vm.nextRound() } label: {
                            Text(st.round >= st.rounds ? "看總結果" : "下一局").frame(maxWidth: .infinity).padding(.vertical, 6)
                        }.buttonStyle(GoldButtonStyle()).padding(.top, 8)
                        .opacity(celebrate ? 1 : 0.4)
                    } else { Text("等房主繼續…").foregroundColor(.secondary) }
                }.padding(20)
            }
            if celebrate && !st.tie { ConfettiView() }
        }
        .task {
            for s in 1...(2 * n + 1) {
                try? await Task.sleep(nanoseconds: 550_000_000)
                withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { step = s }
            }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.55)) { celebrate = true }
            if !st.tie {
                SoundKit.shared.playWin()
                Celebrate.haptic()
            }
        }
    }
}

private struct RevealRow: View {
    let p: PlayerView
    let win: Bool
    let open: Bool
    let showHand: Bool
    let glow: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text((glow ? "🏆 " : "") + p.name).bold()
                    .scaleEffect(glow ? 1.08 : 1, anchor: .leading)
                Spacer()
                Text(p.hand ?? "")
                    .font(.headline).foregroundColor(kGold)
                    .scaleEffect(showHand ? 1 : 0.2)
                    .opacity(showHand ? 1 : 0)
            }
            FeltTray(rim: 4, spacing: 6, vertical: 12) {
                ForEach(0..<p.dice.count, id: \.self) { i in
                    // covered until this row's turn, then each die tumbles open
                    DieView(value: open ? p.dice[i] : -1, size: 38, animateOnAppear: false, delay: Double(i) * 0.07)
                }
            }
        }
        .padding(14)
        .casinoPanel(highlight: glow)
        .modifier(WinnerGlow(on: glow))
    }
}

// MARK: Over

struct OverView: View {
    @ObservedObject var vm: GameController
    let st: StateView
    @State private var shown = false
    @State private var shine = false

    var body: some View {
        let champ = st.players.first { $0.id == st.championId }
        ZStack(alignment: .top) {
            ScrollView {
                VStack(spacing: 14) {
                    HeaderView(st: st, onLeave: { vm.leave() }, onRules: { vm.showRules = true })
                    Text(champ == nil ? "🤝" : "🏆").font(.system(size: 84))
                        .scaleEffect(shown ? 1 : 0.1)
                        .rotationEffect(.degrees(shown ? 0 : -40))
                        .shadow(color: kGold.opacity(shine ? 0.9 : 0.3), radius: shine ? 24 : 8)
                    Text(champ.map { "\($0.name) 獲勝!" } ?? "平手!")
                        .font(.system(size: 34, weight: .black))
                        .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.9, blue: 0.55), kGold,
                                                                 Color(red: 0.8, green: 0.55, blue: 0.15)],
                                                        startPoint: .top, endPoint: .bottom))
                        .shadow(color: kGold.opacity(shine ? 0.8 : 0.2), radius: shine ? 16 : 4)
                        .scaleEffect(shown ? 1 : 0.4)
                        .opacity(shown ? 1 : 0)
                    if champ != nil {
                        Text("總冠軍").font(.headline).foregroundColor(.secondary).opacity(shown ? 1 : 0)
                    }
                    ForEach(Array(st.players.filter { $0.connected }.sorted { st.mode != .dice ? $0.score > $1.score : $0.wins > $1.wins }.enumerated()), id: \.element.id) { i, p in
                        HStack {
                            Text((p.id == st.championId ? "👑 " : "") + p.name).bold(p.id == st.championId)
                            Spacer(); Text(st.mode == .liar ? "輸 \(-p.score) 次" : st.mode != .dice ? "\(p.score) 分" : "\(p.wins) 勝").bold()
                        }
                        .padding(12)
                        .casinoPanel(highlight: p.id == st.championId)
                        .opacity(shown ? 1 : 0)
                        .offset(y: shown ? 0 : 30)
                        .animation(.spring(response: 0.5, dampingFraction: 0.7).delay(0.5 + Double(i) * 0.12), value: shown)
                    }
                    if st.amHost {
                        Button { vm.restart() } label: {
                            Text("再玩一場").frame(maxWidth: .infinity).padding(.vertical, 6)
                        }.buttonStyle(GoldButtonStyle())
                    }
                    Button { vm.leave() } label: {
                        Text("離開").frame(maxWidth: .infinity).padding(.vertical, 6)
                    }.buttonStyle(.bordered)
                }.padding(20)
            }
            if champ != nil {
                ConfettiView(count: 120)
                ConfettiView(rain: true, count: 160, duration: 6)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.5).delay(0.15)) { shown = true }
            withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true).delay(0.8)) { shine = true }
            if champ != nil {
                SoundKit.shared.playWin()
                Celebrate.haptic()
            }
        }
    }
}
