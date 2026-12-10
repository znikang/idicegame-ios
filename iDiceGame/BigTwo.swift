import Foundation

// 大老二 (Big Two), Taiwan rules — pure card logic, mirrored 1:1 by the Android Kotlin version.
//
// Card id = rank * 4 + suit, so a bigger id is a bigger single card:
//   rank 0..12 = 3 4 5 6 7 8 9 10 J Q K A 2
//   suit 0..3  = ♣ ♦ ♥ ♠
// Combos: 單張, 對子, and five-card 順子 < 葫蘆 < 鐵支 < 同花順. Only same-size combos compete.

enum Cards {
    static let RANKS = ["3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A", "2"]
    static let SUITS = ["♣", "♦", "♥", "♠"]

    static func rank(_ c: Int) -> Int { c / 4 }
    static func suit(_ c: Int) -> Int { c % 4 }
    static let JOKER = 52        // 抽鬼牌 only
    static func name(_ c: Int) -> String { c == JOKER ? "鬼牌" : SUITS[suit(c)] + RANKS[rank(c)] }
    static func isRed(_ c: Int) -> Bool { suit(c) == 1 || suit(c) == 2 }

    /// Natural position n (A may be 1 or 14, 2 is 2) -> rank index.
    static func rankOfNatural(_ n: Int) -> Int {
        switch n { case 1, 14: return 11; case 2: return 12; default: return n - 3 }
    }
}

enum Kind: Int {
    case single, pair, straight, fullHouse, four, straightFlush
    var label: String { ["單張", "對子", "順子", "葫蘆", "鐵支", "同花順"][rawValue] }
    var size: Int { self == .single ? 1 : (self == .pair ? 2 : 5) }
    var tier: Int { [0, 0, 1, 2, 3, 4][rawValue] }
}

struct Combo {
    let kind: Kind
    let key: Int
    let cards: [Int]

    /// Same number of cards, and bigger (five-card: higher tier first, then key).
    func beats(_ o: Combo) -> Bool {
        guard kind.size == o.kind.size else { return false }
        if kind.size == 5 && kind.tier != o.kind.tier { return kind.tier > o.kind.tier }
        return key > o.key
    }
}

enum BigTwo {
    /// The first natural value s of a 5-card run s..s+4 (1 = A2345 … 10 = 10JQKA), or nil.
    static func straightStart(_ ranks: [Int]) -> Int? {
        let set = Set(ranks)
        guard set.count == 5 else { return nil }
        for s in 1...10 where Set((s..<s + 5).map(Cards.rankOfNatural)) == set { return s }
        return nil
    }

    static func classify(_ cards: [Int]) -> Combo? {
        let cs = Array(Set(cards)).sorted()
        guard cs.count == cards.count else { return nil }
        switch cs.count {
        case 1:
            return Combo(kind: .single, key: cs[0], cards: cs)
        case 2:
            return Cards.rank(cs[0]) == Cards.rank(cs[1]) ? Combo(kind: .pair, key: cs[1], cards: cs) : nil
        case 5:
            let ranks = cs.map(Cards.rank)
            let flush = Set(cs.map(Cards.suit)).count == 1
            if let s = straightStart(ranks) {
                let topRank = Cards.rankOfNatural(s + 4)
                let top = cs.first { Cards.rank($0) == topRank }!
                return Combo(kind: flush ? .straightFlush : .straight, key: s * 4 + Cards.suit(top), cards: cs)
            }
            var groups: [Int: Int] = [:]
            for r in ranks { groups[r, default: 0] += 1 }
            let sizes = groups.values.sorted(by: >)
            if sizes == [3, 2] { return Combo(kind: .fullHouse, key: groups.first { $0.value == 3 }!.key, cards: cs) }
            if sizes == [4, 1] { return Combo(kind: .four, key: groups.first { $0.value == 4 }!.key, cards: cs) }
            return nil
        default:
            return nil
        }
    }

    private static func choose<T>(_ list: [T], _ k: Int) -> [[T]] {
        if k == 0 { return [[]] }
        if list.count < k { return [] }
        var out: [[T]] = []
        for i in list.indices {
            for rest in choose(Array(list[(i + 1)...]), k - 1) { out.append([list[i]] + rest) }
        }
        return out
    }

    /// Every combo that can be made from `hand`.
    static func allCombos(_ hand: [Int]) -> [Combo] {
        var out: [Combo] = []
        let byRank = Dictionary(grouping: hand, by: Cards.rank)
        for c in hand { out.append(Combo(kind: .single, key: c, cards: [c])) }
        for g in byRank.values { for p in choose(g, 2) { if let c = classify(p) { out.append(c) } } }
        for s in 1...10 {
            let need = (s..<s + 5).map(Cards.rankOfNatural)
            if need.contains(where: { (byRank[$0] ?? []).isEmpty }) { continue }
            var acc: [[Int]] = [[]]
            for r in need { acc = acc.flatMap { pre in byRank[r]!.map { pre + [$0] } } }
            for a in acc { if let c = classify(a) { out.append(c) } }
        }
        for (r, g) in byRank {
            if g.count >= 3 {
                for t in choose(g, 3) {
                    for (r2, g2) in byRank where r2 != r && g2.count >= 2 {
                        for p in choose(g2, 2) { if let c = classify(t + p) { out.append(c) } }
                    }
                }
            }
            if g.count == 4 {
                for k in hand where Cards.rank(k) != r { if let c = classify(g + [k]) { out.append(c) } }
            }
        }
        var seen = Set<[Int]>()
        return out.filter { seen.insert($0.cards).inserted }
    }

    /// What may be played now: beats `last` (or anything when leading) and contains `must` if set.
    static func legalPlays(_ hand: [Int], last: Combo?, must: Int?) -> [Combo] {
        allCombos(hand)
            .filter { c in (must == nil || c.cards.contains(must!)) && (last == nil || c.beats(last!)) }
            .sorted { a, b in
                if a.kind.size != b.kind.size { return a.kind.size < b.kind.size }
                if a.kind.tier != b.kind.tier { return a.kind.tier < b.kind.tier }
                return a.key < b.key
            }
    }
}
