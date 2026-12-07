# Membership-Hub
跨平台會員快速搜尋與跳轉系統（自用，不上架）。

Flutter / Dart，共用 Android、iOS 程式碼。第一版為 MVP。

## 功能
- 搜尋名稱、別名、分類及近似拼字；收藏、使用頻率、本機自訂會員。
- Android：開啟已安裝商家 App；iOS：僅採可驗證的 Universal Link / LINE / 網頁入口，尚無商家專屬 iOS scheme。
- 商家資料：assets/merchants.json；手動更新及離線快取。未提供入口的欄位留空，不猜測。
- 不收集帳密，收藏及自訂資料只存在裝置。初期以字母圖示代替正式商標。

## 編譯
GitHub Actions > Build mobile > Run workflow（或推送後自動執行）。
tools/prepare.sh 以 Flutter SDK 建立平台專案，再覆蓋本儲存庫的程式及 Android bridge。
Android 產出 debug APK（可側載，後續更新可能需要相同簽署金鑰）；iOS 產出無簽署 .app ZIP，不能直接安裝。iOS 免費簽署仍待解決。
本地有 Flutter SDK 時：bash tools/prepare.sh /tmp/membership_hub；cd /tmp/membership_hub；flutter analyze；flutter test；flutter build apk --debug。
商家資料來源記錄於 JSON。商家 App 主頁與 LINE 官方帳號不保證直達會員條碼。

## 版本
0.1.0：基礎功能；仍需 CI 及實機驗證。

## v0.2.0 更新
- 開啟 APP 自動查詢 GitHub Releases；設定可手動檢查。使用 build number 防止降版。
- Android 下載 APK、驗證 SHA-256，再交給系統安裝；首次需要允許此 APP 安裝其他應用程式。
- iOS 同步偵測，但無簽署檔案不宣稱可安裝。
- 只有 Android 與 iOS 都編譯成功、Android 有固定私密簽署金鑰，才會發布正式 Release。
- 在 Settings > Secrets and variables > Actions 新增名稱 ANDROID_SIGNING_BUNDLE 的 repository secret，內容為私密簽署 JSON（keystore、password、alias）。保留離線備份，禁止提交金鑰或密碼。設定完成後以 Actions 手動執行 Build mobile。未設定時只產生測試用 APK，不發布。
- v0.1.0 為臨時 debug 簽署，第一次換成固定簽署需先解除安裝，會清除本機資料。之後同一簽署可覆蓋保留資料。

## v0.3.0
- 94 筆商家與平台。合作品牌各自可搜尋，但部分共用同一會員 APP。資料來源附於目錄；Ocard 歷史案例不保證目前仍有效，邀請頁與會員卡不同。
- Android 優先啟動套件，否則用 market:// 跳 Google Play，失敗則 HTTPS。iOS 僅可透過已確認 Universal Link 直接開啟商家 APP，否則跳 App Store；不能任意查詢所有已安裝 APP。
- 目錄每日更新，不需重裝即可同步資料（舊版不支援新商店跳轉欄位）。

## v0.3.1
Ocard 品牌 63 筆。各品牌來源及集團對照見 assets/merchants.json。入會頁不等於會員卡，未確認可公開直達指定已加入會員卡的深層連結；不可透過猜測 scheme 或私有 API 實現。Android 13+ 使用 IntentSender 加強啟動。iOS 維持無簽署編譯。

## v0.3.2
136 筆目錄，Ocard 74 筆。已核對現有 Google Play 套件與 Apple Store 頁面，修正全家 iOS ID，補迪卡儂 APP 及校正部分 LINE ID。商家點擊優先 APP / 商店，再 LINE / 網頁；其他入口保留於詳細資料。Ocard 分類與本機批次匯入可補個人會員，不宣稱自動取得 Ocard 私人名冊。每次啟動刷新目錄，升版清除舊目錄優先權，保留收藏及自訂資料。

## v0.3.3 Ocard Android 實驗
只支援睿亮手機配件、冰塔、雲雀國際。點選品牌 → 手動授權 Ocard 專用無障礙服務 → 返回後再點品牌。若系統禁止側載 APP 啟用無障礙權限，應先確認安裝來源及程式可信度；不可代為開啟權限。導航僅在使用者點選且 Ocard 位於前景時進行，18 秒停止；不儲存或傳輸介面資料。依賴 Ocard 無障礙節點，若其畫面不提供可辨識節點會失敗，需實機驗證。其他品牌維持原 APP 入口。iOS 同步編譯，簽署與安裝暫緩。

## v0.3.4
更新檢查區分原始碼版本與正式 Release。缺少 ANDROID_SIGNING_BUNDLE 時，CI 僅產出測試 APK，不能保證覆蓋；新版會提示未發布的開發版本而非「已是最新」。首次從測試簽署切換至固定簽署需確認本機資料備份。

### 固定簽署啟用驗證
設定 repository secret `ANDROID_SIGNING_BUNDLE` 後重新觸發建置。以 APK 簽署驗證通過及 publish 工作成功為準；未完成之前不得視為可自動更新。首次安裝固定簽署版本前，請保留舊版收藏及自訂資料的備份。

