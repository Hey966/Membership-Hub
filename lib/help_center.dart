import 'package:flutter/material.dart';
import 'hub_ui.dart';
import 'hub_language.dart';
import 'build_profile.dart';

String bi(String zh,String en)=>english?en:zh;

class HelpTopic {
  final String id,zh,en,zhBody,enBody;
  final IconData icon;
  const HelpTopic(this.id,this.zh,this.en,this.zhBody,this.enBody,this.icon);
  String get title=>bi(zh,en);
  String get body=>bi(zhBody,enBody);
}
const helpTopics=<HelpTopic>[
  HelpTopic('pro','Pro 進階功能','Pro features',
    '設定 → Membership Hub Pro。GitHub 版可開啟免費預覽。商店候選版可按恢復購買，以原商店帳號檢查測試資格。解鎖錢包後，編輯卡片可設定顏色和圖示。使用統計可切換官方分類及自訂群組。編輯提醒可選擇通知時間。在 Pro 設定可更換 Android 小工具第二個快捷。目前未開放交易。',
    'Settings → Membership Hub Pro. The GitHub edition offers a free preview. In store candidates, tap Restore purchases to check test entitlements for your store account. After unlocking the wallet, edit a card to change its color and icon. In statistics, switch between categories and custom groups. Edit reminders to select a notification time. In Pro settings, choose the second Android widget shortcut. Checkout is disabled.',Icons.tune),
  HelpTopic('pro-tags','標籤與批次管理','Tags and batch management',
    '設定 → Membership Hub Pro → 標籤與批次管理。選取商家，再套用收藏、取消收藏、加入或移除標籤。每個入口最多 12 個標籤。首頁同時選多個標籤時，只顯示全部符合的入口。',
    'Settings → Membership Hub Pro → Tags and batch management. Select merchants and apply favorites, unfavorite, add tag, or remove tag. Each entry supports up to 12 tags. Selecting multiple tags on Home only shows entries with all selected tags.',Icons.label_outline),
  HelpTopic('search','搜尋與會員入口','Search and membership entries',
    '1. 在首頁輸入商家名稱或簡稱。\n2. 選擇類別或 APP、Ocard、LINE、網頁。\n3. 點擊商家開啟入口，或點右側更多查看其他入口。\n若未安裝商家 APP，可能前往下載頁。會員資格由商家管理。',
    '1. Search by merchant name or alias.\n2. Choose a category or entry type.\n3. Tap an entry to open it, or use More for alternatives.\nIf the merchant app is missing, its store page may open. Membership is managed by the merchant.',Icons.search),
  HelpTopic('favorites','收藏、排序與顯示','Favorites, sorting and layout',
    '點擊星號加入或取消收藏。底部收藏頁可查看已收藏入口。使用排序及列表／網格切換調整顯示。常用區依本機紀錄排列。',
    'Tap the star to add or remove a favorite. Open Favorites in the navigation bar. Use sorting and list/grid controls. Frequently used entries are based on local records.',Icons.star_outline),
  HelpTopic('ocard','Ocard 會員與入會','Ocard membership and enrollment',
    'GitHub Android 版可選擇授權無障礙服務，協助開啟指定會員卡；找不到時可能轉往官方入會入口。商店版與 iOS 使用一般入口，須手動選擇會員卡。批次加入只需輸入品牌名稱，不需帳密或條碼。入會由你確認。',
    'The GitHub Android edition can optionally use accessibility to locate a selected card; if not found, it may open an official enrollment entry. Store editions and iOS use regular entries and require manual card selection. Import brand names only, never credentials or codes. You confirm enrollment.',Icons.credit_card),
  HelpTopic('custom','自訂商家與群組','Custom merchants and groups',
    '設定 → 新增自訂會員，輸入名稱、分類與至少一個合法入口。要調整群組，開啟商家詳情 → 設定自訂群組。原有商家分類及入口不會被改變。可在分類篩選中選擇自訂群組。',
    'Settings → Add custom membership: enter a name, category and at least one valid entry. Open merchant details → Set custom group to assign a group. Original categories and routes remain unchanged. Choose custom groups in the category filter.',Icons.folder_outlined),
  HelpTopic('wallet','會員錢包與條碼','Member wallet and barcodes',
    '首頁 → 會員錢包 → 解鎖。使用裝置指紋、臉部辨識或螢幕鎖。點新增會員卡，手動輸入名稱、正確條碼格式及完整內容。只保存合法持有、商家允許重用的靜態碼。結帳時開啟卡片供店員掃描；實際支援以商家規則為準。付款碼、動態驗證碼與登入憑證不可保存。',
    'Home → Member wallet → Unlock using device biometrics or screen lock. Add a card with its name, correct barcode type and full value. Store only lawfully held static codes that the merchant permits you to reuse. Display the code for checkout; acceptance depends on the merchant. Never store payment codes, dynamic verification codes or login credentials.',Icons.wallet),
  HelpTopic('wallet-scan','掃描及辨識會員條碼','Scan and import member barcodes',
    '解鎖會員錢包後選相機掃碼或辨識圖片。選用圖片時，返回後需要再次解鎖。請一次辨識一個靜態會員碼。核對條碼、填寫名稱並確認合法持有後才能儲存。如出現重複條碼提示，可取消或自行確認。圖檔與條碼在裝置上處理。',
    'Unlock the wallet, then choose Scan with camera or Scan image. Unlock again after selecting an image. Scan one static membership code at a time. Review the code, name the card, and confirm you may store it. You can cancel or continue after a duplicate warning. Images and codes are processed on the device.',Icons.qr_code_scanner),
  HelpTopic('backup','安全鎖、備份與還原','Security, backup and restore',
    '離開前景會重新上鎖。若指紋驗證後仍鎖定，返回錢包再試，確認已設定手機螢幕鎖。不要清除 APP 資料。加密備份需輸入至少 12 字元密碼，另存 JSON。還原會取代整個錢包，需原密碼及確認；不含收藏與其他設定。遺失密碼無法找回。',
    'Leaving the foreground locks the wallet. If it remains locked after authentication, return and try again; check the device screen lock. Do not clear app data. Encrypted backup requires a password of at least 12 characters and saves a JSON file. Restore replaces the entire wallet after password verification and confirmation; it excludes favorites and other settings. Lost passwords cannot be recovered.',Icons.enhanced_encryption),
  HelpTopic('reminders','到期提醒與通知','Expiry reminders and notifications',
    '首頁 → 到期提醒 → 新增提醒，手動輸入名稱及到期日，選擇提前天數。開啟通知並同步排程。預設提醒時間為當地上午 9 點；Android 非精確通知可能受省電及強制停止影響。已到期項目仍可在清單查看。',
    'Home → Expiry reminders → Add reminder. Enter a name, expiry date and lead time manually. Enable notifications and sync. Reminders target 9 AM local time; Android inexact delivery can be affected by battery restrictions or force-stop. Expired entries remain in the list.',Icons.event_available),
  HelpTopic('usage','使用統計','Usage statistics',
    '首頁或設定 → 使用統計。可查看本機入口開啟次數及前十名。次數可能包含下載頁或 Ocard 導航請求，不代表付款、消費、會員點數或成功掃描。',
    'Open Usage statistics from Home or Settings. See locally recorded launches and the top ten entries. Counts may include store pages and Ocard navigation requests; they are not purchases, payments, points or successful scans.',Icons.bar_chart),
  HelpTopic('widget','Android 桌面小工具','Android home screen widget',
    '長按 Android 主畫面 → 小工具 → Membership Hub。放置後可快速開啟會員錢包或到期提醒。錢包仍需裝置驗證；不在桌面顯示會員條碼。iOS 目前沒有 WidgetKit 小工具。',
    'Long-press the Android home screen → Widgets → Membership Hub. Use it to open the wallet or reminders. Wallet authentication is still required; no member codes appear on the widget. iOS WidgetKit is not available yet.',Icons.widgets_outlined),
  HelpTopic('permissions','權限設定及常見問題','Permissions and troubleshooting',
    'GitHub Android 版：設定 → 權限管理。若跳至三星協助工具首頁，選擇已安裝的應用程式，再開啟 Membership Hub — Ocard。權限均為選用。若系統不允許開啟，使用一般會員入口，不繞過系統限制。通知與生物辨識另由系統管理。',
    'GitHub Android: Settings → Manage permissions. On Samsung, open Installed apps in Accessibility, then Membership Hub — Ocard. Permissions are optional. If Android blocks access, use regular membership entries instead of bypassing system protections. Notifications and biometrics are managed separately.',Icons.security),
  HelpTopic('updates','版本更新與紀錄','Updates and version history',
    'GitHub 版在設定檢查更新；Android 下載驗證後由系統確認安裝。相同簽署的覆蓋更新可保留本機資料。商店版由商店更新。iOS GitHub 產物未簽署，不能直接安裝。右上角歷史圖示可查看修正內容。',
    'GitHub editions check updates in Settings. Android verifies the APK and asks for installation confirmation. In-place updates with the same signing key preserve local data. Store editions update through their store. GitHub iOS builds are unsigned. Use Version history to review changes.',Icons.history),
  HelpTopic('feedback','問題回報與隱私','Feedback and privacy',
    '右上角回報按鈕 → 選類型、描述問題、同意傳送並送出。成功時取得回報編號。不要填寫帳密、電話、會員條碼或其他個資。內容經 Netlify 傳至私人 GitHub Issues；維護者可閱讀。可在設定查看隱私告知。',
    'Tap Feedback, choose a category, describe the problem, consent and submit. Successful delivery returns a report number. Never include credentials, phone numbers, member codes or personal data. Netlify forwards reports to private GitHub Issues accessible to maintainers. Read the privacy notice in Settings.',Icons.feedback_outlined),
  HelpTopic('appearance','介面語言與主題','Language and theme',
    '設定 → 外觀與顯示，選擇繁體中文、English 或跟隨系統，再選擇淺色或深色。偏好保存在本機。商家名稱、你輸入的內容、歷史修正原文與外部 APP 保留原語言；系統驗證視窗依裝置設定。',
    'Settings → Appearance: choose Traditional Chinese, English or System, plus light or dark theme. Preferences stay on this device. Merchant names, your input, original release notes and external apps retain their original language. OS authentication dialogs follow device settings.',Icons.translate)
];

