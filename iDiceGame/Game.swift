import Foundation

// 骰子「拿出」玩法 — pure logic, no networking. Ported 1:1 to Android Kotlin so the two interoperate.
//
// Each 局 (round): everyone rolls 5 dice, all public. A caller (rotating each step) may use a
// once-per-局 re-roll of their own un-taken dice, then calls how many dice K everyone must "take
// out" (keep) this step. Each player picks K of their un-taken dice to keep; the rest are
// re-rolled; the next player calls. When all 5 are taken, the best 5-die poker hand wins the 局.

let DICE = 5
let MAX_TAKE = 3   // 每次喊拿出最多 3 顆

enum Phase: String { case LOBBY, ROLLING, PLAYING, REVEAL, OVER }   // ROLLING = 骰子, PLAYING = 大老二

enum Mode: String { case dice, bigtwo, oldmaid, liar }

/// 吹牛: "count 個 face"; zhai = 齋 (1 不當百搭).
struct Bid { let by: String; let count: Int; let face: Int; let zhai: Bool }

let BIGTWO_MAX = 4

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
    var isBot = false          // 電腦玩家 (played by the host)
    // 大老二
    var hand: [Int] = []
    var score = 0
    var passed = false         // passed since the last play in this trick
    var delta = 0              // score change in the last 局
    // 抽鬼牌
    var place = -1             // finishing order this 局 (0 = first out), -1 = still holding cards
    var emote = ""             // quick reaction (😏 😱 …)
    var emoteSeq = 0
    var shaking = false        // 吹牛: shaking the dice cup right now (others see it wobble)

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
    var mode: Mode = .dice
    // 大老二 state (valid during PLAYING)
    var turnId: String?
    var lastPlay: Combo?
    var lastBy: String?
    var passes = 0
    var mustInclude: Int?        // the opening play must contain this card (♣3, or the lowest dealt)

    // 抽鬼牌 state (valid during PLAYING): turnId draws from drawTarget
    var aim: Int?                // the card index the drawer is pointing at (shown live to everyone)
    var drawSeq = 0
    var drawBy: String?
    var drawFrom: String?
    var drawCard: Int?           // only sent to the two players involved
    var drawPair: [Int] = []
    var loserId: String?
    private var outCount = 0

    // 吹牛 state (valid during PLAYING): turnId bids next or opens
    var bid: Bid?
    var bids: [Bid] = []
    var zhai: Bool { bid?.zhai == true }
    var openBy: String?
    var actual = 0
    private var liarStarter: String?
    private var botHovers = 0     // how many more cards a drawing bot points at before it draws
    private var reacted = ""      // last thing a bot reacted to (so it reacts once)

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
        if phase == .PLAYING && !on && mode == .oldmaid { oldMaidLeave(id); return }
        if phase == .PLAYING && !on && mode == .liar { liarLeave(id); return }
        if phase == .ROLLING {
            if pendingCall == nil { normalizeCaller() } else { checkStepDone() }
        }
        if phase == .PLAYING && !on {
            let live = order
            if live.count < 2 { if let w = live.first { endBigTwoRound(w) } }
            else if turnId == id { turnId = nextAfter(id); if lastBy == id { lastBy = nil } }
        }
    }

    // MARK: host actions
    // MARK: 電腦玩家
    static let MAX_PLAYERS = 8

    /// Host adds a computer player in the lobby.
    @discardableResult
    func addBot() -> Player? {
        guard phase == .LOBBY, players.filter({ $0.connected }).count < Game.MAX_PLAYERS else { return nil }
        var n = 1
        while players.contains(where: { $0.name == "電腦 \(n)" }) { n += 1 }
        let p = Player(id: "bot-" + UUID().uuidString, name: "電腦 \(n)")
        p.isBot = true
        p.version = GAME_VERSION
        players.append(p)
        return p
    }

    func removeBot(_ id: String) {
        guard phase == .LOBBY else { return }
        players.removeAll { $0.id == id && $0.isBot }
    }

    var hasBots: Bool { players.contains { $0.isBot && $0.connected } }

    /// One computer move, if one is due. Bots only ever look at their own dice.
    /// Returns true when the state changed (the host then broadcasts and schedules the next).
    var botsActive: Bool { hasBots && (phase == .ROLLING || phase == .PLAYING) }

    func botMove() -> Bool {
        if phase == .PLAYING { return mode == .oldmaid ? botOldMaid() : (mode == .liar ? botLiar() : botBigTwo()) }
        guard phase == .ROLLING else { return false }
        let live = order
        // 1. roll
        if pendingCall == nil, let b = live.first(where: { $0.isBot && $0.needsRoll }) {
            roll(b.id); return true
        }
        // 2. a bot's turn to call: maybe re-roll a weak hand, then call how many to take
        if pendingCall == nil, allRolled, let cid = callerId, let b = player(cid), b.isBot {
            let best = Game.bestGroup(b)
            if !b.usedRegret && best == 1 && b.takenCount <= 2 && Bool.random() { regret(b.id); return true }
            call(b.id, max(1, min(MAX_TAKE, remaining, best)))
            return true
        }
        // 3. take out the best dice
        if let k = pendingCall, let b = live.first(where: { $0.isBot && !$0.steppedThisCall }) {
            take(b.id, Array(Game.botPicks(b).prefix(k)))
            return true
        }
        return false
    }

    /// Size of the largest same-face group among the bot's un-taken dice (counting taken ones too).
    private static func bestGroup(_ p: Player) -> Int {
        var counts = Array(repeating: 0, count: 7)
        for d in p.dice where (1...6).contains(d) { counts[d] += 1 }
        return (0..<DICE).filter { !p.taken[$0] && (1...6).contains(p.dice[$0]) }.map { counts[p.dice[$0]] }.max() ?? 1
    }

    /// Un-taken dice, best first: faces that pair up with more dice, then higher faces.
    private static func botPicks(_ p: Player) -> [Int] {
        var counts = Array(repeating: 0, count: 7)
        for d in p.dice where (1...6).contains(d) { counts[d] += 1 }
        return (0..<DICE).filter { !p.taken[$0] }.sorted { a, b in
            let ca = counts[p.dice[a]], cb = counts[p.dice[b]]
            return ca != cb ? ca > cb : p.dice[a] > p.dice[b]
        }
    }

    func configureRounds(_ n: Int) { if phase == .LOBBY { rounds = min(20, max(1, n)) } }

    func chooseMode(_ m: Mode) { if phase == .LOBBY { mode = m } }

    /// Player count allowed to start the chosen game.
    func canStart() -> Bool {
        let n = players.filter { $0.connected }.count
        return mode == .bigtwo ? (2...BIGTWO_MAX).contains(n) : n >= 2
    }

    func start() {
        guard phase == .LOBBY, canStart() else { return }
        round = 1
        beginRound()
    }

    private func beginRound() {
        if mode == .bigtwo { beginBigTwo(); return }
        if mode == .oldmaid { beginOldMaid(); return }
        if mode == .liar { beginLiar(); return }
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
        let liar = phase == .PLAYING && mode == .liar
        guard liar || (phase == .ROLLING && pendingCall == nil), let p = player(id), p.needsRoll else { return }
        for i in 0..<DICE where !p.taken[i] { p.dice[i] = Int.random(in: 1...6) }
        p.needsRoll = false
        p.shaking = false
        p.rolls += 1
    }

    /// 吹牛: start/stop shaking your cup (before you've rolled) — everyone sees it wobble.
    func setShaking(_ id: String, _ on: Bool) {
        guard phase == .PLAYING, mode == .liar, let p = player(id) else { return }
        p.shaking = on && p.needsRoll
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
            let pts: (Player) -> Int = { self.mode != .dice ? $0.score : $0.wins }
            let maxW = live.map(pts).max() ?? 0
            let tops = live.filter { pts($0) == maxW }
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
        turnId = nil; lastPlay = nil; lastBy = nil; passes = 0; mustInclude = nil
        aim = nil; drawBy = nil; drawFrom = nil; drawCard = nil; drawPair = []; loserId = nil
        bid = nil; bids = []; openBy = nil; actual = 0; liarStarter = nil
        for p in players {
            p.place = -1
            p.score = 0; p.delta = 0; p.hand = []; p.passed = false
            p.wins = 0; p.taken = Array(repeating: false, count: DICE)
            p.steppedThisCall = false; p.usedRegret = false; p.needsRoll = false; p.inRound = false
        }
    }

    // MARK: - 大老二

    private func beginBigTwo() {
        phase = .PLAYING
        winnerId = nil; tie = false
        lastPlay = nil; lastBy = nil; passes = 0
        for p in players { p.inRound = p.connected; p.hand = []; p.passed = false; p.delta = 0 }
        let live = order
        let deck = Array(0..<52).shuffled()
        for (i, p) in live.enumerated() { p.hand = Array(deck[(i * 13)..<(i * 13 + 13)]).sorted() }
        // ♣3 opens; with fewer than 4 players it may be undealt, then the lowest dealt card opens
        let lowest = live.flatMap { $0.hand }.min()
        mustInclude = lowest
        turnId = live.first { p in lowest.map { p.hand.contains($0) } ?? false }?.id
    }

    private func nextAfter(_ id: String) -> String? {
        let live = order
        guard let first = live.first else { return nil }
        let all = players.filter { ($0.connected && $0.inRound) || $0.id == id }
        guard let i = all.firstIndex(where: { $0.id == id }) else { return first.id }
        for k in 1...all.count {
            let p = all[(i + k) % all.count]
            if p.connected && p.inRound { return p.id }
        }
        return first.id
    }

    /// Play `cards` on your turn. Returns false if it isn't a legal play.
    @discardableResult
    func play(_ id: String, _ cards: [Int]) -> Bool {
        guard phase == .PLAYING, id == turnId, let p = player(id),
              cards.allSatisfy({ p.hand.contains($0) }), let combo = BigTwo.classify(cards) else { return false }
        if let m = mustInclude, !combo.cards.contains(m) { return false }
        if let l = lastPlay, !combo.beats(l) { return false }
        p.hand.removeAll { combo.cards.contains($0) }
        lastPlay = combo; lastBy = id; passes = 0; mustInclude = nil
        for q in players { q.passed = false }
        if p.hand.isEmpty { endBigTwoRound(p); return true }
        turnId = nextAfter(id)
        return true
    }

    /// Pass on your turn (not allowed when you lead).
    @discardableResult
    func pass(_ id: String) -> Bool {
        guard phase == .PLAYING, id == turnId, lastPlay != nil, let p = player(id) else { return false }
        p.passed = true
        passes += 1
        let live = order
        if passes >= live.count - 1 {
            // everyone else passed: the last player to play leads a new trick
            let leader = lastBy.flatMap { lb in live.contains { $0.id == lb } ? lb : nil } ?? nextAfter(id)
            lastPlay = nil; lastBy = nil; passes = 0
            for q in players { q.passed = false }
            turnId = leader
        } else {
            turnId = nextAfter(id)
        }
        return true
    }

    private func endBigTwoRound(_ w: Player) {
        phase = .REVEAL
        winnerId = w.id; tie = false; turnId = nil
        var sum = 0
        for l in order where l.id != w.id { let pen = l.hand.count; l.score -= pen; l.delta = -pen; sum += pen }
        w.score += sum; w.delta = sum; w.wins += 1
    }

    /// 電腦玩家 for 大老二: lead the lowest card in the biggest group; follow with the smallest beater.
    private func botBigTwo() -> Bool {
        guard let tid = turnId, let b = player(tid), b.isBot else { return false }
        let legal = BigTwo.legalPlays(b.hand, last: lastPlay, must: mustInclude)
        if lastPlay == nil {
            guard let low = b.hand.min() else { return false }
            let pick = legal.filter { $0.cards.contains(low) }.sorted { a, c in
                if a.kind.size != c.kind.size { return a.kind.size > c.kind.size }
                if a.kind.tier != c.kind.tier { return a.kind.tier < c.kind.tier }
                return a.key < c.key
            }.first ?? legal.first
            guard let pick else { return false }
            return play(b.id, pick.cards)
        }
        guard let pick = legal.first else { return pass(b.id) }
        // don't burn a 2 too early while everyone still has plenty of cards
        let othersMin = order.filter { $0.id != b.id }.map { $0.hand.count }.min() ?? 13
        if pick.cards.contains(where: { Cards.rank($0) == 12 }) && othersMin > 5 && Int.random(in: 0..<3) == 0 { return pass(b.id) }
        return play(b.id, pick.cards)
    }

    // MARK: - 抽鬼牌

    /// Quick reaction, any time.
    func emote(_ id: String, _ e: String) {
        guard let p = player(id), !e.isEmpty, e.count <= 8 else { return }
        p.emote = e; p.emoteSeq += 1
    }

    private var holders: [Player] { order.filter { !$0.hand.isEmpty } }

    /// The next seated player after `id` who still holds cards (not `id` itself).
    private func nextHolder(_ id: String) -> Player? {
        let all = players.filter { ($0.connected && $0.inRound) || $0.id == id }
        guard let i = all.firstIndex(where: { $0.id == id }) else { return holders.first { $0.id != id } }
        if all.count < 2 { return nil }
        for k in 1..<all.count {
            let p = all[(i + k) % all.count]
            if p.connected && p.inRound && !p.hand.isEmpty { return p }
        }
        return nil
    }

    /// Who the current drawer draws from.
    var drawTarget: String? {
        guard phase == .PLAYING, mode == .oldmaid, let t = turnId else { return nil }
        return nextHolder(t)?.id
    }

    /// Throw away every pair (same rank) from a hand.
    private func discardPairs(_ p: Player) {
        var out: [Int] = []
        for (_, cs) in Dictionary(grouping: p.hand.filter { $0 != Cards.JOKER }, by: { Cards.rank($0) }) {
            out += cs.prefix(cs.count / 2 * 2)
        }
        p.hand.removeAll { out.contains($0) }
    }

    private func markOut(_ p: Player) { if p.place < 0 && p.hand.isEmpty { p.place = outCount; outCount += 1 } }

    private func beginOldMaid() {
        phase = .PLAYING
        winnerId = nil; tie = false; loserId = nil
        aim = nil; drawBy = nil; drawFrom = nil; drawCard = nil; drawPair = []; outCount = 0
        for p in players { p.inRound = p.connected; p.hand = []; p.place = -1; p.delta = 0 }
        let live = order
        guard !live.isEmpty else { return }
        let first = max(0, round - 1) % live.count
        let deck = (Array(0..<52) + [Cards.JOKER]).shuffled()
        for (i, c) in deck.enumerated() { live[(first + i) % live.count].hand.append(c) }
        for k in 0..<live.count { let p = live[(first + k) % live.count]; discardPairs(p); p.hand.shuffle(); markOut(p) }
        turnId = (0..<live.count).map { live[(first + $0) % live.count] }.first { !$0.hand.isEmpty }?.id
        _ = checkOldMaidEnd()
    }

    /// The drawer points at a card (not drawn yet) — everyone sees it live.
    func aimAt(_ id: String, _ idx: Int) {
        guard phase == .PLAYING, mode == .oldmaid, id == turnId, let t = drawTarget.flatMap({ player($0) }) else { return }
        aim = t.hand.indices.contains(idx) ? idx : nil
    }

    /// The player being drawn from mixes up their cards.
    func shuffleHand(_ id: String) {
        guard phase == .PLAYING, mode == .oldmaid, let p = player(id) else { return }
        p.hand.shuffle()
        if id == drawTarget { aim = nil }
    }

    /// Draw the card at `idx` from the player after you.
    @discardableResult
    func draw(_ id: String, _ idx: Int) -> Bool {
        guard phase == .PLAYING, mode == .oldmaid, id == turnId, let p = player(id),
              let t = drawTarget.flatMap({ player($0) }), t.hand.indices.contains(idx) else { return false }
        let card = t.hand.remove(at: idx)
        p.hand.append(card)
        if card != Cards.JOKER, let mate = p.hand.first(where: { $0 != card && $0 != Cards.JOKER && Cards.rank($0) == Cards.rank(card) }) {
            p.hand.removeAll { $0 == mate || $0 == card }
            drawPair = [mate, card]
        } else { drawPair = [] }
        drawBy = id; drawFrom = t.id; drawCard = card; drawSeq += 1; aim = nil
        t.hand.shuffle()
        markOut(t); markOut(p)
        if checkOldMaidEnd() { return true }
        turnId = nextHolder(id)?.id
        return true
    }

    /// One left holding cards (the joker) → round over.
    private func checkOldMaidEnd() -> Bool {
        let h = holders
        if h.count > 1 { return false }
        endOldMaid(h.first)
        return true
    }

    private func endOldMaid(_ loser: Player?) {
        phase = .REVEAL
        turnId = nil; aim = nil; tie = false
        loserId = loser?.id
        let live = order
        let n = live.count
        // 先出完的人分數高:第 1 個出完 n-1 分 … 拿著鬼牌的人 0 分
        for p in live {
            p.delta = (p.id == loserId || p.place < 0) ? 0 : max(0, n - 1 - p.place)
            p.score += p.delta
        }
        let w = live.filter { $0.place >= 0 }.min { $0.place < $1.place }
        winnerId = w?.id
        w?.wins += 1
    }

    /// Someone left mid-round: hand their cards to the next holder so every pair can still be made.
    private func oldMaidLeave(_ id: String) {
        guard let p = player(id) else { return }
        let heir = nextHolder(id)
        if !p.hand.isEmpty, let heir {
            heir.hand += p.hand; p.hand = []
            discardPairs(heir); heir.hand.shuffle(); markOut(heir)
        }
        if checkOldMaidEnd() { return }
        if turnId == id || (turnId.flatMap({ player($0) })?.hand.isEmpty ?? true) {
            turnId = (heir.flatMap { $0.hand.isEmpty ? nil : $0 } ?? holders.first)?.id
        }
        aim = nil
    }

    /// How long the host waits before the next bot move (抽鬼牌: quick finger moves, a pause after each draw).
    func botDelayMs() -> Int {
        if mode == .liar && phase == .PLAYING {
            if allRolled { return Int.random(in: 1100...2000) }
            return order.contains { $0.isBot && $0.shaking } ? Int.random(in: 900...1500) : Int.random(in: 300...700)
        }
        guard mode == .oldmaid, phase == .PLAYING else { return Int.random(in: 700...1300) }
        return aim == nil ? Int.random(in: 1500...2100) : Int.random(in: 550...950)
    }

    /// 電腦玩家 for 抽鬼牌. A drawing bot hovers over 2–4 cards before it commits, so you can watch its finger;
    /// a bot being drawn from reacts to where the finger is (honestly, mostly) and gloats when its joker is taken.
    private func botOldMaid() -> Bool {
        guard let tid = turnId, let t = drawTarget.flatMap({ player($0) }), !t.hand.isEmpty else { return false }
        if drawSeq > 0 && drawCard == Cards.JOKER && reacted != "d\(drawSeq)" {
            reacted = "d\(drawSeq)"
            if let from = drawFrom.flatMap({ player($0) }), from.isBot, Int.random(in: 0..<3) != 0 { emote(from.id, "😈"); return true }
            if let by = drawBy.flatMap({ player($0) }), by.isBot, Int.random(in: 0..<3) != 0 { emote(by.id, "😱"); return true }
        }
        if t.isBot, let a = aim, t.hand.indices.contains(a), reacted != "a\(drawSeq):\(a)" {
            reacted = "a\(drawSeq):\(a)"
            if Int.random(in: 0..<5) < 3 {
                let joker = t.hand[a] == Cards.JOKER
                let honest = Int.random(in: 0..<5) < 3
                emote(t.id, (joker == honest ? ["😏", "🤫", "😈"] : ["😱", "🙏"]).randomElement()!)
                return true
            }
        }
        guard let b = player(tid), b.isBot else { return false }
        let n = t.hand.count
        guard let a = aim else { botHovers = Int.random(in: 1...3); aim = Int.random(in: 0..<n); return true }
        if botHovers > 0 && n > 1 {
            botHovers -= 1
            var j = Int.random(in: 0..<(n - 1)); if j >= a { j += 1 }
            aim = j
            return true
        }
        return draw(b.id, min(max(a, 0), n - 1))
    }

    // MARK: - 吹牛

    /// 1 is the biggest face when comparing bids of the same count.
    private func faceRank(_ f: Int) -> Int { f == 1 ? 7 : f }

    /// The smallest count allowed for the first bid: 人數+1 (齋: 人數).
    func liarMin(_ z: Bool) -> Int { order.count + (z ? 0 : 1) }

    /// Is "c 個 f" (齋 if z or f == 1) a legal next bid?
    func bidOk(_ c: Int, _ f: Int, _ z0: Bool) -> Bool {
        guard (1...6).contains(f) else { return false }
        let z = z0 || f == 1
        if c > order.count * DICE { return false }
        guard let cur = bid else { return c >= liarMin(z) }
        if cur.zhai && !z { return false }                  // once 齋, stays 齋
        if z && !cur.zhai { return c >= cur.count }        // 改喊齋: same count is enough
        return c > cur.count || (c == cur.count && faceRank(f) > faceRank(cur.face))
    }

    /// How many dice on the table count for "x 個 f".
    func countFace(_ f: Int, _ z: Bool) -> Int {
        order.reduce(0) { $0 + $1.dice.filter { d in d == f || (!z && f != 1 && d == 1) }.count }
    }

    private func beginLiar() {
        phase = .PLAYING
        winnerId = nil; tie = false; loserId = nil
        bid = nil; bids = []; openBy = nil; actual = 0
        for p in players {
            p.inRound = p.connected; p.delta = 0
            for i in 0..<DICE { p.dice[i] = 0; p.taken[i] = false }
            p.needsRoll = p.connected; p.shaking = false
        }
        let live = order
        guard !live.isEmpty else { return }
        // 輸的人先喊; round 1 (or if they left) by seat
        if let s = liarStarter, live.contains(where: { $0.id == s }) { turnId = s }
        else { turnId = live[max(0, round - 1) % live.count].id }
    }

    /// Bid "c 個 f" (齋 if z) on your turn.
    @discardableResult
    func bidLiar(_ id: String, _ c: Int, _ f: Int, _ z: Bool) -> Bool {
        guard phase == .PLAYING, mode == .liar, id == turnId, allRolled, bidOk(c, f, z) else { return false }
        let b = Bid(by: id, count: c, face: f, zhai: z || f == 1)
        bid = b; bids.append(b)
        turnId = nextAfter(id)
        return true
    }

    /// 開! Count the table: the bid stands → the opener loses, otherwise the bidder loses.
    @discardableResult
    func openLiar(_ id: String) -> Bool {
        guard phase == .PLAYING, mode == .liar, id == turnId, let b = bid else { return false }
        openBy = id
        actual = countFace(b.face, b.zhai)
        let loser = actual >= b.count ? id : b.by
        endLiar(loser, loser == id ? b.by : id)
        return true
    }

    private func endLiar(_ loser: String?, _ winner: String?) {
        phase = .REVEAL
        turnId = nil; tie = false
        loserId = loser; winnerId = winner
        liarStarter = loser
        for p in order { p.delta = 0 }
        if let l = loser.flatMap({ player($0) }) { l.delta = -1; l.score -= 1 }
        if let w = winner.flatMap({ player($0) }) { w.wins += 1 }
    }

    private func liarLeave(_ id: String) {
        let live = order
        if live.count < 2 { endLiar(nil, live.first?.id); return }
        if turnId == id { turnId = nextAfter(id) }
    }

    /// P(at least `need` successes in `n` tries with chance `p`).
    private func atLeast(_ need: Int, _ n: Int, _ p: Double) -> Double {
        if need <= 0 { return 1 }
        if need > n { return 0 }
        var sum = 0.0
        var c = 1.0
        for k in 0...n {
            if k > 0 { c = c * Double(n - k + 1) / Double(k) }
            if k >= need { sum += c * pow(p, Double(k)) * pow(1 - p, Double(n - k)) }
        }
        return sum
    }

    private func chance(_ me: Player, _ c: Int, _ f: Int, _ z: Bool) -> Double {
        let own = me.dice.filter { d in d == f || (!z && f != 1 && d == 1) }.count
        let unknown = (order.count - 1) * DICE
        return atLeast(c - own, unknown, (z || f == 1) ? 1.0 / 6 : 1.0 / 3)
    }

    /// 電腦玩家 for 吹牛: rolls, then either opens a bid that's probably false, or raises to the most
    /// believable bid (mostly faces it holds, sometimes a bluff).
    private func botLiar() -> Bool {
        // bots shake their cup for a moment, then slam it down
        if let b = order.first(where: { $0.isBot && $0.needsRoll && $0.shaking }) { roll(b.id); return true }
        if let b = order.first(where: { $0.isBot && $0.needsRoll }) { b.shaking = true; return true }
        guard allRolled, let b = turnId.flatMap({ player($0) }), b.isBot else { return false }
        if let cur = bid, chance(b, cur.count, cur.face, cur.zhai) < 0.3 + Double.random(in: 0..<0.15) {
            return openLiar(b.id)
        }
        let base = bid?.count ?? liarMin(true)
        var best: Bid?
        var bestScore = -1e9
        for c in base...(base + 2) { for f in 1...6 { for z in [false, true] {
            guard bidOk(c, f, z) else { continue }
            let zz = z || f == 1
            let score = chance(b, c, f, zz) - Double(c - base) * 0.08 + Double.random(in: 0..<0.25)
            if score > bestScore { bestScore = score; best = Bid(by: b.id, count: c, face: f, zhai: zz) }
        } } }
        guard let pick = best else { return bid != nil ? openLiar(b.id) : false }
        return bidLiar(b.id, pick.count, pick.face, pick.zhai)
    }
}
