# v1.6.0 商店上架準備

## 編譯分流
- GitHub 版：bash tools/prepare.sh <target> github（預設）。保留現有固定 APK 簽署、權限引導、Ocard 手動發起導航與回報。
- 商店候選版：bash tools/prepare.sh <target> store。生成 storeBuild=true；禁用 GitHub 更新檢查與下載安裝、無障礙自動跳轉；移除 Android REQUEST_INSTALL_PACKAGES、AccessibilityService、服務 XML、APK 專用 FileProvider 與對應原生 handlers。使用商家正常入口、官方入會網頁或商店連結。不可改用其他方法繞過限制。
- CI 商店候選版不傳 FEEDBACK_ENDPOINT，回報按鈕顯示未啟用，待正式隱私政策與處理程序核准後才接通。原 GitHub 版回報維持不變。
- Android 候選 APK 檢查實際 manifest，並編譯 AAB（僅 CI 測試產物，非正式商店簽署）。原正式 GitHub APK 仍使用既有 signing secret，不應把測試 AAB 當正式版。
- iOS 仍僅未簽署 GitHub ZIP，需 Apple Developer 身分、Bundle ID、簽署、實機驗證及 App Store Connect 設定。store profile 可生成 iOS 專案，尚未完成商店候選 iOS CI 或簽署。

## 發布前檢查（尚未全數完成）
- 確認營運者法律身分、正式聯絡方式、隱私政策網址、服務條款、回報保存期限與資料當事人權利請求處理。
- 確認各商家及 Ocard 條款、商標指示性使用、必要書面授權。商店版不宣稱第三方合作。
- Google Play Data safety、內容分級、目標 SDK、權限、封閉測試、商店素材、簽署及正式審核；Apple App Privacy、最低功能、加密出口問卷、簽署與審查。
- 實機檢查繁中/English、文字放大、通知/Widget、錢包鎖定與還原、商店版 Ocard 手動入口、回報停用、更新流程與資料保留。
- 付費仍延後，待營運資格、法規及商店內購驗證完成。沒有正式上架或審核通過的承諾。

## 參考來源（2026-12-07 檢視）
- Google Play Device and Network Abuse: https://support.google.com/googleplay/android-developer/answer/16559646
- AccessibilityService API: https://support.google.com/googleplay/android-developer/answer/10964491
- Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- 台灣個人資料保護法: https://law.moj.gov.tw/LawClass/LawAll.aspx?Pcode=I0050021

## v1.7.0 測試內購
- 測試商品 ID 為 `membership_hub_pro_test`。候選版只查詢並恢復既有測試商品。正式交易入口目前關閉。
- Android 私下部署 `backend/netlify/functions/verify-pro.mjs`，以 Netlify 環境變數 `PLAY_SANDBOX_SERVICE_ACCOUNT` 提供測試用 Play Developer API 服務帳號 JSON。GitHub Actions 的 `PLAY_SANDBOX_VERIFIER` repository variable 是公開的 HTTPS `/api/verify-pro` 位址。既有回報端點與憑證獨立。Play 測試帳號先建立已確認的非消耗性測試交易。候選版驗證商品、測試卡、交易狀態、確認狀態、是否消耗及退款數量。
- iOS 商店候選版以 StoreKit 讀取已驗證的非消耗性 entitlement。測試僅限 sandbox 或 Xcode。iOS 正式簽署仍待環境。
- 實測用案例包括已購買、未購買、待付款、退款、錯誤商店帳號、驗證服務中斷及重開 APP。恢復失敗時可重試，Free 資料可繼續使用。

## v1.8.0 商店模式

- `store` 為待送審的編譯模式。它不含下載 APK 更新、Ocard 無障礙導航或測試內購原生元件。正式 UI 隱藏測試購買及停用的問題回報入口。App 內說明採正式使用流程。
- `store-test` 供開發者驗證測試購買，可使用 `bash tools/prepare.sh <target> store-test` 建置。Android 驗證端點只供測試。此模式不得送審。
- Android CI 檢查合併後 manifest。正式商店候選 APK 不含廣泛套件查詢、外部 APK 安裝、無障礙、圖片媒體總覽權限或測試內購權限。圖片由使用者以文件選擇器挑選。
- 從 App 開啟商店公開政策及支援頁時，使用 `PRIVACY_POLICY_URL` 和 `SUPPORT_URL` 兩項編譯設定。未配置時不呈現空連結。正式送件前仍需確認營運者資訊、可公開存取的政策與支援網頁，並在兩個商店後台填寫資料申報。維護者需核對目錄供應、問題回報與 SDK 的資料實務，保持申報與實際行為一致。
- [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) 與 [Google Play User Data](https://support.google.com/googleplay/android-developer/answer/10144311)。

## Android 更新與測試版

- GitHub 正式版使用 `com.hey966.membership_hub`。CI 檢查固定簽署憑證、套件 ID 與建置號。預覽版每次 Actions 執行使用獨立 ID 與儲存空間。
- 若要讓 Google Play 覆蓋更新現有 GitHub 正式版，首次設定 Play App Signing 時須確認使用相同的 App 簽署金鑰，並以較高建置號驗證更新。上傳金鑰與 App 簽署金鑰是不同用途。
- iOS 送出第一個 App Store Connect 建置前確認 Bundle ID。日後以同一商店記錄更新，並以實機驗證資料保留。
- [Android 更新條件](https://developer.android.com/google/play/app-updates) 與 [Apple Bundle ID](https://developer.apple.com/documentation/xcode/changing-the-bundle-identifier)。
