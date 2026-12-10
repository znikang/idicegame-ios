import Foundation

// 骰子「拿出」玩法 — pure logic, no networking. Ported 1:1 to Android Kotlin so the two interoperate.
//
// Each 局 (round): everyone rolls 5 dice, all public. A caller (rotating each step) may use a
// once-per-局 re-roll of their own un-taken dice, then calls how many dice K everyone must "take
// out" (keep) this step. Each player picks K of their un-taken dice to keep; the rest are
// re-rolled; the next player calls. When all 5 are taken, the best 5-die poker hand wins the 局.

let DICE = 5
let MAX_TAKE = 3   // 每次喊拿出最多 3 顆

enum Phase: String { case LOBBY, ROLLING, REVEAL, OVER }

final class Player {
    let id: String
    var name: String
    var dice: [Int]
    var taken: [Bool]          // which dice are committed to the final hand
    var steppedThisCall: Bool  // has completed this step's take-out
    var usedRegret: Bool       // used the once-per-局 re-roll
    var needsRoll = false      // must roll (button / shake) before play continues
    var inRound = false        // playing this 局 (false = joined mid-game, watching)
    var version = ""           // the player's GAME_VERSION (shown in the lobby)
    var rolls = 0              // bumps on every roll/re-roll (others animate a hidden roll)
    var stepPicks: [Int] = []  // taken this step, hidden from others until the step ends
    var wins: Int
    var connected: Bool
    var isHost: Bool

    init(id: String, name: String, isHost: Bool = false) {
        self.id = id; self.name = name
        self.dice = Array(repeating: 0, count: DICE)
        self.taken = Array(repeating: false, count: DICE)
        self.steppedThisCall = false; self.usedRegret = false
        self.wins = 0; self.connected = true; self.isHost = isHost
    }
    var takenCount: Int { taken.filter { $0 }.count }
}

/// A scored poker-dice hand. `rank` is the category; `key` breaks ties within a category.
struct Hand: Comparable {
    let rank: Int
    let name: String
    let key: Int64
    static func < (a: Hand, b: Hand) -> Bool { a.rank != b.rank ? a.rank < b.rank : a.key < b.key }
    static func == (a: Hand, b: Hand) -> Bool { a.rank == b.rank && a.key == b.key }
}

enum Poker {
    static let NAMES = ["散牌", "一對", "兩對", "三條", "順子", "葫蘆", "四條", "五條"]

    static func eval(_ dice: [Int]) -> Hand {
        var counts = Array(repeating: 0, count: 7)
        for d in dice where (1...6).contains(d) { counts[d] += 1 }
        let sizes = (1...6).map { counts[$0] }.filter { $0 > 0 }.sorted(by: >)
        let faceSet = Set(dice.filter { (1...6).contains($0) })
        let straight = faceSet == Set([1, 2, 3, 4, 5]) || faceSet == Set([2, 3, 4, 5, 6])
        func s(_ i: Int) -> Int { i < sizes.count ? sizes[i] : 0 }
        let rank: Int
        if s(0) == 5 { rank = 7 }
        else if s(0) == 4 { rank = 6 }
        else if s(0) == 3 && s(1) == 2 { rank = 5 }
        else if straight { rank = 4 }
        else if s(0) == 3 { rank = 3 }
        else if s(0) == 2 && s(1) == 2 { rank = 2 }
        else if s(0) == 2 { rank = 1 }
        else { rank = 0 }
        let order = (1...6).sorted { a, b in counts[a] != counts[b] ? counts[a] > counts[b] : a > b }
        var key: Int64 = 0
        for f in order { for _ in 0..<counts[f] { key = key * 7 + Int64(f) } }
        return Hand(rank: rank, name: NAMES[rank], key: key)
    }
}

final class Game {
    let code: String
    var phase: Phase = .LOBBY
    var rounds = 3
    var round = 0
    var players: [Player]
    var winnerId: String?
    var championId: String?
    var tie = false

    // take-out state (valid during ROLLING)
    var remaining = DICE        // dice still to be taken out this 局
    var callerIndex = 0         // index into the connected-players order
    var pendingCall: Int?       // K declared this step (nil = caller still to call)

    init(code: String, hostId: String, hostName: String) {
        self.code = code
        self.players = [Player(id: hostId, name: hostName, isHost: true)]
    }

    func player(_ id: String) -> Player? { players.first { $0.id == id } }
    var hostId: String { players.first { $0.isHost }!.id }
    private var order: [Player] { players.filter { $0.connected && (phase == .LOBBY || $0.inRound) } }
    var allRolled: Bool { order.allSatisfy { !$0.needsRoll } }
    var callerId: String? { let o = order; return o.isEmpty ? nil : o[callerIndex % o.count].id }

    @discardableResult
    func join(_ id: String, _ name: String) -> Player {
        if let p = player(id) { p.name = name; p.connected = true; return p }
        let p = Player(id: id, name: name)
        players.append(p)
        return p
    }