## v0.3.5
修正 Ocard 頂部分頁判斷，區分會員卡與品牌牆，確認會員卡列表後才搜尋或點選。無法從無障礙節點確認分頁時停止而不盲點。仍需實機驗證，不保證 Ocard 自訂元件都提供足夠的節點。

## v0.3.6
移除可能對橫向 pager 執行的通用 ACTION_SCROLL_FORWARD，也不再向上尋找任意可點擊父節點。無障礙手勢僅使用已辨識文字／搜尋節點邊界或會員列表內的垂直路徑；分頁不符即停。可能需重新啟用服務以取得手勢能力。三個測試品牌與 18 秒期限不變，仍待實機驗證。

## v0.3.7
Ocard 測試新增本機流程診斷，不傳輸或儲存畫面內容。若停在探索首頁，查看設定中的 Ocard 跳轉診斷。底部會員卡按鈕限定於獨立導覽範圍，不使用未驗證固定座標。手勢能力未生效時需重新啟用服務。實機仍待驗證。

## v0.3.8
保留 v0.3.7 會員列表導航；品牌匹配增加合併節點與多行文字處理，限定卡片區域的語意點擊及手勢備援。只在確認相同品牌仍位於會員列表時最多再試一次。若仍失敗，請提供設定中的 Ocard 跳轉診斷，不需提供條碼或個人資料。

## v1.0.0
正式功能開放所有 Ocard 品牌及本機匯入會員。目錄包含 141 筆，Ocard 79 筆（含平台入口）。ocardCardNames 儲存精確會員卡名稱和已記錄的集團對照，非任意搜尋關鍵字。實際會員卡名稱、是否已入會及 Ocard 可辨識介面仍須實機驗證。首次權限引導使用非版本化本機完成標記；覆蓋更新保留資料與 Android 一般授權狀態。權限被撤銷或系統限制時，由使用者在權限管理重新開啟，不自行授權。保留原 18 秒導航安全限制與診斷，iOS 同步資料及版本但暫緩簽署和跨 APP 導航。

## v1.1.0
目錄 193 筆，Ocard 88 筆含平台入口。新增官方商店、LINE、Ocard 與集團入口，修正萬家福名稱及 APP。公開來源和全目錄結構查核見 [入口查核](docs/route-audit-2026-12-06.md)，不宣稱實機逐筆驗證。UI 支援入口類別篩選、搜尋相關度優先、名稱/常用排序、列表/網格模式與下拉更新。保留 Ocard 導航與固定簽署。

## v1.1.1 Ocard 入會備援
官方說明：https://blog.ocard.co/life/ocard-app-membership-card/ 。已加入會員維持原有精確卡片導航；未找到時僅在已確認會員列表且未點擊卡片的情況下，嘗試目錄內合法 Ocard HTTPS /W/…?m=invite_page 入口。若無入口或開啟拋出錯誤，改開品牌牆；不點擊邀請或申請入會按鈕。部分會員卡可能被隱藏，故不把搜尋不到當作會員資格證明。Android 系統可能阻止外部 Activity 啟動，實機待驗；詳細頁可手動開官方入會頁。品牌牆未必涵蓋所有可入會品牌，仍可在探索搜尋。新增乾杯、beard papa's 官方邀請連結；70/87 個品牌具符合格式的邀請網址，不代表全部已重新查核或實機成功。

## v1.2.0
權限依建置號重新檢查、問題回報、累積版本紀錄。私人回報後端尚需配置，見 [部署說明](docs/feedback-setup.md)。

## v1.2.1
連接已部署的私人回報後端，首次啟用發布需通過正式 POST 寫入測試。保留原簽署、會員功能及權限設定。詳見 [回報部署與維護](docs/feedback-setup.md)。

## v1.3.0 UI 改版
統一視覺設計與三種持久化主題、首頁統計、常用入口、分類卡片、設定分組及支援頁。小螢幕／放大文字優先列表。保留既有會員、導航、回報與簽署機制。實機顯示仍須驗證。

## v1.4.0 會員錢包
詳見 [安全模型與測試](docs/wallet-security.md)。僅管理使用者自行輸入且商家允許保存的靜態會員碼；不連接付款或 Ocard 帳號。

## v1.4.1
修正會員錢包裝置驗證與 APP 恢復前景的時序問題，保留原有上鎖及安全儲存機制。

## v1.5.0 智慧會員管理
加入本機到期提醒、自訂群組、使用統計及 Android 桌面小工具。詳見 [智慧管理與測試](docs/smart-management.md)。

## v1.6.0 雙語、功能說明與上架準備
設定 → 外觀與顯示可選繁中、English 或跟隨系統；設定及各功能頁提供操作說明。商店候選版與 GitHub 版採獨立編譯設定。詳見 [商店上架準備](docs/store-readiness.md) 及 [隱私與使用條款草案](docs/privacy-terms-draft.md)。尚未送審。

## v1.7.0 Pro
設定 → Membership Hub Pro。GitHub 版可免費開啟預覽。商店候選版提供恢復測試購買。卡片顏色及圖示、標籤與批次操作、使用統計分布、提醒時間和 Android 小工具的第二個快捷皆可在功能說明中查閱。價目均為暫案，目前未開放交易。[開發交接](docs/v1.7.0-handoff.md)
