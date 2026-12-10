import Foundation
import Network
import SwiftUI

enum Role { case none, hosting, joining, client }

@MainActor
final class GameController: ObservableObject {
    @Published var role: Role = .none
    @Published var state: StateView?
    @Published var status = ""
    @Published var rooms: [Room] = []
    @Published var code = ""
    @Published var showRules = false   // 玩法說明

    private var server: GameServer?
    private var client: GameClient?
    private var discovery: Discovery?

    // MARK: host
    func host(_ name: String) {
        leave()
        role = .hosting
        let s = GameServer(hostName: name) { [weak self] st in self?.state = st }
        server = s
        s.start()
        code = s.code
        status = "房號 \(s.code),等玩家加入…"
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
    func roll() { send(GameIntent.roll()) }

    /// Shake: roll your dice if you still need to; otherwise, as the caller, use your
    /// once-per-局 re-roll. Reads the live state, never a stale view.
    func shakeRoll() {
        guard role == .hosting || role == .client, let st = state, st.phase == .ROLLING,
              st.pendingCall == nil, !st.spectating, let me = st.me else { return }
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
        role = .none
    }
}