    func setConnected(_ id: String, _ on: Bool) {
        player(id)?.connected = on
        if phase == .ROLLING {
            if pendingCall == nil { normalizeCaller() } else { checkStepDone() }
        }
    }

    // MARK: host actions
    func configureRounds(_ n: Int) { if phase == .LOBBY { rounds = min(20, max(1, n)) } }

    func start() {
        guard phase == .LOBBY, players.filter({ $0.connected }).count >= 2 else { return }
        round = 1
        beginRound()
    }

    private func beginRound() {
        phase = .ROLLING
        winnerId = nil; tie = false
        remaining = DICE; callerIndex = 0; pendingCall = nil
        for p in players {
            p.dice = Array(repeating: 0, count: DICE)   // 0 = not rolled yet; each player rolls their own
            p.taken = Array(repeating: false, count: DICE)
            p.steppedThisCall = false
            p.stepPicks = []
            p.usedRegret = false
            p.needsRoll = true
            p.inRound = p.connected
        }
        // 每局換人先喊: round 1 starts with the first player, round 2 with the next, …
        callerIndex = max(0, round - 1) % max(1, order.count)
    }

    /// A player rolls their own un-taken dice (button or shake). Nothing is rolled automatically.
    func roll(_ id: String) {
        guard phase == .ROLLING, pendingCall == nil, let p = player(id), p.needsRoll else { return }
        for i in 0..<DICE where !p.taken[i] { p.dice[i] = Int.random(in: 1...6) }
        p.needsRoll = false
        p.rolls += 1
    }

    /// The current caller re-rolls their own un-taken dice (once per 局), before calling.
    func regret(_ id: String) {
        guard phase == .ROLLING, pendingCall == nil, id == callerId, allRolled,
              let p = player(id), !p.usedRegret else { return }
        for i in 0..<DICE where !p.taken[i] { p.dice[i] = Int.random(in: 1...6) }
        p.usedRegret = true
        p.rolls += 1
    }

    /// The current caller declares how many dice everyone takes out this step.
    func call(_ id: String, _ k: Int) {
        guard phase == .ROLLING, pendingCall == nil, id == callerId, allRolled,
              k >= 1, k <= min(MAX_TAKE, remaining) else { return }
        pendingCall = k
        for p in players { p.steppedThisCall = false; p.stepPicks = [] }
    }

    /// A player commits exactly `pendingCall` of their un-taken dice.
    func take(_ id: String, _ idx: [Int]) {
        guard phase == .ROLLING, let k = pendingCall, let p = player(id),
              p.connected, !p.steppedThisCall else { return }
        let picks = Array(Set(idx)).filter { (0..<DICE).contains($0) && !p.taken[$0] }
        guard picks.count == k else { return }
        for i in picks { p.taken[i] = true }
        p.steppedThisCall = true
        p.stepPicks = picks
        checkStepDone()
    }

    private func checkStepDone() {
        guard let k = pendingCall else { return }
        let live = order
        guard !live.isEmpty, live.allSatisfy({ $0.steppedThisCall }) else { return }
        remaining -= k
        pendingCall = nil
        for p in players { p.stepPicks = [] }   // this step's picks are revealed now
        if remaining <= 0 { reveal(); return }
        // un-taken dice go blank; everyone rolls their own again before the next call
        for p in players { for i in 0..<DICE where !p.taken[i] { p.dice[i] = 0 }; p.needsRoll = true }
        callerIndex = (callerIndex + 1) % max(1, live.count)
        for p in players { p.steppedThisCall = false }
    }

    /// If the caller slot points at a disconnected player (or is stale), move to a live one.
    private func normalizeCaller() {
        let live = order
        if live.isEmpty { return }
        callerIndex %= live.count
    }

    private func reveal() {
        phase = .REVEAL
        let live = order
        guard let best = live.max(by: { Poker.eval($0.dice) < Poker.eval($1.dice) }) else { return }
        let bh = Poker.eval(best.dice)
        let top = live.filter { Poker.eval($0.dice) == bh }
        if top.count == 1 { winnerId = top[0].id; top[0].wins += 1; tie = false }
        else { winnerId = nil; tie = true }
    }

    func next() {
        guard phase == .REVEAL else { return }
        if round >= rounds {
            phase = .OVER
            let live = order
            let maxW = live.map { $0.wins }.max() ?? 0
            let tops = live.filter { $0.wins == maxW }
            championId = tops.count == 1 ? tops[0].id : nil
        } else {
            round += 1
            beginRound()
        }
    }

    func restart() {
        phase = .LOBBY
        round = 0; winnerId = nil; championId = nil; tie = false
        remaining = DICE; callerIndex = 0; pendingCall = nil
        for p in players {
            p.wins = 0; p.taken = Array(repeating: false, count: DICE)
            p.steppedThisCall = false; p.usedRegret = false; p.needsRoll = false; p.inRound = false
        }
    }
}
