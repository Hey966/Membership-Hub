# Google Play Data safety 申報草稿（v2.0.0 商店版）

2026-12-07 依 `main` 程式整理，適用 `com.hey966.membership_hub` v2.0.0（建置號 25 起）。送出前由使用者在 Play Console 逐題核對；App 功能改變時須同步更新本檔、隱私權政策（[PR #7](https://github.com/Hey966/Membership-Hub/pull/7) 的 `backend/public/privacy/`） 與 Play Console。

## 依據：商店版實際行為

| 項目 | 商店版行為 | 依據 |
| --- | --- | --- |
| 帳號 | 無註冊、登入或帳號系統 | 程式無帳號功能 |
| 問題回報 | 停用，不傳送 | `storeBuild` 時隱藏入口、`maintenance.dart` 不送出 |
| Pro／付費 | 停用 | `main.dart` 只在非商店版或測試版建立 `ProAccess` |
| 自架更新 | 停用 | `update_service.dart` 在商店版直接拒絕 |
| 網路請求 | 只 GET 公開商家目錄 `raw.githubusercontent.com/.../merchants.json`（HTTPS），不帶使用者資料 | `main.dart` `catalogUrl` |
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
| 你的 App 是否收集或分享任何必須申報的使用者資料類型？ | **否**（見下方「待確認」） | App 本身不把使用者資料傳出裝置。只在裝置上處理的資料不算「收集」。 |
| 傳輸中的資料是否加密？ | 選「否」時不必填 | 若因 ML Kit 改填「是」：是，HTTPS。 |
| 使用者是否可以要求刪除資料？ | 選「否」時不必填 | 沒有帳號，也沒有伺服器端資料；使用者可在 App 內刪除或移除 App。 |
| 帳號建立方式 | 「我的 App 不允許使用者建立帳號」 | 因此不需要帳號刪除網址。 |

### 只在裝置上處理、不必申報的資料

收藏、使用次數、自訂商家、提醒、會員錢包條碼、相機影像與圖片辨識結果、生物辨識（由作業系統處理，App 只拿到成功或失敗）。

## 待確認（送出前必做）

1. **ML Kit 的資料傳輸：** Android 使用內建 ML Kit 條碼模型，Google 的 [ML Kit Android data disclosure](https://developers.google.com/ml-kit/android-data-disclosure) 說明 ML Kit 可能把裝置與 App 資訊、效能指標等診斷資料傳給 Google。Claude 的環境打不開該頁，請使用者開頁核對：
   - 若頁面要求開發者申報：改填「是，有收集」，類別通常為「App 資訊與效能 → 診斷資訊」（以及頁面列出的其他類別），用途選「分析」或頁面指定的用途，「不分享」、「傳輸中加密：是」、收集為「必要」或依頁面說明。
   - 若頁面說明可不申報：維持「否」。
   - 不論結果，隱私權政策已寫明「作業系統元件（例如條碼辨識）可能依 Google 政策蒐集診斷資訊」。
2. **目標年齡層：** 隱私權政策寫「不以 13 歲以下兒童為對象」。Play Console「目標對象和內容」請選 13 歲以上，兩者需一致。
3. **隱私權政策網址：** 填 `https://membership-hub-feedback.netlify.app/privacy/`，須等 [PR #7](https://github.com/Hey966/Membership-Hub/pull/7) 填完欄位並合併後才會上線。

## 未來需要改申報的情況

開啟以下任一功能前，先更新本檔、隱私權政策與 Play Console：

- 問題回報（會傳送回報文字、類型、商家、版本、平台，且服務商可能留存 IP）：需申報「App 活動／其他使用者產生的內容」及「App 資訊與效能」等。
- 帳號、雲端備份或同步：需申報個人識別資訊與 App 資料，並提供帳號與資料刪除方式和網址。
- 付費功能：需申報購買紀錄，並說明退款與恢復購買。
- 加入分析、廣告或當機回報 SDK。
