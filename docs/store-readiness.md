# Membership Hub v2.0.0 上架

## 建置方式

- `bash tools/prepare.sh <空目錄>` 使用商店版設定。Android 生成的專案移除 Ocard 無障礙服務、APK 安裝權限、安裝橋接程式及更新專用 FileProvider。商家使用一般入口，由使用者自行開啟會員卡。
- CI 驗證 Android AAB 的合併資訊清單、套件名稱、版本及目標 SDK，並驗證 iOS 商店版能編譯。一般驗證不提供下載檔。
- Google Play 使用簽署的 AAB。App Store 正式簽署和 App Store Connect 提交流程待 Apple 開發者環境。

## Google Play 送審

1. 在 Play Console 建立 `com.hey966.membership_hub`，註冊 Play App Signing 時沿用 v1.9.0 的 App 簽署金鑰。從 Play Console 核對 App 簽署憑證與上傳憑證。以 Play 安裝的 APK 使用前者。
   - 選「從 Java KeyStore 匯出並上傳金鑰」，下載 Google 的加密公開金鑰（`.pem`）。
   - 在 main 手動執行 **Export Play app signing key**，把 `.pem` 的內容貼進輸入欄（換行可省略）。流程用 `ANDROID_SIGNING_BUNDLE` 執行 PEPK，先核對憑證為 `45f668aa…f0f6bf`，產出只有 Google 能解密的 ZIP，保留 1 天。
   - 下載 `Membership-Hub-Play-signing-key` 成品並解壓，把裡面的 ZIP 上傳到 Play Console，再刪除手機上的檔案。
2. 在 GitHub 設定 `PLAY_APP_SIGNING_SHA256` 及 `PLAY_UPLOAD_CERT_SHA256` 兩個 variables。將上傳金鑰 PKCS#12 設為 `PLAY_UPLOAD_SIGNING_BUNDLE` secret。使用原有簽署設定的 JSON 結構 `keystore`（Base64）、`password` 和 `alias`。
3. 設定公開的 `PRIVACY_POLICY_URL`、`TERMS_OF_SERVICE_URL` 和 `SUPPORT_URL`。核對文件上的營運者資訊及資料使用情形。
   - 頁面原稿在 `backend/public/privacy/`、`terms/`、`support/`，由 Netlify 網站 `membership-hub-feedback` 發布，網址為 `https://membership-hub-feedback.netlify.app/privacy/`、`/terms/`、`/support/`。
   - 先填完所有「【待填：…】」欄位（營運者名稱、聯絡 Email、生效日期、回覆時間），再設定三個 variables。文件檢查遇到「【待填」會失敗。
   - App 新增會傳送資料的功能（帳號、雲端、付費、回報）前，先更新隱私權政策與 Data safety。
4. 在 main 手動執行 Build store releases，勾選 Play 簽署。成功後取得 `Membership-Hub-Play.aab`。先用 Play 測試軌驗證從 v1.9.0 覆蓋安裝與資料保留，再提交正式審核。
   - 公開文件尚未上線時，可同時勾選「internal testing only」，略過第 3 步的文件檢查，取得 `Membership-Hub-Play-internal-testing.aab`。此版 App 內不顯示隱私政策、條款與支援連結，只上傳到 Play「內部測試」，不得推廣到封閉／公開測試或正式版。
   - 內部測試安裝當天照 [內部測試實機檢查清單](internal-testing-checklist.md) 逐項核對。
   - Play 不接受重複的版本代碼。內部測試用掉建置號 25 後，送審版須先在 `pubspec.yaml` 提高建置號（例如 `2.0.0+26`），再不勾選此選項重新建置。
5. 依實際發行功能完成 Data safety（填答草稿見 [play-data-safety.md](play-data-safety.md)）、商店資訊（文案草稿見 [play-store-listing.md](play-store-listing.md)，截圖規劃見 [play-screenshots.md](play-screenshots.md)）、資料處理、內容分級、商店素材及必要測試。付費和雲端功能若之後啟用，需同步更新申報並驗證購買恢復、刪除帳號與資料等流程。

## 官方參考

- [Google Play App Signing](https://support.google.com/googleplay/android-developer/answer/9842756)
- [Google Play 目標 API](https://support.google.com/googleplay/android-developer/answer/11926878)
- [Apple App Store 建置](https://docs.flutter.dev/deployment/ios)
- [Apple 審查規範](https://developer.apple.com/app-store/review/guidelines/)
