<img src="site/img/drawerly.svg" width="96" alt="">

# 收哪裡（Drawerly）

家裡的櫃子、抽屜、收納盒各放了什麼，記在 iPhone、iPad 上。要找東西時搜尋一下，就知道在哪個房間、哪個櫃子、哪一格。

## 功能

- **一層一層的位置**：房間 › 櫃子 › 抽屜 › 收納盒，每一層都能命名、加註解，整格搬家時連內容一起移。
- **搜尋**：輸入物品名稱、標籤或編號，結果直接列出完整位置，例如「主臥 › 衣櫃 › 左邊第二個抽屜」。
- **QR 標籤**：每個位置有一個編號（例如 `A-03`）和 QR code。印出來貼在櫃子上，用 iPhone 相機一掃就打開那一格。
- **整張 A4 一次印**：內建鶴屋、龍德、Avery 標籤紙格式，也能自訂；用過一半的那張可以從第幾格接著印。
- **照片**：位置和物品都能拍一張照片。
- **數量與到期日**：記下備品還有幾個、食品藥品什麼時候到期，快用完、快過期時通知你。
- **和家人共用**：把整個房間透過 iCloud 分享給家人。
- **Siri 與 Spotlight**：「用收哪裡找東西」，或在主畫面往下滑直接搜尋。
- 正體中文與英文介面。

[在 App Store 免費下載](https://apps.apple.com/app/drawerly/id6845588849)。

## 系統需求

iOS／iPadOS 18 以上。

## 從原始碼建置

需要 Xcode 27 與 xcodegen（`make setup` 會透過 mise 安裝）。

```sh
make setup   # 安裝 xcodegen、設定 pre-push hook
make run     # 在模擬器上建置並啟動
make check   # 格式檢查、翻譯檢查、單元測試
```

## 隱私

資料只存在你的裝置與你自己的 iCloud，沒有我們的伺服器、沒有廣告與追蹤。詳見 [PRIVACY.md](PRIVACY.md)。

## 贊助

贊助完全自願，不會解鎖任何功能。除了 Ko-fi，也可以用 [USDT 或 BTC](https://linzeyan.github.io/zh-tw/support/)。

<a href="https://ko-fi.com/C7A32D2NFU"><img height="36" src="https://storage.ko-fi.com/cdn/kofi6.png?v=6" alt="Buy Me a Coffee at ko-fi.com"></a>
