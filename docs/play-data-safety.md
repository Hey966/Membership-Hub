# Google Play Data safety 申報草稿（v2.0.0 商店版）

2026-12-07 依 `main` 程式整理，12-08 因商店版重新開放問題回報改寫，適用 `com.hey966.membership_hub` v2.0.0（建置號 25 起）。送出前由使用者在 Play Console 逐題核對；App 功能改變時須同步更新本檔、隱私權政策（`backend/public/privacy/`）與 Play Console。

## 依據：商店版實際行為

| 項目 | 商店版行為 | 依據 |
| --- | --- | --- |
| 帳號 | 無註冊、登入或帳號系統 | 程式無帳號功能 |
| 問題回報（選用） | 使用者填寫並勾選同意後，以 HTTPS POST 傳送問題類型、商家名稱（選填）、問題描述、App 版本、平台到 `membership-hub-feedback.netlify.app/api/feedback`，存成私人 GitHub 儲存庫的 issue；不帶裝置識別碼或 App 內其他資料 | `maintenance.dart`、`backend/netlify/functions/feedback.mjs` |
| Pro／付費 | 停用 | `main.dart` 只在非商店版或測試版建立 `ProAccess` |
| 自架更新 | 停用 | `update_service.dart` 在商店版直接拒絕 |
| 網路請求 | GET 公開商家目錄 `raw.githubusercontent.com/.../merchants.json`（HTTPS，不帶使用者資料）；問題回報見上列 | `main.dart` `catalogUrl` |
| 開啟商家 | 交給系統開啟商家 App、網站或商店頁 | `url_launcher` |
| 本機資料 | 收藏、排序、使用次數、自訂商家與群組、提醒、語言與主題（SharedPreferences）；會員錢包（作業系統安全儲存）；加密備份由使用者匯出到自選位置 | `wallet_data.dart`、`app_backup.dart` |
| 系統備份 | Android `allowBackup=false` | `tools/prepare.sh` |
| 廣告、分析、當機回報 SDK | 無 | `pubspec.yaml` |
| 相機掃碼 | `mobile_scanner` 7.5.0，Android 預設使用**內建（bundled）ML Kit** 條碼模型，在裝置上辨識 | pub.dev 說明 |
| 權限 | 網路、相機（iOS 說明字串；Android 由套件宣告）、生物辨識、通知、開機後重設提醒 | `tools/prepare.sh` |

## 建議填答

### 資料收集與安全性

| 問題 | 建議答案 | 說明 |
| --- | --- | --- |
| 你的 App 是否收集或分享任何必須申報的使用者資料類型？ | **是** | 問題回報會把使用者輸入的文字傳出裝置。 |
| 傳輸中的資料是否加密？ | **是** | 回報與目錄下載都用 HTTPS。 |
| 使用者是否可以要求刪除資料？ | **是** | 來信附回報編號即可刪除該筆回報（隱私權政策第 7 節、支援頁）。 |
| 帳號建立方式 | 「我的 App 不允許使用者建立帳號」 | 因此不需要帳號刪除網址。 |

### 要申報的資料類型

| 類別 → 資料類型 | 收集／分享 | 是否必要 | 用途 | 說明 |
| --- | --- | --- | --- | --- |
| App 活動 → 其他使用者產生的內容 | 收集；不分享 | 選用（使用者可選擇不回報） | App 功能、分析 | 問題描述、商家名稱、問題類型。 |
| App 資訊與效能 → 其他 App 效能資料 | 收集；不分享 | 選用 | App 功能、分析 | App 版本與平台，用來重現問題。 |

- **不算「分享」：** Netlify 與 GitHub 是代我們傳送、保存的服務商，依 Play 定義不屬於分享。
- **不必申報 IP 位址：** 我們不保存 IP；服務商為安全與限流處理 IP，不用於推估位置。若 Play Console 的說明與此不符，以 Console 為準。
- **資料不經處理為暫時性：** 不適用，回報會保存（最長兩年）。

### 只在裝置上處理、不必申報的資料

收藏、使用次數、自訂商家、提醒、會員錢包條碼、相機影像與圖片辨識結果、生物辨識（由作業系統處理，App 只拿到成功或失敗）。

## 待確認（送出前必做）

1. **ML Kit 的資料傳輸：** Android 使用內建 ML Kit 條碼模型，Google 的 [ML Kit Android data disclosure](https://developers.google.com/ml-kit/android-data-disclosure) 說明 ML Kit 可能把裝置與 App 資訊、效能指標等診斷資料傳給 Google。Claude 的環境打不開該頁，請使用者開頁核對：
   - 若頁面要求開發者申報：在上表加上「App 資訊與效能 → 診斷資訊」（以及頁面列出的其他類別），用途選「分析」或頁面指定的用途，「不分享」，收集為「必要」或依頁面說明。
   - 若頁面說明可不申報：維持上表。
   - 不論結果，隱私權政策已寫明「作業系統元件（例如條碼辨識）可能依 Google 政策蒐集診斷資訊」。
2. **目標年齡層：** 隱私權政策寫「不以 13 歲以下兒童為對象」。Play Console「目標對象和內容」請選 13 歲以上，兩者需一致。
3. **隱私權政策網址：** 填 `https://membership-hub-feedback.netlify.app/privacy/`（已上線）。
4. **回報保留期限：** 隱私權政策寫「保留至問題處理完畢，最長兩年後刪除」。使用者須定期在私人回報庫刪除超過兩年的 issue，或改成自己做得到的期限。

## 未來需要改申報的情況

開啟以下任一功能前，先更新本檔、隱私權政策與 Play Console：

- 帳號、雲端備份或同步：需申報個人識別資訊與 App 資料，並提供帳號與資料刪除方式和網址。雲端備份的申報草稿見 [`cloud-launch-drafts.md`](cloud-launch-drafts.md)。
- 付費功能：需申報購買紀錄，並說明退款與恢復購買。
- 加入分析、廣告或當機回報 SDK。
