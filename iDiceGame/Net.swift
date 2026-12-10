import Foundation
import Network

let SERVICE_TYPE = "_idice._tcp"

/// A discovered room on the LAN. `endpoint` is what we hand to NWConnection to join.
struct Room: Identifiable {
    let code: String
    let hostName: String
    let endpoint: NWEndpoint
    var id: String { code }
}

/// Reads newline-delimited UTF-8 frames off an NWConnection and writes them back.
final class Line {
    let conn: NWConnection
    private var buf = Data()
    private let onLine: (String) -> Void
    private let onClosed: () -> Void

    init(_ conn: NWConnection, onLine: @escaping (String) -> Void, onClosed: @escaping () -> Void) {
        self.conn = conn; self.onLine = onLine; self.onClosed = onClosed
    }

    func start(on q: DispatchQueue, onReady: (() -> Void)? = nil) {
        conn.stateUpdateHandler = { [weak self] st in
            switch st {
            case .ready: onReady?()
            case .failed, .cancelled: self?.onClosed()
            default: break
            }
        }
        conn.start(queue: q)
        receive()
    }

    private func receive() {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.buf.append(data)
                while let nl = self.buf.firstIndex(of: 0x0A) {
                    let lineData = self.buf.subdata(in: self.buf.startIndex..<nl)
                    self.buf.removeSubrange(self.buf.startIndex...nl)
                    if let s = String(data: lineData, encoding: .utf8), !s.isEmpty { self.onLine(s) }
                }
            }
            if isComplete || error != nil { self.onClosed(); return }
            self.receive()
        }
    }

    func send(_ line: String) {
        let data = (line + "\n").data(using: .utf8) ?? Data()
        conn.send(content: data, completion: .contentProcessed { _ in })
    }

    func cancel() { conn.cancel() }
}

/// The host: owns the `Game`, advertises over Bonjour, accepts clients, applies their intents
/// and broadcasts state. All game mutation runs on the serial queue `q`.
final class GameServer {
    let code = String(format: "%04d", Int.random(in: 0...9999))
    let hostId = UUID().uuidString
    private let hostName: String
    private let game: Game
    private let onState: (StateView) -> Void

    private let q = DispatchQueue(label: "idice.server")
    private var listener: NWListener?
    private var clients: [String: Line] = [:]   // player id -> connection

    init(hostName: String, onState: @escaping (StateView) -> Void) {
        self.hostName = hostName
        self.onState = onState
        self.game = Game(code: code, hostId: hostId, hostName: hostName)
        self.game.players[0].version = GAME_VERSION
    }

    /// Called on the main queue with the listening port once the listener is up.
    var onReady: ((Int) -> Void)?

    func start() {
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        guard let l = try? NWListener(using: params) else { return }
        l.service = NWListener.Service(
            name: "iDice-\(code)", type: SERVICE_TYPE, domain: nil,
            txtRecord: NWTXTRecord(["code": code, "host": hostName])
        )
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        l.stateUpdateHandler = { [weak self, weak l] st in
            if case .ready = st, let p = l?.port?.rawValue {
                DispatchQueue.main.async { self?.onReady?(Int(p)) }
            }
        }
        listener = l
        l.start(queue: q)
        q.async { self.publish() }
    }

