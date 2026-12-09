# Google Play 商店資訊草稿（v2.0.0）

2026-12-07 依商店版實際功能整理。商店版沒有 Pro、標籤或自架更新，文案不提這些功能。12-08 商店版重新開放選用的問題回報，「重視隱私」段落的說法仍正確（收藏、錢包與提醒不上傳），文案不另提回報。送出前由使用者核對，App 功能改變時同步更新。

字數上限：名稱 30、簡短說明 80、完整說明 4000（Play Console 以字元計）。

## 撰寫原則

- 不寫商家或品牌名稱，避免被誤認為官方或合作（Play 中繼資料政策）。目錄數量寫「近 200 家」，實際為 `assets/merchants.json` 的 193 家，變動時再調整。
- 不使用「最好」「第一」「免費」之類的宣傳字眼或表情符號，也不堆疊關鍵字。
- 只描述裝置上的行為，與隱私權政策、Data safety 一致：不需帳號、資料存在手機上。

## 繁體中文（zh-TW，預設語言）

**應用程式名稱**（19 字元）

```
Membership Hub 會員入口
```

**簡短說明**（37 字元）

```
快速找到常用店家的會員入口，條碼收在本機錢包，到期前提醒你。不需註冊帳號。
```

**完整說明**（約 700 字元）

```
Membership Hub 幫你把散落在各家 App、官方帳號與網頁的會員入口整理在一起。結帳前打開，搜尋店名就能直接跳到會員頁或出示會員條碼。

【快速找到會員入口】
・內建近 200 家餐飲、飲料、百貨、超商、美妝等店家的公開會員入口
・可用店名、簡稱或相近拼字搜尋，也能依類別或入口類型篩選
・已安裝商家 App 時直接開啟；未安裝時前往下載頁或官方網頁
・開啟 App 時自動更新商家目錄，也可手動更新

【整理成你習慣的樣子】
・收藏常用店家，依使用次數、名稱或自訂順序排列
・列表與網格兩種顯示方式
・新增目錄以外的自訂會員入口，並分到自訂群組
・本機使用統計，看看最常打開哪些會員

【會員錢包】
・保存你合法持有的靜態會員條碼，支援 Code128、Code39、EAN-13、EAN-8 與 QR Code
・可用相機掃描或從圖片辨識，影像只在手機上處理
・以指紋、臉部辨識或螢幕鎖解鎖，離開 App 後自動上鎖

【到期提醒】
・為點數、優惠券或會員資格設定到期日，提前幾天通知你

【備份與換機】
・匯出以你的密碼加密的完整備份，換手機時還原收藏、錢包、提醒與設定
・Android 主畫面小工具，快速開啟錢包或提醒

【重視隱私】
・不需註冊帳號，不含廣告與追蹤工具
・你的收藏、錢包與提醒都存在手機上，不會上傳到我們的伺服器

【使用須知】
・Membership Hub 是獨立的個人工具，與各商家及品牌無隸屬或合作關係。會員資格、點數與優惠依各商家規定。
・請只保存商家允許重複使用的靜態會員碼，不要存放支付碼、動態驗證碼或密碼。
・介面支援繁體中文與英文，以及淺色與深色主題。
```

## English (en-US)

**App name** (14 characters)

```
Membership Hub
```

**Short description** (78 characters)

```
Open store membership pages fast, keep codes in a local wallet, get reminders.
```

**Full description** (about 2,000 characters)

