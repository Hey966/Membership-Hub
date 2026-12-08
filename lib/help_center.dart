import 'package:flutter/material.dart';
import 'hub_ui.dart';
import 'hub_language.dart';
import 'build_profile.dart';
import 'cloud_page.dart' show cloudBackupVisible;
import 'store_links.dart';
import 'package:url_launcher/url_launcher.dart';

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
    '具備 Pro 資格後，可在錢包編輯卡片顏色與圖示。可使用多標籤、批次管理、分類統計及自訂提醒時間。Android 小工具可調整第二個快捷。',
    'With Pro access, edit card colors and icons in the wallet. Use tags, batch management, usage breakdowns and custom reminder times. On Android, the second widget shortcut can be customized.',Icons.tune),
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
    '開啟 Ocard 後，請在會員卡分頁選擇對應品牌。未加入的品牌可從商家詳情查看官方入會入口。批次加入只需輸入品牌名稱。',
    'Open Ocard, then choose the brand from the membership cards tab. Merchant details can show official enrollment links. Batch import only needs brand names.',Icons.credit_card),
  HelpTopic('custom','自訂商家與群組','Custom merchants and groups',
    '設定 → 新增自訂會員，輸入名稱、分類與至少一個合法入口。要調整群組，開啟商家詳情 → 設定自訂群組。原有商家分類及入口不會被改變。可在分類篩選中選擇自訂群組。',
    'Settings → Add custom membership: enter a name, category and at least one valid entry. Open merchant details → Set custom group to assign a group. Original categories and routes remain unchanged. Choose custom groups in the category filter.',Icons.folder_outlined),
  HelpTopic('wallet','會員錢包與條碼','Member wallet and barcodes',
    '首頁 → 會員錢包 → 解鎖。使用裝置指紋、臉部辨識或螢幕鎖。點新增會員卡，手動輸入名稱、正確條碼格式及完整內容。只保存合法持有、商家允許重用的靜態碼。結帳時開啟卡片供店員掃描；實際支援以商家規則為準。付款碼、動態驗證碼與登入憑證不可保存。',
    'Home → Member wallet → Unlock using device biometrics or screen lock. Add a card with its name, correct barcode type and full value. Store only lawfully held static codes that the merchant permits you to reuse. Display the code for checkout; acceptance depends on the merchant. Never store payment codes, dynamic verification codes or login credentials.',Icons.wallet),
  HelpTopic('entry-tools','自訂排序與入口檢查','Custom order and public link checks',
    '在排序選單選編輯自訂排序，拖曳入口並儲存。搜尋仍以相符程度優先。在目錄商家詳情選檢查公開入口，可以查看連結的回應。新增自訂商家時會提示同名入口。',
    'Use Edit custom order in the sort menu, drag entries and save. Search still prioritizes relevance. In catalog merchant details, check whether its public links respond. Adding a custom merchant warns if that name already exists.',Icons.sort),
  HelpTopic('app-backup','完整資料備份與還原','Full data backup and restore',
    '在會員錢包解鎖後可匯出完整加密備份。密碼至少 12 字元。檔案包括會員卡、收藏、自訂入口、使用紀錄、提醒、群組、標籤、排序、外觀與語言。還原會替換原有本機資料。購買資格仍由商店帳號管理。既有的錢包備份可用原本的錢包還原按鈕開啟。',
    'Unlock the wallet to export a full encrypted backup with a password of at least 12 characters. It includes cards, favorites, custom entries, usage, reminders, groups, tags, sorting, appearance and language. Restore replaces the current local data. Store accounts manage purchase entitlements. Use the original wallet restore option for older wallet-only backups.',Icons.archive_outlined),
  HelpTopic('wallet-scan','掃描及辨識會員條碼','Scan and import member barcodes',
    '解鎖會員錢包後選相機掃碼或辨識圖片。選用圖片時，返回後需要再次解鎖。請一次辨識一個靜態會員碼。核對條碼、填寫名稱並確認合法持有後才能儲存。如出現重複條碼提示，可取消或自行確認。圖檔與條碼在裝置上處理。',
    'Unlock the wallet, then choose Scan with camera or Scan image. Unlock again after selecting an image. Scan one static membership code at a time. Review the code, name the card, and confirm you may store it. You can cancel or continue after a duplicate warning. Images and codes are processed on the device.',Icons.qr_code_scanner),
  HelpTopic('cloud-backup','雲端備份與換手機','Cloud backup and new phones',
    '開啟：設定 → 雲端備份，用 Google 帳號登入，設定至少 12 字元的同步密碼並通過裝置驗證。開啟後會顯示一組 28 字元的復原碼，只顯示這一次，請抄下或存放在安全的地方。'
    '\n\n備份：按「立即備份」上傳，內容與完整資料備份相同，在手機上用同步密碼加密後才上傳，我們無法讀取。每個帳號保存一份，新的備份會取代舊的。雲端只看得到版本、大小、裝置類型與更新時間。'
    '\n\n換手機：在新手機登入同一個 Google 帳號，選「從雲端還原」，輸入同步密碼或復原碼，確認摘要後套用；新手機原有的資料會被取代。用復原碼還原後，建議設定新的同步密碼。'
    '\n\n兩台手機：另一台上傳過較新的備份時，會詢問要先還原，或用這台的資料覆蓋雲端。'
    '\n\n忘記同步密碼：改用復原碼還原。兩者都遺失時無法解開雲端備份，我們也無法重設；手機上的資料不受影響。變更同步密碼後，復原碼仍然有效。'
    '\n\n關閉與刪除：「關閉這台裝置的雲端備份」或「登出」會保留雲端資料，之後可用密碼或復原碼重新開啟。「刪除雲端資料與帳號」會立即永久刪除雲端備份與登入帳號，手機上的資料保留。換登入其他 Google 帳號時，這台手機不會沿用前一個帳號的加密設定。',
    'Turn on: Settings → Cloud backup, sign in with Google, set a sync password of at least 12 characters and authenticate on the device. A 28-character recovery code is shown once; write it down or keep it somewhere safe.'
    '\n\nBack up: tap Back up now. It holds the same data as a full backup and is encrypted with the sync password on this phone before upload, so we cannot read it. Each account keeps one backup; a new one replaces the old. The cloud only sees the revision, size, device type and update time.'
    '\n\nNew phone: sign in with the same Google account, choose Restore from the cloud, enter the sync password or recovery code, review the summary and apply it. Data already on the new phone is replaced. After restoring with the recovery code, set a new sync password.'
    '\n\nTwo phones: if another phone uploaded a newer backup, you are asked to restore it first or replace it with this phone\u2019s data.'
    '\n\nForgot the sync password: restore with the recovery code. If both are lost the cloud backup cannot be opened and we cannot reset it; data on the phone is not affected. Changing the sync password keeps the recovery code valid.'
    '\n\nTurn off and delete: Turn off on this device or Sign out keeps the cloud data, and you can turn it back on with the password or recovery code. Delete cloud data and account permanently deletes the cloud backup and the sign-in account right away; data on the phone stays. Signing in with another Google account never reuses the previous account\u2019s encryption settings.',Icons.cloud_outlined),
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
    '相機供掃碼使用，通知供到期提醒使用。你可在手機設定調整權限。拒絕相機權限後，仍可選圖或手動輸入。錢包使用裝置驗證。',
    'Camera access is used for barcode scanning and notifications for expiry reminders. Manage permissions in your device settings. You can scan an image or enter the code manually without camera access. The wallet uses device authentication.',Icons.security),
  HelpTopic('updates','版本更新與紀錄','Updates and version history',
    '請在裝置的應用程式商店更新。可在版本更新紀錄查看功能與修正內容。',
    'Update through your device’s app store. See Version history for changes.',Icons.history),
  HelpTopic('feedback','問題回報與隱私','Feedback and privacy',
    '回報時請選類型、描述問題並確認傳送。成功後會取得回報編號。請勿填寫帳密、電話、會員條碼或其他個資。',
    'Choose a category, describe the issue and confirm submission. A successful report returns a reference number. Keep credentials, phone numbers, membership codes and other personal data out of reports.',Icons.feedback_outlined),
  HelpTopic('appearance','介面語言與主題','Language and theme',
    '設定 → 外觀與顯示，選擇繁體中文、English 或跟隨系統，再選擇淺色或深色。偏好保存在本機。商家名稱、你輸入的內容、歷史修正原文與外部 APP 保留原語言；系統驗證視窗依裝置設定。',
    'Settings → Appearance: choose Traditional Chinese, English or System, plus light or dark theme. Preferences stay on this device. Merchant names, your input, original release notes and external apps retain their original language. OS authentication dialogs follow device settings.',Icons.translate)
];