    private func accept(_ conn: NWConnection) {
        var id: String?
        var lineRef: Line!
        lineRef = Line(conn, onLine: { [weak self] s in
            guard let self else { return }
            guard let data = s.data(using: .utf8),
                  let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
            if (o["t"] as? String) == "join", id == nil {
                let newId = UUID().uuidString
                id = newId
                self.clients[newId] = lineRef
                let name = (o["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "玩家"
                self.game.join(newId, name).version = o["ver"] as? String ?? ""
                self.publish()
            } else if let pid = id {
                self.apply(from: pid, o)
            }
        }, onClosed: { [weak self] in
            guard let self, let pid = id else { return }
            self.q.async {
                self.clients[pid] = nil
                self.game.setConnected(pid, false)
                self.publish()
            }
        })
        lineRef.start(on: q)
    }

    /// Apply one intent from a client id (or the local host via `hostIntent`).
    private func apply(from: String, _ o: [String: Any]) {
        q.async {
            switch o["t"] as? String {
            case "roll": self.game.roll(from)
            case "call": self.game.call(from, (o["k"] as? NSNumber)?.intValue ?? 0)
            case "regret": self.game.regret(from)
            case "take":
                let idx = (o["idx"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
                self.game.take(from, idx)
            case "rounds": if from == self.hostId { self.game.configureRounds((o["n"] as? NSNumber)?.intValue ?? 3) }
            case "start": if from == self.hostId { self.game.start() }
            case "next": if from == self.hostId { self.game.next() }
            case "restart": if from == self.hostId { self.game.restart() }
            case "mode": if from == self.hostId { self.game.chooseMode(Mode(rawValue: o["m"] as? String ?? "") ?? .dice) }
            case "play":
                let cards = (o["cards"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
                self.game.play(from, cards)
            case "pass": self.game.pass(from)
            case "draw": self.game.draw(from, (o["i"] as? NSNumber)?.intValue ?? -1)
            case "aim": self.game.aimAt(from, (o["i"] as? NSNumber)?.intValue ?? -1)
            case "shuffle": self.game.shuffleHand(from)
            case "emote": self.game.emote(from, o["e"] as? String ?? "")
            case "bid":
                self.game.bidLiar(from, (o["c"] as? NSNumber)?.intValue ?? 0, (o["f"] as? NSNumber)?.intValue ?? 0,
                                  (o["z"] as? NSNumber)?.boolValue ?? false)
            case "open": self.game.openLiar(from)
            case "shaking": self.game.setShaking(from, (o["on"] as? NSNumber)?.boolValue ?? false)
            case "addBot": if from == self.hostId { self.game.addBot() }
            case "removeBot": if from == self.hostId, let id = o["id"] as? String { self.game.removeBot(id) }
            default: break
            }
            self.publish()
        }
    }

    /// The host plays as a local player with no socket.
    func hostIntent(_ line: String) {
        guard let data = line.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        apply(from: hostId, o)
    }

    private func publish() {
        for (cid, line) in clients { line.send(game.toJson(you: cid)) }
        if let st = parseState(game.toJson(you: hostId)) {
            DispatchQueue.main.async { self.onState(st) }
        }
        scheduleBots()
    }

    /// 電腦玩家: make one move after a short, human-ish pause; each move publishes,
    /// which schedules the next, until no bot has anything to do.
    private var botPending = false
    private func scheduleBots() {
        guard !botPending, game.botsActive else { return }
        botPending = true
        q.asyncAfter(deadline: .now() + .milliseconds(game.botDelayMs())) { [weak self] in
            guard let self else { return }
            self.botPending = false
            if self.game.botMove() { self.publish() }
        }
    }

    func stop() {
        q.async {
            self.listener?.cancel(); self.listener = nil
            self.clients.values.forEach { $0.cancel() }
            self.clients.removeAll()
        }
    }
}

/// The client: connects to a host endpoint, sends intents, renders broadcast state.
final class GameClient {
    private let q = DispatchQueue(label: "idice.client")
    private var line: Line?
    private let name: String
    private let onState: (StateView) -> Void
    private let onClosed: () -> Void

    init(name: String, onState: @escaping (StateView) -> Void, onClosed: @escaping () -> Void) {
        self.name = name; self.onState = onState; self.onClosed = onClosed
    }

    func connect(to endpoint: NWEndpoint, wifiOnly: Bool = false) {
        let params = NWParameters.tcp
        if wifiOnly { params.requiredInterfaceType = .wifi }   // the host's no-internet hotspot
        let conn = NWConnection(to: endpoint, using: params)
        let joinName = name
        let l = Line(conn, onLine: { [weak self] s in
            if let st = parseState(s) { DispatchQueue.main.async { self?.onState(st) } }
        }, onClosed: { [weak self] in DispatchQueue.main.async { self?.onClosed() } })
        line = l
        l.start(on: q, onReady: { [weak l] in l?.send(GameIntent.join(joinName)) })
    }

    func send(_ line: String) { self.line?.send(line) }
    func stop() { line?.cancel(); line = nil }
}

/// Browses the LAN for `_idice._tcp` rooms.
final class Discovery {
    private var browser: NWBrowser?

    func start(onChange: @escaping ([Room]) -> Void) {
        let params = NWParameters()
        params.includePeerToPeer = true
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: SERVICE_TYPE, domain: nil), using: params)
        b.browseResultsChangedHandler = { results, _ in
            var rooms: [Room] = []
            for r in results {
                var code = ""; var host = "房主"
                if case let .bonjour(txt) = r.metadata {
                    code = txt["code"] ?? ""
                    host = txt["host"] ?? "房主"
                }
                if case let .service(name, _, _, _) = r.endpoint, code.isEmpty {
                    code = name.replacingOccurrences(of: "iDice-", with: "")
                }
                if !code.isEmpty { rooms.append(Room(code: code, hostName: host, endpoint: r.endpoint)) }
            }
            // de-dupe by code
            var seen = Set<String>()
            let unique = rooms.filter { seen.insert($0.code).inserted }
            DispatchQueue.main.async { onChange(unique) }
        }
        browser = b
        b.start(queue: .main)
    }

    func stop() { browser?.cancel(); browser = nil }
}
