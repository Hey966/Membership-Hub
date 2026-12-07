# 商家目錄查核｜2026-12-07

範圍：`assets/merchants.json` 全部 193 家。以 `python3 tools/audit_catalog.py` 連線查核 Play 商店、App Store 與 Ocard 入口，另做離線一致性檢查。查核「頁面存在且名稱相符」，不等同登入後會員卡的實機驗證。

## 結果

| 項目 | 數量 | 結果 |
| --- | --- | --- |
| Android 套件（Play 商店頁） | 42 | 全部上架中，App 名稱與開發商相符，最近更新多在 2026 年下半年 |
| iOS App Store 頁 | 42 | 全部存在，名稱相符 |
| Ocard 邀請頁 | 71 | 70 頁正常且品牌名稱相符；1 頁改為 LINE 登入（見下方） |
| 其他商家網頁與 LINE 官方帳號 | 17 | 未查核（查核環境沒有開放這些網站） |

離線檢查：ID 與名稱都不重複；同一個 Android 套件都對應同一個 iOS App；有 Android 套件的都有 iOS 連結。重複的搜尋關鍵字（如「王品」「瓦城集團」「OPENPOINT」「Ocard」）都是集團或共用平台，屬於刻意設計。

## 本次修改

- `ocard-naptea`（再睡5分鐘）、`ocard-ben`（犇 極上／私．犇）：邀請頁正常且名稱相符，補上 `verifiedAt: 2026-12-07`。

## 需要使用者確認

1. **墨賞餐飲集團（`ocard-moshang`）：** 邀請頁 `https://ocard.co/W/maY27m?m=invite_page` 現在會轉到 Ocard 的 LINE 登入流程（`crm-api.ocard.co/Lineauth/...` → `lin.ee`），不再直接顯示品牌頁。入口可能仍可用，只是要先用 LINE 登入。請用手機點一次確認；若無法入會，再改用 Ocard App 入口。
2. **11 家缺少查核紀錄：** 以下項目沒有 `verifiedAt`，部分也沒有 `source`。名稱來自使用者提供的 Ocard 畫面或品牌牆截圖，沒有公開的品牌專屬入口可以自動查核。請在 Ocard App 會員卡分頁確認仍存在：
   - 睿亮手機配件、冰塔・BeingTop 職人雪花冰、井賀鍋物（無 `source`）
   - 開展餐飲集團、TGI FRIDAYS、Texas Roadhouse（共用「開展餐飲集團」會員卡）
   - 悟饕池上飯包
   - THE SHIN 初心、FUN星球親子樂園、東京牛角燒肉集團、Knock Knock Coffee

## 未查核的入口

查核環境只開放 Play 商店、App Store 與 Ocard，下列入口沒有連線檢查：

- LINE 官方帳號（9 個）：真芳碳烤吐司、迪卡儂、詩特莉手工餅乾、開丼燒肉、可不可熟成紅茶、迷客夏、所長茶葉蛋、兩餐韓國年糕火鍋、星巴克
- 商家網頁（8 個）：路易莎咖啡（gotojoin.me）、無印良品、好市多、迪卡儂、全家、麥當勞、星巴克、王品瘋美食

## 注意

App 每次開啟都會從 `main` 下載 `assets/merchants.json`。修改目錄合併到 `main` 後，已安裝的 App 會直接收到新資料，不需要發新版。