class HelpCenter extends StatefulWidget {
  final String? initialTopic;
  /// Whether this build offers cloud backup; defaults to [cloudBackupVisible].
  final bool? cloud;
  const HelpCenter({super.key,this.initialTopic,this.cloud});
  @override State<HelpCenter> createState()=>_HelpCenterState();
}
class _HelpCenterState extends State<HelpCenter>{
  String query='';
  @override Widget build(BuildContext context){
    final value=query.trim().toLowerCase();
    final topics=helpTopics.where((topic){
      if(storeBuild&&!storeTestBuild&&(topic.id=='pro'||topic.id=='pro-tags'))return false;
      if(topic.id=='cloud-backup'&&!(widget.cloud??cloudBackupVisible))return false;
      return value.isEmpty||[topic.title,topic.body,topic.zh,topic.en].any((s)=>s.toLowerCase().contains(value));
    }).toList();
    return Scaffold(appBar:AppBar(title:Text(t('功能說明'))),body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
      HubHero(title:t('功能說明'),subtitle:bi('依功能查看操作步驟、安全限制與常見問題。','Find step-by-step instructions, limitations and troubleshooting.'),icon:Icons.help_outline),
      const SizedBox(height:12),
      TextField(onChanged:(v)=>setState(()=>query=v),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:bi('搜尋功能說明','Search help'))),
      const SizedBox(height:12),
      if(topics.isEmpty)HubPanel(child:Text(bi('找不到相關功能。','No matching help topics.'))),
      for(final topic in topics)Padding(key:ValueKey(topic.id),padding:const EdgeInsets.only(bottom:8),child:Card(child:ExpansionTile(
        initiallyExpanded:topic.id==widget.initialTopic,leading:Icon(topic.icon),title:Text(topic.title),
        children:[Padding(padding:const EdgeInsets.fromLTRB(16,0,16,16),child:Align(alignment:Alignment.centerLeft,child:Text(topic.body,style:const TextStyle(height:1.55))))],
      )))
    ])));
  }
}
Widget helpAction(BuildContext context,String topic)=>IconButton(
  tooltip:t('功能說明'),icon:const Icon(Icons.help_outline),
  onPressed:()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>HelpCenter(initialTopic:topic)))
);