class HelpCenter extends StatefulWidget {
  final String? initialTopic;
  const HelpCenter({super.key,this.initialTopic});
  @override State<HelpCenter> createState()=>_HelpCenterState();
}
class _HelpCenterState extends State<HelpCenter>{
  String query='';
  @override Widget build(BuildContext context){
    final value=query.trim().toLowerCase();
    final topics=helpTopics.where((topic)=>value.isEmpty||[topic.title,topic.body,topic.zh,topic.en].any((s)=>s.toLowerCase().contains(value))).toList();
    return Scaffold(appBar:AppBar(title:Text(t('功能說明'))),body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
      HubHero(title:t('功能說明'),subtitle:bi('依功能查看操作步驟、安全限制與常見問題。','Find step-by-step instructions, limitations and troubleshooting.'),icon:Icons.help_outline),
      const SizedBox(height:12),
      TextField(onChanged:(v)=>setState(()=>query=v),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:bi('搜尋功能說明','Search help'))),
      const SizedBox(height:12),
      if(topics.isEmpty)HubPanel(child:Text(bi('找不到相關功能。','No matching help topics.'))),
      for(final topic in topics)Padding(key:ValueKey(topic.id),padding:const EdgeInsets.only(bottom:8),child:Card(child:ExpansionTile(
        initiallyExpanded:topic.id==widget.initialTopic,leading:Icon(topic.icon),title:Text(topic.title),
        children:[Padding(padding:const EdgeInsets.fromLTRB(16,0,16,16),child:Align(alignment:Alignment.centerLeft,child:Text(topic.id=='feedback'&&storeBuild?bi('商店候選版尚未啟用問題回報，待正式隱私告知及處理流程確認。','Feedback is disabled in the store candidate until the formal privacy notice and procedures are confirmed.'):topic.body,style:const TextStyle(height:1.55))))],
      )))
    ])));
  }
}
Widget helpAction(BuildContext context,String topic)=>IconButton(
  tooltip:t('功能說明'),icon:const Icon(Icons.help_outline),
  onPressed:()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>HelpCenter(initialTopic:topic)))
);

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(t('隱私與服務條款'))),body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
    HubHero(title:bi('隱私告知與使用說明','Privacy notice and usage terms'),subtitle:bi('測試階段文件 · 尚待正式營運審查','Pre-release draft · operator review required'),icon:Icons.privacy_tip_outlined),
    const SizedBox(height:12),
    HubSection(bi('本機資料','Local data')),
    HubPanel(child:Text(bi('收藏、自訂入口、群組、使用統計、提醒及語言設定保存在本機。會員錢包使用裝置安全儲存；備份由你選擇位置並以密碼加密。不需建立 Membership Hub 帳號。移除 APP 可能造成資料遺失；先備份。','Favorites, custom entries, groups, usage, reminders and language preferences stay on-device. The wallet uses secure storage; you choose the location of password-encrypted backups. No Membership Hub account is required. Uninstalling may cause data loss; back up first.'))),
    HubSection(bi('網路連線與回報','Network and feedback')),
    HubPanel(child:Text(bi('APP 連線取得商家目錄，GitHub 版查詢發布資訊。使用者同意後，回報文字、類型、商家、APP 版本及平台經 Netlify 傳至私人 GitHub Issues 供維護。服務商可能保留 IP 等連線及安全紀錄；請勿傳送個資。外部商家服務依其自身條款處理資料。','The app fetches merchant catalogs; GitHub editions check releases. With consent, report text, category, merchant, version and platform are sent via Netlify to private GitHub Issues for maintenance. Service providers may retain IP and security logs. Do not submit personal data. External merchants process data under their own terms.'))),
    HubSection(bi('使用限制','Usage limitations')),
    HubPanel(child:Text(bi('Membership Hub 是獨立的會員入口管理工具，非商家、LINE 或 Ocard 官方產品，不代表授權或合作。只保存自己合法持有且允許重用的靜態會員碼。不得冒用身分、繞過驗證或存放付款碼。商家可能變更入口、條款及條碼接受規則；通知也可能受系統限制。','Membership Hub is an independent entry manager, not an official merchant, LINE or Ocard product, and does not imply partnership. Store only lawfully held, permitted reusable static member codes. Do not impersonate others, bypass verification or store payment codes. Merchants may change entries, terms and code acceptance; OS restrictions may delay notifications.'))),
    HubSection(bi('正式發布前待補','Before public store release')),
    HubPanel(child:Text(bi('正式營運者名稱、聯絡方式、回報資料保存期限、刪除與當事人權利流程及第三方授權仍須確認。此頁不是已完成審查的正式法律文件。','Operator identity, contact details, feedback retention, deletion and data-rights procedures, and third-party permissions still need confirmation. This is not a finalized legal document.'))),
    if(storeBuild)Padding(padding:const EdgeInsets.only(top:12),child:Text(bi('商店版採一般會員入口及商店更新，不包含無障礙自動跳轉或 APK 安裝。','Store editions use regular entries and store updates, without accessibility automation or APK installation.')))
  ])));
}
