# 套件與安全檢查（2026-12-09）

只檢查、不升級：上架前不建議大改套件。以 main `e201362` 的 `pubspec.yaml` 用 Flutter 3.50.2（stable，2026-12-04）解析出的 109 個 Dart 套件，以及 `backend/` 的 Node 套件為範圍。

## 結論

- **App（Dart 套件）：沒有已知漏洞影響目前版本。**
- **後端 Netlify 函式：沒有第三方套件**，只用 Node 內建模組，沒有套件漏洞的問題。
- **Firestore 規則測試的開發工具有 27 則 npm 公告**。這些工具只在 GitHub Actions 跑規則模擬器測試時使用，不會打包進 App，也不會部署，風險低，不急著處理。
- **建議優先處理：固定建置版本。** repo 沒有提交 `pubspec.lock`，CI 用的又是不固定版本的 Flutter stable。這代表每次建置都可能拿到不同版本的套件與 Flutter，內部測試版與之後的正式送審版不一定相同。詳見最後一節。

## App：Dart 套件

查詢來源：pub.dev 的安全公告 API（`/api/packages/<name>/advisories`），資料來自 GitHub Advisory Database。

| 套件 | 目前版本 | 公告 | 影響範圍 | 結果 |
| --- | --- | --- | --- | --- |
| http | 1.6.0 | GHSA-4rgh-jx4f-qfcq（標頭注入） | 0.13.3 以前 | 不受影響 |
| shared_preferences_android | 2.5.5 | GHSA-3hpf-ff72-j67p | 只有 2.3.3 | 不受影響 |

其餘 104 個套件沒有任何公告。`flutter_localizations`、`flutter_test`、`flutter_web_plugins` 是 Flutter SDK 內建套件，pub.dev 沒有公告頁，跟著 Flutter 版本走。OSV.dev 從 AI 的環境無法連線，沒有用它交叉比對。

### 有新版但未升級（`flutter pub outdated`）

| 套件 | 目前 | 最新 | 說明 |
| --- | --- | --- | --- |
| file_picker | 13.4.1（固定） | 13.6.0 | 小版本，用於還原備份時選檔。上架後再升。 |
| flutter_secure_storage | 10.3.4（固定） | 11.2.0 | **大版本**，存放會員錢包的加密資料。升級前要重跑錢包與 v1.9.0 升級測試，並在實機確認舊資料讀得到。上架後另開 PR。 |
| 其他間接套件 | | | cross_file、qr、vector_math 等，跟著上層套件更新即可。 |

pubspec 裡寫死版本的套件（package_info_plus、flutter_secure_storage、local_auth、cryptography、barcode_widget、file_picker、mobile_scanner、google_sign_in）不會自動變動。用 `^` 範圍的套件（url_launcher、shared_preferences、http、crypto、path_provider）則會在範圍內自動取最新版。

## 後端

- `backend/netlify/functions/`（問題回報、Pro 驗證）：只 import `node:crypto`，沒有 npm 套件。
- `backend/firebase/`（只有 devDependencies）：`firebase-tools` 14.27.0、`firebase` 12.19.0、`@firebase/rules-unit-testing` 5.0.2。`npm audit` 結果為 27 則（1 critical、11 high、15 moderate），幾乎都是 `firebase-tools` 的間接套件，例如 tar、basic-ftp、zod、glob、uuid。
  - 用在哪裡：只在 `firestore-rules.yml` 流程裡啟動本機 Firestore 模擬器，跑 `rules.test.mjs`，資料是測試假資料。不處理使用者資料、不部署，也不開放對外連線。
  - 修法：把 `firebase-tools` 升到 15.x（大版本）。之後可另開 PR 升級，再確認規則測試照樣通過。`npm audit` 建議的「firebase@9.14.0」是降版，不要照做。

## 建議：固定建置版本（上架前）

1. **提交 `pubspec.lock`**：`prepare.sh` 目前只複製 `pubspec.yaml`。改成一併複製 repo 裡的 `pubspec.lock`，並把 `flutter pub get` 改為 `--enforce-lockfile`。這樣每次建置用的套件版本都完全相同，要升級時才更新 lock 檔並重跑測試。
2. **固定 Flutter 版本**：`build.yml` 的 `subosito/flutter-action` 加上 `flutter-version`（例如目前的 3.50.2），不要只寫 `channel: stable`。
3. 做法：AI 可開一個 PR，用目前 CI 通過的版本產生 lock 檔、固定 Flutter 版本，CI 通過後由使用者決定是否合併。

## 其他

- GitHub 的 Dependabot alerts 在這個 repo 沒有開啟。使用者可以到 Settings → Code security 開啟，之後有新公告時 GitHub 會通知。
