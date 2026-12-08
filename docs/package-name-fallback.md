# 套件名稱「已有人使用」的排查與備案

2026-12-09 整理。對應交接檔「下一步」第 1 項的套件名稱阻塞：12-08 21:26 在 Play Console「建立應用程式」輸入 `com.hey966.membership_hub`，顯示「此套件名稱已有人使用」。當時 Play 身分驗證還在審核中，Hey966 Lab 帳戶內沒有任何 App。

**原則：盡量保住 `com.hey966.membership_hub`。** 手機上的 v1.9.0 是從 GitHub 下載安裝的 APK。只有在 Play 版的套件名稱相同、簽署憑證也相同（SHA-256 `45f668aa…f0f6bf`）時，Play 才能直接把它更新到 v2.0.0，資料也會保留。換名稱是最後手段，必須由使用者決定。

## 可能原因（依可能性排列）

Google 自 2026 年起推行「Android 開發者驗證」：每個套件名稱都要登記在某個開發者帳戶下，Play 上的 App 須在 2026-09-30 前完成登記。這會影響建立 App 時的名稱檢查。

1. **身分驗證還沒通過。** Play 的說明指出，要先完成身分驗證，才能登記套件名稱。驗證完成前做的名稱檢查，可能不是最終結果。這也是交接檔決定「驗證通過後再試一次」的原因。
2. **這個名稱已在 Android 上出現過，需要證明擁有權。** 從 v0.3.4 到 v1.9.0 都以 APK 在 GitHub 發布並有人安裝，所以對 Google 來說這不是新名稱。
   - Android 開發者文件的說法：「If you have been using the name outside of Google Play, you can still use it on Google Play.」
   - 登記既有名稱時，可能需要證明你持有簽署私鑰（「may include proving ownership of the private signing keys」）。
   - 依目前看到的資料，證明方式是上傳一個用同一把金鑰簽署的 APK，由系統比對簽章。安裝量過半的那把金鑰有優先權。v1.9.0 的金鑰就是這個名稱唯一用過的金鑰。
3. **使用者另一個 Google 帳號建過。** 例如另一個 Play Console 帳戶，或 Android Developer Console（給不在 Play 上架的開發者使用）曾登記這個名稱。
4. **其他開發者先登記了這個名稱**（可能性低）。這時要向 Google 提出使用要求，並附上簽署證明。
5. 刪除過的 App 若曾經有安裝，名稱會永久鎖住。本帳戶沒有建過 App，**不適用**。

查不到的部分：support.google.com 的說明頁從 AI 的環境無法開啟。上面第 2、4 點的實際上傳畫面與選單位置，以 Play Console 當下顯示為準。

## 驗證通過後的檢查步驟

1. 【使用者】打開 Play Console 首頁，看有沒有「Android 開發者驗證」或「套件名稱」相關的提示或待辦。再到「設定 → 開發人員帳戶」確認身分驗證已完成。有任何提示就截圖給 AI。
2. 【使用者】重新「建立應用程式」，輸入 `com.hey966.membership_hub`。
   - 成功：照交接檔第 2 步繼續（Play App Signing 選「從 Java KeyStore 匯出並上傳金鑰」）。
   - 仍顯示已有人使用：截圖，接著做第 3 步。
3. 【使用者】到「套件名稱」或「Android 開發者驗證」區域，找「登記既有套件名稱」或「證明擁有權」之類的選項。
   - 如果要求上傳 APK：上傳 [v1.9.0 Release](https://github.com/Hey966/Membership-Hub/releases/tag/v1.9.0) 裡的 `Membership-Hub.apk`。它是用原始金鑰簽署的正式版，可以證明你持有私鑰，不必另外建置，也不必動用 keystore。這只是交給 Google 驗證，不算恢復 GitHub APK 發行。
   - 如果要求填憑證指紋：填 v1.9.0 的 App 簽署憑證 SHA-256（`45f668aa…f0f6bf`，完整值見 repository variable 或 v1.9.0 發布流程的驗證紀錄）。
   - 如果畫面要求的檔案有特殊內容（例如 Google 指定要放進 App 的驗證碼），截圖給 AI。AI 可以照要求開分支，從 main 建置用同一把金鑰簽署的版本，簽署仍由 GitHub Actions 用既有 secret 完成。
4. 【使用者】確認自己其他的 Google 帳號，以及 Android Developer Console，有沒有登記過這個名稱。有的話，可以從那個帳戶移轉到 Hey966 Lab，或在那邊放棄登記後再試。
5. 【使用者】以上都不行時，聯絡 Play 開發者支援，說明這個名稱自 v0.3.4 起以 APK 發行、從未上過 Play，並附上 v1.9.0 APK 與憑證指紋，請求登記。

## 最後退路：改用新的套件名稱

只有在 Google 明確拒絕、而且使用者決定換名時才做。影響如下：

- **舊版無法從 Play 更新。** 已安裝 v1.9.0 的手機會變成兩個不同的 App。使用者要在舊版「設定 → 會員錢包／備份」匯出完整加密備份，在新版匯入，再移除舊版。這個匯出匯入功能已有，也有 v1.9.0 升級測試。
- **新名稱只能用一次。** 建議 `com.hey966.membershiphub`（不含底線）。一旦在 Play 建立就永久占用，選定前要再確認。
- **要修改的地方：**
  - `tools/prepare.sh`：`flutter create` 的 `--project-name` 或 `applicationId`，以及 Kotlin 檔案路徑。
  - `platform/android/*.kt`：`package` 宣告；`HubSmart.kt` 的鬧鐘 action 字串。
  - `tools/check_store_manifest.py`：預期的套件名稱。
  - `backend/netlify/functions/verify-pro.mjs`、`backend/test-pro.mjs`：Pro 驗證用的套件名稱（目前商店版隱藏 Pro）。
  - 隱私權政策（`backend/public/privacy/`）寫的套件名稱、`docs/` 裡的說明、Data safety 與商店資訊。
  - Firebase 的 Android App 註冊用新名稱，`GOOGLE_SERVER_CLIENT_ID` 不受影響。
- **不受影響的部分：**
  - iOS 的 Bundle ID（`com.hey966.membershipHub`）。
  - Dart 套件名 `membership_hub` 與 method channel 名稱（只在 App 內部使用）。
  - 簽署金鑰：新名稱可以沿用同一把上傳金鑰，但 Play App Signing 會是新的設定。

## 資料來源

- [Register on Google Play Console（Android 開發者驗證）](https://developer.android.com/developer-verification/guides/google-play-console)
- [Android developer verification](https://developer.android.com/developer-verification/guides)
- Play 說明中心 16761053、16984799、16483176（刪除 App 與套件名稱重複使用），AI 環境無法直接開啟，內容取自搜尋摘要。
