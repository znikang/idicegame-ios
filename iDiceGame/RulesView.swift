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
