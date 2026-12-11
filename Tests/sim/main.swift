// Bot-only games in every mode on the real iOS engine (Game.swift + BigTwo.swift + Messages.swift),
// checking each one finishes and every state survives the JSON round trip.
// Run: swiftc -O iDiceGame/Game.swift iDiceGame/BigTwo.swift iDiceGame/Messages.swift Tests/sim/main.swift -o sim && ./sim
import Foundation

var failures = 0
func check(_ ok: Bool, _ msg: @autoclosure () -> String) { if !ok { failures += 1; print("FAIL:", msg()) } }

func botsOnly(_ n: Int, _ mode: Mode, rounds: Int) -> Game {
    let g = Game(code: "0000", hostId: "h", hostName: "房主")
    for _ in 0..<n { _ = g.addBot() }
    g.players.removeAll { $0.id == "h" }
    g.players[0].isHost = true
    g.chooseMode(mode)
    g.configureRounds(rounds)
    g.start()
    return g
}

let cases: [(Mode, ClosedRange<Int>)] = [(.dice, 2...6), (.bigtwo, 2...4), (.oldmaid, 2...7), (.liar, 2...7)]
for (mode, sizes) in cases {
    var games = 0, steps = 0
    for n in sizes {
        for _ in 0..<15 {
            let g = botsOnly(n, mode, rounds: 3)
            check(g.phase != .LOBBY, "\(mode) n=\(n) did not start")
            var guardN = 0
            while g.phase != .OVER && guardN < 20000 {
                guardN += 1
                if g.phase == .REVEAL { g.next(); continue }
                if !g.botMove() { check(false, "\(mode) n=\(n) stuck in \(g.phase) turn=\(g.turnId ?? "-")"); break }
                // every few moves, everyone's view must parse back
                if guardN % 7 == 0 {
                    for p in g.players {
                        guard let st = parseState(g.toJson(you: p.id)) else { check(false, "\(mode) state does not parse"); break }
                        check(st.mode == mode, "\(mode) mode lost in JSON")
                        check(st.players.count == g.players.count, "\(mode) players lost in JSON")
                    }
                }
            }
            check(g.phase == .OVER, "\(mode) n=\(n) never finished (\(g.phase))")
            games += 1; steps += guardN
            switch mode {
            case .bigtwo: check(g.players.reduce(0) { $0 + $1.score } == 0, "bigtwo scores not zero-sum")
            case .liar: check(g.players.reduce(0) { $0 + $1.score } == -3, "liar: one loser per round")
            case .oldmaid: check(g.players.reduce(0) { $0 + $1.score } == 3 * n * (n - 1) / 2, "oldmaid score total")
            default: break
            }
        }
    }
    print("\(mode): \(games) games, \(steps) moves")
}

// hidden information
do {
    let g = botsOnly(3, .bigtwo, rounds: 1)
    let me = g.players[0].id
    let st = parseState(g.toJson(you: me))!
    check(st.players.first { $0.id == me }?.cards?.count == 13, "bigtwo: own 13 cards")
    check(st.players.filter { $0.id != me }.allSatisfy { $0.cards == nil && $0.count == 13 }, "bigtwo: others hidden")
}
do {
    let g = botsOnly(3, .liar, rounds: 1)
    for p in g.players { g.roll(p.id) }
    let me = g.players[0].id
    let st = parseState(g.toJson(you: me))!
    check(st.players.first { $0.id == me }!.dice.allSatisfy { (1...6).contains($0) }, "liar: own dice")
    check(st.players.filter { $0.id != me }.allSatisfy { $0.dice.allSatisfy { $0 == -1 } }, "liar: others hidden")
    check(!g.bidOk(3, 5, false) && g.bidOk(4, 5, false) && g.bidOk(3, 5, true), "liar: opening minimum")
}

print(failures == 0 ? "ALL OK" : "\(failures) FAILURES")
exit(failures == 0 ? 0 : 1)
