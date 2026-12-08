# Firebase 設定（雲端備份第 1 階段）

專案：`membership-hub-f2062`（顯示名稱 Membership Hub，Spark 免費方案）。2026-12-08 由使用者建立。

## 已完成（使用者，12-08）

- 建立專案，不啟用 Google Analytics。
- Authentication：Google 登入已啟用，公開名稱「Membership Hub」，支援信箱為營運者 Email。Apple 登入等 iOS 上架再開。
- Firestore：`(default)` 資料庫，正式版模式（預設全部拒絕）。位置 `asia-east1`（臺灣），已截圖確認。
- 20:33 在主控台發布 `firestore.rules`；「整合」頁確認沒有開 Google Analytics。

## 架構

- App 不使用 Firebase SDK，直接呼叫 REST API（`lib/cloud_firebase.dart`）：
  - 登入：`google_sign_in` 取得 Google ID token → Identity Toolkit `accounts:signInWithIdp` 換成 Firebase 工作階段；refresh token 存安全儲存區，ID token 只放記憶體。
  - 資料：Firestore REST `batchGet` 一次讀取、`commit` 一次原子寫入，以中繼資料的 `updateTime` 當前置條件，兩台裝置不會同時成功。
  - 原因：Firestore iOS SDK 需要編譯大型原生套件並提高最低 iOS 版本；REST 只需 HTTP，所有請求都能在測試中模擬。
- 資料位置：`backups/{uid}`（版本號、區塊數、大小、裝置名稱、伺服器時間）與 `backups/{uid}/chunks/{0..4}`（密文，每塊最多 900000 位元組，低於 Firestore 1 MiB 文件上限）。內容在裝置上加密（見 [cloud-sync-design.md](cloud-sync-design.md)）。
- 安全規則：[`backend/firebase/firestore.rules`](../backend/firebase/firestore.rules)。只有本人能讀寫自己的備份；版本號只能加 1（新建時為正整數）；區塊必須帶同一次寫入的版本號；限制欄位、型別、大小與伺服器時間；其他路徑全部關閉。
- 規則測試：`backend/firebase/rules.test.mjs`，用 Firestore 模擬器跑（`npm ci && npm test`），CI 工作流程 Firestore rules 在相關檔案變更時執行。

## 使用者待辦

1. **發布安全規則【12-08 已完成】：** Firebase 控制台 → Firestore → 規則，把 `backend/firebase/firestore.rules` 全文貼上取代原內容 → 發布。只有在規則檔有變更並合併後才需要重貼。
2. **新增 Android 應用程式**（之後由 AI 帶著做）：套件名稱 `com.hey966.membership_hub`，加入 Play App Signing 憑證的 SHA-1；取得 Web API 金鑰與 Google 登入用的 Web 用戶端 ID，設為 GitHub variables `FIREBASE_API_KEY`、`GOOGLE_SERVER_CLIENT_ID`（兩者都是公開識別碼，不是 secret，但仍不要貼進聊天）。
3. **新增 iOS 應用程式**（iOS 上架前，之後由 AI 帶著做）：Firebase 專案設定 → 新增應用程式 → iOS，Bundle ID 填 `com.hey966.membershipHub`（注意大小寫，與 Android 套件名稱不同）。完成後在 Google Cloud 主控台的「API 和服務 → 憑證」會出現「iOS client (auto created by Google Service)」，複製它的用戶端 ID（格式 `數字-英數.apps.googleusercontent.com`），設為 GitHub variable `GOOGLE_IOS_CLIENT_ID`。不需要下載或提交 `GoogleService-Info.plist`（App 不用 Firebase SDK）。
4. **App Check**：之後評估，避免他人冒用 API 金鑰濫用配額。

## 建置參數

`CloudConfig.fromEnvironment`：`FIREBASE_PROJECT_ID`（預設 `membership-hub-f2062`）、`FIREBASE_API_KEY`、`GOOGLE_SERVER_CLIENT_ID`。後兩者未設定時雲端備份不可用。

iOS 另需 `GOOGLE_IOS_CLIENT_ID`，而且要**同時**用在兩個地方：

- 執行 `tools/prepare.sh` 時設成環境變數：腳本檢查格式後，把 `GIDClientID` 與反轉後的網址配置 `com.googleusercontent.apps.<數字-英數>` 寫進 `ios/Runner/Info.plist`。格式不對時建置直接失敗；沒設定時 Info.plist 不變。
- `flutter build ios` 時以 `--dart-define=GOOGLE_IOS_CLIENT_ID=...` 傳入：`CloudConfig.configuredFor(ios:true)` 要求格式正確才在 iOS 顯示雲端備份，`google_sign_in` 初始化時也用這個值。

少了任一處，iOS 的 Google 登入會讓 App 閃退，所以 iOS 缺這個值時一律隱藏雲端備份。Android 不需要。

### GitHub Actions

`build.yml` 從 repository variables 讀取 `FIREBASE_API_KEY`、`GOOGLE_SERVER_CLIENT_ID`、`GOOGLE_IOS_CLIENT_ID`（Settings → Secrets and variables → Actions → **Variables** 分頁，不是 Secrets），傳給 `prepare.sh` 與 `--dart-define`。建置前 `tools/check_cloud_config.sh` 會先檢查：

- 三個都沒設定：通過，雲端備份不可用。
- 只設了 API 金鑰或 Web 用戶端 ID 其中一個、格式不對（API 金鑰應為 `AIza` 開頭 39 字元；用戶端 ID 為 `數字-英數.apps.googleusercontent.com`），或 iOS 用戶端 ID 誤填成 Web 用戶端 ID：建置失敗，記錄只顯示變數名稱。
- 沒有 `GOOGLE_IOS_CLIENT_ID`：Android 可用，iOS 隱藏雲端備份。

目前所有建置都是商店版，`cloudBackupReleased` 為 false，一般建置設定好變數後仍看不到雲端備份。

**內部測試版會顯示：** 在 `main` 手動執行 Build store releases，同時勾選 Play 簽署與「internal testing only」時，Android 建置會帶 `--dart-define=CLOUD_BACKUP_PREVIEW=true`（記錄會出現警告），設定頁顯示雲端備份，頁面上方標示「測試中的功能」。這個 AAB 只能上傳到 Play 內部測試軌，不可推廣到審查或正式版；正式送審要不勾「internal testing only」重新建置，因為同一個建置號只能上傳一次，Play 也會擋下重複的版本。iOS 建置不會開啟。
