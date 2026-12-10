import Foundation
import Network
import SwiftUI
import NetworkExtension

enum Role { case none, hosting, joining, client }

@MainActor
final class GameController: ObservableObject {
    @Published var role: Role = .none
    @Published var state: StateView?
    @Published var status = ""
    @Published var rooms: [Room] = []
    @Published var code = ""
    @Published var showRules = false   // 玩法說明
    @Published var invite: Invite?     // host: what the lobby QR code encodes
    private var hostName = ""
    private var hostPort: Int?

    private var server: GameServer?
    private var client: GameClient?
    private var discovery: Discovery?

    // MARK: host
    func host(_ name: String) {
        leave()
        role = .hosting
        let s = GameServer(hostName: name) { [weak self] st in self?.state = st }
        server = s
        hostName = name
        s.onReady = { [weak self] port in self?.hostPort = port; self?.refreshInvite() }
        s.start()
        code = s.code
        status = "房號 \(s.code),等玩家加入…"
    }

    /// Rebuild the lobby QR from the current IP (call again after turning Personal Hotspot on).
    func refreshInvite() {
        guard role == .hosting, let s = server, let p = hostPort else { invite = nil; return }
        // iPhone 個人熱點: the host typed its hotspot name/password once (Apple doesn't let apps read it)
        let d = UserDefaults.standard
        let ssid = (d.string(forKey: "hotspotSSID") ?? "").trimmingCharacters(in: .whitespaces)
        if d.bool(forKey: "hotspotOn") && !ssid.isEmpty, let ip = localIPv4(hotspot: true) {
            invite = Invite(host: ip, port: p, code: s.code, hostName: hostName,
                            ssid: ssid, pass: d.string(forKey: "hotspotPass") ?? "", security: "wpa2")
            return
        }
        guard let ip = localIPv4() else { invite = nil; return }
        invite = Invite(host: ip, port: p, code: s.code, hostName: hostName)
    }

    /// A scanned QR / opened idice:// link. Returns false (and says why) if it isn't a room code.
    @discardableResult
    func joinFromText(_ text: String, name: String) -> Bool {
        guard let inv = Invite.parse(text) else { status = "這不是 i骰子對戰 的房間 QR code"; return false }
        joinInvite(inv, name: name)
        return true
    }

