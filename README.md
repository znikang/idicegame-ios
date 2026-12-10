# 骰子對戰 (iDiceGame) — iOS

同一個 Wi-Fi 區網就能一起玩的骰子遊戲（SwiftUI + Network.framework）。
與 Android 版（`znikang/idicegame-android`）用同一套 `_idice._tcp` Bonjour + 換行 JSON over TCP 協定，可跨平台連線同玩。

## 玩法（「拿出」比牌）
- 開局每個人按「擲骰」或搖手機擲自己的 5 顆，全程公開。
- 每一步換下一個人當「喊的人」：喊之前若骰得不好，可用掉整局一次的重擲（搖手機或按鈕）；然後喊這步大家要拿出幾顆。
- 每次最多喊拿出 3 顆。所有人各自從沒拿出的骰子挑同樣數量「拿出」固定；剩下的骰子要自己按「擲骰」或搖手機才會重擲（不會自動擲）；全部人擲完換下一人喊，直到 5 顆全部拿出。
- 用最後 5 顆的撲克牌型比大小：五條 > 四條 > 葫蘆 > 順子 > 三條 > 兩對 > 一對 > 散牌。贏的局數最多者勝。
- 搖手機擲骰、擲骰音效（程式即時合成，不需外掛音檔）。

## 在 Mac 上 build
1. Xcode 16 以上開啟 `iDiceGame.xcodeproj`。
2. 選 iPhone 模擬器或實機，按 Run。
3. 首次連線 iOS 會要求「本地網路」權限，請允許（已在 Info.plist 設定用途說明與 `_idice._tcp`）。
4. 兩台裝置（或模擬器 + 手機）在同一個 Wi-Fi：一台開房，另一台找房間加入。

Bundle ID：`com.znikang.idice`
