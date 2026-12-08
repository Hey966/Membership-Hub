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
4. **限制 API 金鑰**（設定 `FIREBASE_API_KEY` 的同一天做，步驟見下方「API 金鑰限制」）。
5. **App Check**：之後評估。App 不用 Firebase SDK，要接 App Check 需另外以 REST 取得 Play Integrity 權杖，暫不做。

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

## API 金鑰限制

`FIREBASE_API_KEY` 會編進 App，任何人拆開 App 都看得到。這是 Firebase 的正常設計：資料靠登入與安全規則保護，不靠金鑰保密。但仍應限制這把金鑰**只能呼叫我們用到的 API**，避免被拿去用在其他 Google 服務上。

### 用哪一把金鑰

- 用 Firebase 專案設定 →「一般設定」顯示的 **網頁 API 金鑰**（Web API Key）。在 Google Cloud 主控台的名稱通常是「Browser key (auto created by Firebase)」。
- **不要用**註冊 Android App 後自動產生的「Android key (auto created by Firebase)」。它通常限定只有帶著 Android 套件名稱與簽署憑證的請求才能用（Firebase SDK 會自動帶上），但本 App 直接用 REST 呼叫，請求不帶這些資訊，登入會失敗，錯誤是 403 或 `API_KEY_ANDROID_APP_BLOCKED`。
- iOS 也用同一把網頁 API 金鑰。

### 設定步驟（使用者，需要電腦或「電腦版網站」模式）

1. 開 [Google Cloud 主控台 → API 和服務 → 憑證](https://console.cloud.google.com/apis/credentials?project=membership-hub-f2062)，確認上方專案是 `membership-hub-f2062`。
2. 在「API 金鑰」找到值與 Firebase 網頁 API 金鑰相同的那把（點「顯示金鑰」比對，**不要截圖金鑰本身**），點名稱進入編輯。
3. **應用程式限制**：選「無」。
   - 「Android 應用程式」或「iOS 應用程式」限制要靠 SDK 自動帶的標頭，本 App 不帶，選了會讓登入失敗。
   - 「HTTP 參照網址」只適用網頁。
4. **API 限制**：選「限制金鑰」，只勾這三個：
   - **Identity Toolkit API**（Google 登入、刪除帳號）
   - **Token Service API**（更新登入權杖）
   - **Cloud Firestore API**（讀寫雲端備份）
   如果清單是 Firebase 預先勾好的一長串，可以改成只留這三個；之後若加入其他 Firebase 功能再補勾。
5. 按「儲存」，生效可能要幾分鐘。
6. 截圖「API 限制」那一區給 AI 核對；金鑰值不要入鏡。

### 其他安全設定（使用者確認即可）

- **Authentication → 登入方式**：只啟用 Google。Email／密碼、匿名、電話等保持停用。否則任何人都能用這把金鑰建立帳號，雖然安全規則仍只讓帳號讀寫自己的備份，但會多出無用帳號並占用配額。
- **方案維持 Spark（免費）**：沒有綁定付款方式，被濫用時只會達到每日免費額度上限，暫停服務，不會產生帳單。若日後升級 Blaze，要先在 Google Cloud 設定預算警示。
- **用量監看**：Firestore →「用量」分頁可以看每日讀寫次數。內部測試期間一個人用，每天應該只有個位數到數十次；明顯暴增時告訴 AI。

### 驗證

限制設定後，在內部測試版照 [內部測試實機檢查清單](internal-testing-checklist.md) 第 5 節做一次「登入 → 開啟 → 立即備份」。三步都成功，就表示三個 API 都有開到。登入失敗並出現 403 時，先檢查第 3 步是否誤選了 Android 限制，以及第 4 步有沒有漏勾。
