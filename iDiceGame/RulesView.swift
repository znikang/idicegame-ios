import SwiftUI

/// 玩法說明
struct RulesView: View {
    @Environment(\.dismiss) private var dismiss

    private let hands: [(String, [Int], String)] = [
        ("五條", [6, 6, 6, 6, 6], "五顆一樣"),
        ("四條", [5, 5, 5, 5, 2], "四顆一樣"),
        ("葫蘆", [4, 4, 4, 2, 2], "三條＋一對"),
        ("順子", [2, 3, 4, 5, 6], "1-5 或 2-6，2-6 比較大"),
        ("三條", [3, 3, 3, 6, 1], "三顆一樣"),
        ("兩對", [6, 6, 2, 2, 5], "兩組一對"),
        ("一對", [4, 4, 1, 3, 6], "兩顆一樣"),
        ("散牌", [6, 5, 3, 2, 1], "什麼都沒有，比最大的點數"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("玩法說明").font(.system(size: 28, weight: .black)).foregroundColor(kGold)
                    Spacer()
                    Button("完成") { dismiss() }
                }
                Text("目標：用最後拿出的 5 顆骰子湊出最大的撲克牌型。").foregroundColor(.secondary)

                section("開始前", [
                    "大家連同一個 Wi-Fi。一人按「開房間」當房主，其他人按「找房間加入」。",
                    "至少 2 個人才能開始，房主決定幾局分勝負。",
                ])
                section("一局怎麼玩", [
                    "1. 每個人按「擲骰」或搖手機，擲自己的 5 顆骰子。",
                    "2. 別人的骰子是蓋住的（深紅色），看不到點數；他擲的時候你會看到骰子在翻滾。",
                    "3. 大家都擲完後，輪到的人「喊」這一步大家要拿出幾顆，每次最多 \(MAX_TAKE) 顆。",
                    "4. 每個人從自己還沒拿出的骰子裡，挑同樣數量拿出來。拿出的骰子就固定了，是最後比牌用的。",
                    "5. 所有人都拿出後，這一步拿出的骰子才一起翻開給大家看。",
                    "6. 沒拿出的骰子要重新擲，然後換下一個人喊。重複到 5 顆全部拿出。",
                ])
                section("誰來喊", ["每一步換下一個人喊。", "每一局第一個喊的人也會輪流換。"])
                section("重擲（整局限一次）", [
                    "輪到你喊、大家都擲完之後，如果骰得不好，可以搖手機或按按鈕，重擲自己還沒拿出的骰子。",
                    "每局只能用一次，用完就不能再用。",
                ])

                title("牌型大小（由大到小）")
                ForEach(hands, id: \.0) { h in
                    HStack(spacing: 8) {
                        Text(h.0).bold().frame(width: 44, alignment: .leading)
                        HStack(spacing: 2) {
                            ForEach(0..<h.1.count, id: \.self) { i in
                                DieView(value: h.1[i], size: 30, animateOnAppear: false)
                            }
                        }
                    }
                    .padding(.top, 4)
                    Text(h.2).font(.caption).foregroundColor(.secondary).padding(.leading, 52)
                }
                bullets([
                    "牌型一樣時比點數：先比組成牌型的那幾顆，例如三條 6 大過三條 5；再比剩下的。",
                    "完全一樣就是平手，這局沒有人贏。",
                ])
                section("勝負", ["每局牌型最大的人贏一局，所有局打完後，贏最多局的人獲勝。"])
                section("中途加入", ["遊戲進行中才加入的人會先觀戰，下一局自動加入。"])

                Text("🃏 大老二").font(.system(size: 24, weight: .black)).foregroundColor(kGold).padding(.top, 28)
                Text("房主在房間裡選「大老二」，2–4 人，不用籌碼。").foregroundColor(.secondary)
                section("大小", [
                    "點數：3 最小，接著 4 5 6 7 8 9 10 J Q K A，2 最大。",
                    "點數一樣比花色：♣ < ♦ < ♥ < ♠。",
                ])
                section("可以出的牌", [
                    "單張、對子，或 5 張的牌組。",
                    "5 張由小到大：順子 < 葫蘆（三張＋一對）< 鐵支（四張＋一張）< 同花順。",
                    "順子：A2345 最小，10JQKA 最大，不能繞（例如 JQKA2 不行）。",
                ])
                section("怎麼玩", [
                    "每人發 13 張。有 ♣3 的人先出，第一手要包含 ♣3（人少時沒發到 ♣3，就由最小的那張開始）。",
                    "輪到你時，出同樣張數、而且更大的牌，或按「過」。",
                    "其他人都過了，最後出牌的人重新自由出牌。",
                    "按「提示」會幫你挑能出的牌，多按幾次換一組。",
                ])
                section("計分", [
                    "最先出完的人贏這局。其他人手上剩幾張就扣幾分，全部加給贏家。",
                    "所有局打完後，總分最高的人獲勝。",
                ])

                Text("👻 抽鬼牌").font(.system(size: 24, weight: .black)).foregroundColor(kGold).padding(.top, 28)
                Text("房主在房間裡選「抽鬼牌」，2 人以上，可以加電腦玩家。").foregroundColor(.secondary)
                section("怎麼玩", [
                    "1. 一副牌加一張鬼牌，全部發完。手上同點數的兩張自動配成一對丟掉。",
                    "2. 輪到你時，從下一位玩家手上抽一張（你只看得到牌背）。先點一張，再按「抽這張」。",
                    "3. 抽到能配對的牌就丟掉那一對；手牌出完的人就安全了。",
                    "4. 最後拿著鬼牌的人輸。",
                ])
                section("互動", [
                    "你點哪張牌，對方會即時看到你的手指停在哪張 👆 —— 他知道那是不是鬼牌。",
                    "被抽的人可以隨時按「洗牌」把牌打亂。",
                    "下面的表情 😏 😱 🙏 可以丟給大家看，虛張聲勢。",
                ])
                section("計分", [
                    "越早出完分數越高：第 1 個出完拿（人數−1）分，依序遞減，拿著鬼牌的人 0 分。",
                    "所有局打完後，總分最高的人獲勝。",
                ])

                Text("🗣️ 吹牛").font(.system(size: 24, weight: .black)).foregroundColor(kGold).padding(.top, 28)
                Text("房主在房間裡選「吹牛」，2 人以上，可以加電腦玩家。").foregroundColor(.secondary)
                section("怎麼玩", [
                    "1. 每人 5 顆骰子，搖完只有自己看得到。",
                    "2. 輪流喊「全場有幾個幾點」，例如「4 個 5」。下一個人要喊更大，或喊「開」。",
                    "3. 開了就翻開全部骰子來數：數到了 → 開的人輸；數不到 → 喊的人輸。輸的人直接結算這局。",
                    "4. 下一局由輸的人先喊。",
                ])
                section("喊數規則", [
                    "第一個喊的最少要喊「人數＋1」個（喊齋最少「人數」個）。",
                    "之後要喊更大：數量更多，或數量一樣但點數更大（2 < 3 < 4 < 5 < 6 < 1）。",
                    "1 是百搭，可以當任何點數。",
                    "齋：喊「齋」（或直接喊 1）之後，1 就不算百搭了，這局之後都只能喊齋。從一般改喊齋，數量一樣就可以。",
                ])
                section("計分", ["每局輸的人記一次。全部局打完，輸最少的人是冠軍。"])
            }
            .padding(20)
        }
        .background(CasinoBackground().ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func title(_ t: String) -> some View {
        Text(t).font(.headline).foregroundColor(kGold).padding(.top, 18)
    }

    private func bullets(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
        }
    }

    @ViewBuilder private func section(_ t: String, _ items: [String]) -> some View {
        title(t)
        bullets(items)
    }
}