class PrivacyPage extends StatelessWidget {
  /// Whether this build offers cloud backup; defaults to [cloudBackupVisible].
  final bool? cloud;
  const PrivacyPage({super.key,this.cloud});

  Future<void> _openPublicDocument(BuildContext context,String address,String error) async {
    try {
      if(await launchUrl(Uri.parse(address),mode:LaunchMode.externalApplication))return;
    }catch(_){}
    if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content:Text(error),
    ));
  }

  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(t('隱私與服務條款'))),body:SafeArea(child:ListView(padding:const EdgeInsets.all(16),children:[
    HubSection(bi('隱私告知與使用說明','Privacy notice and usage terms')),
    if(privacyPolicyUrl!=null)
      ListTile(title:Text(bi('隱私權政策','Privacy policy')),trailing:const Icon(Icons.open_in_new),
        onTap:()=>_openPublicDocument(context,privacyPolicyUrl!,
          bi('目前無法開啟隱私權政策。','The privacy policy is currently unavailable.'))),
    if(termsOfServiceUrl!=null)
      ListTile(title:Text(bi('服務條款','Terms of service')),trailing:const Icon(Icons.open_in_new),
        onTap:()=>_openPublicDocument(context,termsOfServiceUrl!,
          bi('目前無法開啟服務條款。','The terms of service are currently unavailable.'))),
    HubSection(bi('本機資料','Local data')),
    HubPanel(child:Text(bi('收藏、自訂入口、群組、使用統計、提醒與設定儲存在裝置上。錢包使用裝置安全儲存及系統驗證。相機與圖片辨識在裝置上執行，選取的圖片及條碼不會由本 App 上傳。加密備份由你選擇存放位置。','Favorites, custom entries, groups, usage statistics, reminders and settings are stored on your device. The wallet uses secure storage and device authentication. Camera and image scanning run on-device, and the app does not upload selected images or barcodes. You choose where encrypted backups are saved.'))),
    HubSection(bi('網路連線','Network access')),
    HubPanel(child:Text(bi('App 連線取得商家目錄。開啟商家連結後，相關服務由商家或第三方營運，適用其條款與隱私權政策。','The app uses the network to update its merchant directory. Merchant links open services operated by merchants or third parties under their own terms and privacy policies.'))),
    if(cloud??cloudBackupVisible)...[
      HubSection(bi('雲端備份（選用）','Cloud backup (optional)')),
      HubPanel(child:Text(bi('只有你開啟雲端備份時才會使用。登入時，Google 會把你的 Email、名稱與大頭貼網址提供給 Firebase Authentication（Google 提供）建立帳號。備份內容在手機上以你的同步密碼加密後，才上傳到 Cloud Firestore（臺灣機房），我們與 Google 都無法讀取；版本、大小、裝置類型與更新時間未加密，用來判斷哪一份較新。登入狀態保存在裝置安全儲存區。你可以在雲端備份頁立即刪除雲端資料與帳號，手機上的資料不受影響。',
        'Used only when you turn on cloud backup. When you sign in, Google gives your email, name and profile picture URL to Firebase Authentication (provided by Google) to create an account. Backup content is encrypted with your sync password on the phone before it is uploaded to Cloud Firestore (Taiwan region); neither we nor Google can read it. The revision, size, device type and update time are not encrypted and tell which copy is newer. The sign-in session is kept in the device\u2019s secure storage. You can delete the cloud data and account at any time from the cloud backup page; data on the phone is not affected.'))),
    ],
    HubSection(bi('問題回報','Feedback')),
    HubPanel(child:Text(bi('經你同意後，回報內容、類型、商家名稱、App 版本及平台會傳送至私人回報服務供維護。連線服務商可能留存 IP 位址與安全紀錄。請勿在回報中提供個資。','With your consent, report text, category, merchant name, app version and platform are sent to a private feedback service for maintenance. Service providers may retain IP addresses and security logs. Keep personal data out of reports.'))),
    HubSection(bi('使用說明','Usage terms')),
    HubPanel(child:Text(bi('Membership Hub 是獨立的會員管理工具。請僅儲存自己合法持有、商家允許重複使用的靜態會員碼。入口、會員資格及條碼接受方式由商家管理。可在各功能頁刪除本機資料。','Membership Hub is an independent membership organizer. Store only static membership codes that you lawfully hold and that the merchant permits you to reuse. Merchants control access, membership and barcode acceptance. Delete local data from the relevant feature pages.'))),
  ])));
}