```
Membership Hub gathers the membership entries scattered across store apps, official accounts and websites into one place. Before you check out, search for the store and jump straight to its membership page or show your member barcode.

FIND MEMBERSHIP ENTRIES FAST
• Public membership entries for nearly 200 restaurants, drink shops, department stores, convenience stores and beauty retailers in Taiwan
• Search by name, short name or close spelling, and filter by category or entry type
• Opens the store's app when installed, otherwise its download page or official website
• The store directory updates when you open the app, or on demand

ORGANIZE IT YOUR WAY
• Favorite the stores you use and sort by usage, name or your own order
• List and grid layouts
• Add your own membership entries and put them in custom groups
• On-device usage statistics show which memberships you open most

MEMBER WALLET
• Keep static member barcodes you lawfully hold: Code128, Code39, EAN-13, EAN-8 and QR Code
• Scan with the camera or from an image; images are processed on your device
• Unlock with fingerprint, face or screen lock; the wallet locks again when you leave the app

EXPIRY REMINDERS
• Set expiry dates for points, coupons or memberships and get notified days in advance

BACKUP AND NEW PHONES
• Export a full backup encrypted with your password and restore favorites, wallet, reminders and settings on a new phone
• Android home screen widget for quick access to the wallet or reminders

PRIVACY FIRST
• No account required, no ads and no tracking tools
• Your favorites, wallet and reminders stay on your phone and are not uploaded to our servers

PLEASE NOTE
• Membership Hub is an independent personal tool and is not affiliated with or endorsed by any store or brand. Membership, points and offers follow each store's own terms.
• Only store static member codes that the store allows you to reuse. Do not store payment codes, one-time codes or passwords.
• Available in Traditional Chinese and English, with light and dark themes.
```

## 版本資訊（v2.0.0）

Play Console 建立版本時的「版本資訊」，上限 500 字元。只寫使用者看得到的改變，不提 Pro、雲端備份（只在內部測試版）或其他發行管道。App 內「版本更新紀錄」的 v2.0.0 另外寫了 Pro 預覽暫停與 Ocard 開啟方式，給從舊版更新的人看。

```
<zh-TW>
・首次在 Google Play 推出，之後的更新由 Play 商店處理
・新的 App 圖示
・設定頁可送出問題回報，並開啟隱私權政策、服務條款與支援頁
・修正設定頁版本顯示、提醒時間斷行與大字體時的首頁排版
・移除自訂會員前會先確認
・從舊版更新時，收藏、會員錢包、提醒與自訂入口都會保留
</zh-TW>
<en-US>
- First release on Google Play; future updates come through the Play Store
- New app icon
- Send a problem report and open the privacy policy, terms and support page from Settings
- Fixed the version shown in Settings, reminder times breaking across lines and the home layout with large text
- Removing a custom entry now asks first
- Updating from an earlier version keeps your favorites, wallet, reminders and custom entries
</en-US>
```

字數：繁中 146 字元、英文 426 字元。Play Console 可直接貼上含 `<zh-TW>` 標籤的整段，會分別填入兩種語言。

## 其他欄位建議

| 欄位 | 建議 |
| --- | --- |
| 應用程式類別 | 購物（Shopping） |
| 標記 | 會員卡、集點（依 Play Console 可選項目） |
| 聯絡 Email | jack01140206@gmail.com（與支援頁相同） |
| 網站 | `https://membership-hub-feedback.netlify.app/support/`（PR #7 合併後） |
| 隱私權政策 | `https://membership-hub-feedback.netlify.app/privacy/`（PR #7 合併後） |
| 內容分級問卷 | 無暴力、色情、賭博、使用者互動或分享位置，預期為最低分級 |
| 目標對象 | 13 歲以上，與隱私權政策一致 |
| 廣告 | 不含廣告 |

## 素材（待製作）

- 應用程式圖示 512×512 PNG：[`store-assets/play-icon-512.png`](store-assets/play-icon-512.png)。原創圖案（兩張疊放的會員卡、磁條與條碼線），不含任何商家商標；與手機桌面圖示同一張圖。
- 主題圖片 1024×500：[`store-assets/play-feature-graphic-1024x500.png`](store-assets/play-feature-graphic-1024x500.png)。只放英文名稱 Membership Hub 與圖示，文字放左側、避開 Play 可能裁切的邊緣；不放中文標語，以免和商店名稱重複。
- 原始檔在 `platform/icon/*.svg`，修改後執行 `python3 tools/render_icons.py` 重新輸出（需要 Node 版 Playwright 與 Pillow），App 圖示由 `tools/prepare.sh` 在建置時放入 Android 與 iOS 專案。
- 手機截圖：[`store-assets/screenshots/zh-TW/`](store-assets/screenshots/zh-TW/) 已有 7 張可直接上傳的範例截圖，產生方式見 [play-screenshots.md](play-screenshots.md)。以下是原本的拍攝規劃：手機截圖至少 2 張（建議 4 到 8 張）：搜尋首頁、商家詳情、收藏、會員錢包（使用範例條碼，不要用真實會員碼）、到期提醒、設定與備份。截圖不要出現商家商標或真實個資。