    /// Join the host's phone hotspot first if the QR carries one, then connect to the room.
    func joinInvite(_ inv: Invite, name: String) {
        leave()
        role = .client
        guard let ssid = inv.ssid else { connect(inv, name: name, wifiOnly: false); return }
        status = "連到 \(inv.hostName) 的手機熱點「\(ssid)」…"
        let cfg = NEHotspotConfiguration(ssid: ssid, passphrase: inv.pass ?? "", isWEP: false)
        cfg.joinOnce = false
        NEHotspotConfigurationManager.shared.apply(cfg) { [weak self] err in
            DispatchQueue.main.async {
                guard let self, self.role == .client else { return }
                if let e = err as NSError?, e.domain == NEHotspotConfigurationErrorDomain,
                   e.code != NEHotspotConfigurationError.alreadyAssociated.rawValue {
                    self.status = e.code == NEHotspotConfigurationError.userDenied.rawValue
                        ? "已取消連線熱點" : "連不上熱點「\(ssid)」:\(e.localizedDescription)"
                    self.role = .none
                    return
                }
                // give iOS a moment to switch Wi-Fi before connecting
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    if self.role == .client { self.connect(inv, name: name, wifiOnly: true) }
                }
            }
        }
    }

    private func connect(_ inv: Invite, name: String, wifiOnly: Bool) {
        guard let port = NWEndpoint.Port(rawValue: UInt16(clamping: inv.port)) else {
            status = "QR code 內容有誤"; role = .none; return
        }
        status = "連線到 \(inv.hostName) 的房間…"
        let c = GameClient(name: name, onState: { [weak self] st in
            self?.state = st; self?.status = ""
        }, onClosed: { [weak self] in
            guard let self, self.role == .client else { return }
            self.status = self.state == nil ? "連不上房間(確認和房主在同一個 Wi-Fi)" : "連線中斷"
            self.role = .none; self.state = nil
        })
        client = c
        c.connect(to: .hostPort(host: NWEndpoint.Host(inv.host), port: port), wifiOnly: wifiOnly)
    }

    // MARK: browse + join
    func browse() {
        leave()
        role = .joining
        rooms = []
        status = "搜尋同一個 Wi-Fi 上的房間…"
        let d = Discovery()
        discovery = d
        d.start { [weak self] rs in self?.rooms = rs }
    }

    func join(_ room: Room, name: String) {
        discovery?.stop(); discovery = nil
        status = "連線到 \(room.hostName) 的房間…"
        let c = GameClient(name: name, onState: { [weak self] st in
            self?.state = st; self?.status = ""
        }, onClosed: { [weak self] in
            guard let self else { return }
            if self.role == .client || self.role == .joining {
                self.status = "連線中斷"; self.role = .none; self.state = nil
            }
        })
        client = c
        c.connect(to: room.endpoint)
        role = .client
    }

    // MARK: actions
    private func send(_ line: String) {
        switch role {
        case .hosting: server?.hostIntent(line)
        case .client: client?.send(line)
        default: break
        }
    }

    func setRounds(_ n: Int) { send(GameIntent.rounds(n)) }
    func startGame() { send(GameIntent.start()) }
    func nextRound() { send(GameIntent.next()) }
    func restart() { send(GameIntent.restart()) }
    func addBot() { send(GameIntent.addBot()) }
    func setMode(_ m: Mode) { send(GameIntent.mode(m)) }
    func play(_ cards: [Int]) { send(GameIntent.play(cards)) }
    func pass() { send(GameIntent.pass()) }
    func draw(_ i: Int) { send(GameIntent.draw(i)) }
    func aim(_ i: Int) { send(GameIntent.aim(i)) }
    func shuffleHand() { send(GameIntent.shuffle()) }
    func emote(_ e: String) { send(GameIntent.emote(e)) }
    func bid(_ c: Int, _ f: Int, _ z: Bool) { send(GameIntent.bid(c, f, z)) }
    func openBid() { send(GameIntent.open()) }

    // MARK: 吹牛 dice cup — shake the phone (or hold the button) to rattle, stop to slam it down
    @Published private(set) var cupShaking = false
    @Published private(set) var cupSlams = 0
    private var shakeStart = Date.distantPast
    private var lastJolt = Date.distantPast
    private var holding = false
    private var slammedRound = -1      // one roll per 局: ignore late jolts after the slam
    private var cupTimer: Timer?

    private var cupReady: Bool {
        guard let st = state, st.phase == .PLAYING, st.mode == .liar, !st.spectating, let me = st.me else { return false }
        return me.needsRoll && st.round != slammedRound
    }

    private func cupStart() {
        guard !cupShaking, cupReady else { return }
        cupShaking = true
        shakeStart = Date()
        send(GameIntent.shaking(true))
        cupTimer?.invalidate()
        cupTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            guard self.cupShaking else { t.invalidate(); return }
            if self.holding { return }
            if Date().timeIntervalSince(self.lastJolt) > 0.45 {
                if Date().timeIntervalSince(self.shakeStart) > 0.7 { self.cupSlam() }
                else { self.cupShaking = false; self.send(GameIntent.shaking(false)) }
            }
        }
    }

    private func cupSlam() {
        guard cupShaking else { return }
        cupShaking = false
        cupTimer?.invalidate()
        if cupReady { roll(); cupSlams += 1; slammedRound = state?.round ?? -1 }
    }

    /// userAcceleration magnitude (g, gravity removed) from CoreMotion.
    func motion(_ g: Double) {
        guard g > 0.7, cupReady else { return }
        lastJolt = Date()
        cupStart()
    }

    /// Press-and-hold the shake button (no-motion fallback).
    func cupHold(_ down: Bool) {
        if down { holding = true; lastJolt = Date(); cupStart() }
        else {
            holding = false
            if cupShaking { cupSlam() }
            else if cupReady { roll(); cupSlams += 1; slammedRound = state?.round ?? -1 }
        }
    }
    func removeBot(_ id: String) { send(GameIntent.removeBot(id)) }
    func roll() { send(GameIntent.roll()) }

    /// Shake: roll your dice if you still need to; otherwise, as the caller, use your
    /// once-per-局 re-roll. Reads the live state, never a stale view.
    func shakeRoll() {
        guard role == .hosting || role == .client, let st = state, !st.spectating, let me = st.me else { return }
        if st.phase == .PLAYING && st.mode == .liar { return }   // the cup handles it (motion)
        guard st.phase == .ROLLING, st.pendingCall == nil else { return }
        if me.needsRoll { roll() }
        else if st.amCaller && st.allRolled && !me.usedRegret { regret() }
    }
    func call(_ k: Int) { send(GameIntent.call(k)) }
    func regret() { send(GameIntent.regret()) }
    func take(_ idx: [Int]) { send(GameIntent.take(idx)) }

    func leave() {
        server?.stop(); server = nil
        client?.stop(); client = nil
        discovery?.stop(); discovery = nil
        rooms = []
        state = nil; code = ""; status = ""
        invite = nil; hostPort = nil
        role = .none
    }
}
