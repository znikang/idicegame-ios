import Foundation

/// Game/protocol version — bump on every rule or protocol change; must match on Android.
let GAME_VERSION = "2.2"

// Newline-delimited JSON over TCP, byte-for-byte compatible with the Android client/host.
// Dice are public the whole game, so every player's dice + taken flags are always sent.

extension Game {
    func toJson(you: String) -> String {
        var o: [String: Any] = [
            "t": "state", "code": code, "phase": phase.rawValue,
            "rounds": rounds, "round": round, "dice": DICE,
            "you": you, "hostId": hostId, "tie": tie,
            "remaining": remaining, "ver": GAME_VERSION, "mode": mode.rawValue,
        ]
        if let w = winnerId { o["winnerId"] = w }
        if let c = championId { o["championId"] = c }
        if let caller = callerId { o["callerId"] = caller }
        if let pc = pendingCall { o["pendingCall"] = pc }
        if let t = turnId { o["turnId"] = t }
        if let t = drawTarget { o["target"] = t }
        if let a = aim { o["aim"] = a }
        if let l = loserId { o["loserId"] = l }
        if mode == .liar {
            o["bids"] = bids.suffix(8).map { ["by": $0.by, "c": $0.count, "f": $0.face, "z": $0.zhai] as [String: Any] }
            if let ob = openBy { o["openBy"] = ob; o["actual"] = actual }
        }
        if drawSeq > 0 {
            var d: [String: Any] = ["seq": drawSeq, "by": drawBy ?? "", "from": drawFrom ?? "", "pair": drawPair]
            // only the two players involved know which card moved
            if you == drawBy || you == drawFrom, let c = drawCard { d["card"] = c }
            o["draw"] = d
        }
        if let m = mustInclude { o["must"] = m }
        if let lp = lastPlay { o["last"] = ["by": lastBy ?? "", "cards": lp.cards, "kind": lp.kind.label] as [String: Any] }
        var arr: [[String: Any]] = []
        for p in players {
            // Hidden information: you see your own dice; others' dice show only once taken out
            // (and only after the whole step is done). -1 = rolled but covered, 0 = not rolled yet.
            let all = phase == .REVEAL || phase == .OVER || p.id == you
            let open = (0..<DICE).map { i in all || (p.taken[i] && !(pendingCall != nil && p.stepPicks.contains(i))) }
            let shownDice = (0..<DICE).map { i in open[i] ? p.dice[i] : (p.dice[i] == 0 ? 0 : -1) }
            let shownTaken = (0..<DICE).map { i in p.taken[i] && open[i] ? 1 : 0 }
            var j: [String: Any] = [
                "id": p.id, "name": p.name, "wins": p.wins,
                "connected": p.connected, "host": p.isHost, "bot": p.isBot,
                "dice": shownDice, "taken": shownTaken, "rolls": p.rolls, "ver": p.version,
                // 大老二: everyone sees how many cards each player holds; only you see your own cards
                "count": p.hand.count, "score": p.score, "passed": p.passed, "delta": p.delta,
                "place": p.place, "emote": p.emote, "emoteSeq": p.emoteSeq, "shaking": p.shaking,
                "stepped": p.steppedThisCall, "usedRegret": p.usedRegret, "needsRoll": p.needsRoll, "inRound": p.inRound,
            ]
            if p.id == you || phase == .REVEAL || phase == .OVER { j["cards"] = p.hand }
            if mode == .dice && (phase == .REVEAL || phase == .OVER) {
                let h = Poker.eval(p.dice)
                j["hand"] = h.name; j["rank"] = h.rank
            }
            arr.append(j)
        }
        o["players"] = arr
        let data = (try? JSONSerialization.data(withJSONObject: o)) ?? Data()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

struct PlayerView: Identifiable {
    let id: String
    let name: String
    let wins: Int
    let connected: Bool
    let host: Bool
    let bot: Bool
    let dice: [Int]
    let taken: [Bool]
    let stepped: Bool
    let usedRegret: Bool
    let needsRoll: Bool
    let inRound: Bool
    let rolls: Int
    let ver: String
    let hand: String?
    let rank: Int
    // 大老二
    var count = 0
    var cards: [Int]? = nil
    var score = 0
    var passed = false
    var delta = 0
    var place = -1
    var emote = ""
    var emoteSeq = 0
    var shaking = false
    var takenCount: Int { taken.filter { $0 }.count }
}

struct StateView {
    let code: String
    let phase: Phase
    let rounds: Int
    let round: Int
    let dice: Int
    let you: String
    let hostId: String
    let winnerId: String?
    let championId: String?
    let callerId: String?
    let pendingCall: Int?
    let remaining: Int
    let tie: Bool
    let players: [PlayerView]
    let hostVer: String
    // 大老二
    var mode: Mode = .dice
    var turnId: String? = nil
    var must: Int? = nil
    var lastBy: String? = nil
    var lastCards: [Int] = []
    var lastKind: String? = nil
    // 抽鬼牌
    var target: String? = nil
    var aim: Int? = nil
    var loserId: String? = nil
    var drawSeq = 0
    var drawBy: String? = nil
    var drawFrom: String? = nil
    var drawCard: Int? = nil
    var drawPair: [Int] = []
    // 吹牛: bids this 局 (latest last)
    var bids: [BidView] = []
    var openBy: String? = nil
    var actual = 0
    var bid: BidView? { bids.last }
    var zhai: Bool { bid?.zhai == true }
    /// Same rule as the host's Game.bidOk, so the picker only offers legal bids.
    func bidOk(_ c: Int, _ f: Int, _ z0: Bool) -> Bool {
        guard (1...6).contains(f) else { return false }
        let z = z0 || f == 1
        let n = players.filter { $0.connected && $0.inRound }.count
        if c > n * dice { return false }
        guard let cur = bid else { return c >= n + (z ? 0 : 1) }
        if cur.zhai && !z { return false }
        if z && !cur.zhai { return c >= cur.count }
        let r = { (x: Int) in x == 1 ? 7 : x }
        return c > cur.count || (c == cur.count && r(f) > r(cur.face))
    }
    var amTarget: Bool { you == target }
    var amTurn: Bool { you == turnId }
    func nameOf(_ id: String?) -> String { players.first { $0.id == id }?.name ?? "" }

    var me: PlayerView? { players.first { $0.id == you } }
    var amHost: Bool { you == hostId }
    var amCaller: Bool { you == callerId }
    var allRolled: Bool { players.filter { $0.connected && $0.inRound }.allSatisfy { !$0.needsRoll } }
    var spectating: Bool { phase != .LOBBY && me?.inRound == false }
    var callerName: String { players.first { $0.id == callerId }?.name ?? "" }
}

func parseState(_ line: String) -> StateView? {
    guard let data = line.data(using: .utf8),
          let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          (o["t"] as? String) == "state" else { return nil }

    func str(_ k: String) -> String { o[k] as? String ?? "" }
    func int(_ d: [String: Any], _ k: String, _ dft: Int = 0) -> Int { (d[k] as? NSNumber)?.intValue ?? dft }
    func bool(_ d: [String: Any], _ k: String, _ dft: Bool = false) -> Bool { (d[k] as? NSNumber)?.boolValue ?? dft }

    var players: [PlayerView] = []
    for case let j as [String: Any] in (o["players"] as? [Any] ?? []) {
        let dice = (j["dice"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
        let taken = (j["taken"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue != 0 }
            ?? Array(repeating: false, count: dice.count)
        let handStr = j["hand"] as? String
        players.append(PlayerView(
            id: j["id"] as? String ?? "", name: j["name"] as? String ?? "",
            wins: int(j, "wins"), connected: bool(j, "connected", true), host: bool(j, "host"), bot: bool(j, "bot"),
            dice: dice, taken: taken, stepped: bool(j, "stepped"), usedRegret: bool(j, "usedRegret"), needsRoll: bool(j, "needsRoll"), inRound: bool(j, "inRound", true), rolls: int(j, "rolls"), ver: j["ver"] as? String ?? "",
            hand: (handStr?.isEmpty ?? true) ? nil : handStr, rank: int(j, "rank", -1),
            count: int(j, "count"), cards: (j["cards"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue },
            score: int(j, "score"), passed: bool(j, "passed"), delta: int(j, "delta"),
            place: int(j, "place", -1), emote: j["emote"] as? String ?? "", emoteSeq: int(j, "emoteSeq"), shaking: bool(j, "shaking")
        ))
    }
    let winner = str("winnerId"); let champ = str("championId"); let caller = str("callerId")
    return StateView(
        code: str("code"), phase: Phase(rawValue: str("phase")) ?? .LOBBY,
        rounds: int(o, "rounds"), round: int(o, "round"), dice: int(o, "dice", DICE),
        you: str("you"), hostId: str("hostId"),
        winnerId: winner.isEmpty ? nil : winner, championId: champ.isEmpty ? nil : champ,
        callerId: caller.isEmpty ? nil : caller,
        pendingCall: o["pendingCall"] == nil ? nil : int(o, "pendingCall"),
        remaining: int(o, "remaining", DICE), tie: bool(o, "tie"), players: players, hostVer: str("ver"),
        mode: Mode(rawValue: str("mode")) ?? .dice,
        turnId: str("turnId").isEmpty ? nil : str("turnId"),
        must: o["must"] == nil ? nil : int(o, "must"),
        lastBy: ((o["last"] as? [String: Any])?["by"] as? String).flatMap { $0.isEmpty ? nil : $0 },
        lastCards: ((o["last"] as? [String: Any])?["cards"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? [],
        lastKind: (o["last"] as? [String: Any])?["kind"] as? String,
        target: str("target").isEmpty ? nil : str("target"),
        aim: o["aim"] == nil ? nil : int(o, "aim"),
        loserId: str("loserId").isEmpty ? nil : str("loserId"),
        drawSeq: (o["draw"] as? [String: Any]).map { int($0, "seq") } ?? 0,
        drawBy: ((o["draw"] as? [String: Any])?["by"] as? String).flatMap { $0.isEmpty ? nil : $0 },
        drawFrom: ((o["draw"] as? [String: Any])?["from"] as? String).flatMap { $0.isEmpty ? nil : $0 },
        drawCard: ((o["draw"] as? [String: Any])?["card"] as? NSNumber)?.intValue,
        drawPair: ((o["draw"] as? [String: Any])?["pair"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? [],
        bids: (o["bids"] as? [[String: Any]])?.map { b in
            BidView(by: b["by"] as? String ?? "", count: (b["c"] as? NSNumber)?.intValue ?? 0,
                    face: (b["f"] as? NSNumber)?.intValue ?? 0, zhai: (b["z"] as? NSNumber)?.boolValue ?? false)
        } ?? [],
        openBy: str("openBy").isEmpty ? nil : str("openBy"),
        actual: int(o, "actual")
    )
}

// MARK: client -> host: intents

enum GameIntent {
    private static func j(_ d: [String: Any]) -> String {
        String(data: (try? JSONSerialization.data(withJSONObject: d)) ?? Data(), encoding: .utf8) ?? ""
    }
    static func join(_ name: String) -> String { j(["t": "join", "name": name, "ver": GAME_VERSION]) }
    static func rounds(_ n: Int) -> String { j(["t": "rounds", "n": n]) }
    static func start() -> String { j(["t": "start"]) }
    static func next() -> String { j(["t": "next"]) }
    static func restart() -> String { j(["t": "restart"]) }
    static func addBot() -> String { j(["t": "addBot"]) }
    static func mode(_ m: Mode) -> String { j(["t": "mode", "m": m.rawValue]) }
    static func play(_ cards: [Int]) -> String { j(["t": "play", "cards": cards]) }
    static func pass() -> String { j(["t": "pass"]) }
    static func draw(_ i: Int) -> String { j(["t": "draw", "i": i]) }
    static func aim(_ i: Int) -> String { j(["t": "aim", "i": i]) }
    static func shuffle() -> String { j(["t": "shuffle"]) }
    static func emote(_ e: String) -> String { j(["t": "emote", "e": e]) }
    static func bid(_ c: Int, _ f: Int, _ z: Bool) -> String { j(["t": "bid", "c": c, "f": f, "z": z]) }
    static func open() -> String { j(["t": "open"]) }
    static func shaking(_ on: Bool) -> String { j(["t": "shaking", "on": on]) }
    static func removeBot(_ id: String) -> String { j(["t": "removeBot", "id": id]) }
    static func roll() -> String { j(["t": "roll"]) }
    static func call(_ k: Int) -> String { j(["t": "call", "k": k]) }
    static func regret() -> String { j(["t": "regret"]) }
    static func take(_ idx: [Int]) -> String { j(["t": "take", "idx": idx]) }
}

struct BidView: Equatable {
    let by: String
    let count: Int
    let face: Int
    let zhai: Bool
    var label: String { "\(count) 個 \(face)" + (zhai ? " 齋" : "") }
}
