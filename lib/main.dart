import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'merchant.dart';
import 'update_service.dart';
import 'maintenance.dart';
import 'hub_ui.dart';
import 'wallet.dart';
import 'smart_data.dart';
import 'smart_pages.dart';
import 'hub_language.dart';
import 'help_center.dart';
import 'build_profile.dart';
import 'pro_access.dart';
import 'pro_data.dart';
import 'pro_pages.dart';
import 'store_links.dart';
import 'entry_tools.dart';
import 'app_backup.dart';
import 'cloud_page.dart';
import 'wallet_data.dart' show WalletStore;

final hubThemeMode=ValueNotifier<ThemeMode>(ThemeMode.system);
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ProAccess? pro;
  try{
    final p=await SharedPreferences.getInstance();
    await recoverAppRestore(p,WalletStore());
    if(!storeBuild||storeTestBuild)pro=ProAccess(prefs:p,isStore:storeBuild);
    hubLanguage.value=validLanguage(p.getString('hub_language'));
    final saved=p.getString('themeMode');
    hubThemeMode.value=ThemeMode.values.firstWhere((v)=>v.name==saved,orElse:()=>ThemeMode.system);
  }catch(_){}
  runApp(HubApp(access:pro));
  await pro?.initialize();
}
class HubApp extends StatelessWidget {
  const HubApp({super.key,this.access});
  final ProAccess? access;
  @override
  Widget build(BuildContext context)=>ValueListenableBuilder<ThemeMode>(valueListenable:hubThemeMode,builder:(context,mode,_)=>ValueListenableBuilder<String>(valueListenable:hubLanguage,builder:(context,language,_)=>MaterialApp(
    debugShowCheckedModeBanner:false,title:'Membership Hub',
    builder:(context,child)=>access==null?child!:ProScope(access:access!,child:child!),
    locale:language=='system'?null:language=='en'?const Locale('en'):const Locale('zh','TW'),
    localeResolutionCallback:(locale,supported)=>locale?.languageCode=='en'?const Locale('en'):const Locale('zh','TW'),
    supportedLocales:[Locale('zh','TW'),Locale('en')],
    localizationsDelegates:GlobalMaterialLocalizations.delegates,
    theme:HubDesign.theme(Brightness.light),
    darkTheme:HubDesign.theme(Brightness.dark),themeMode:mode,
    home:HubHome())));
}
class HubHome extends StatefulWidget {
  const HubHome({super.key});
  @override State<HubHome> createState()=>_HubHomeState();
}
class _HubHomeState extends State<HubHome> with WidgetsBindingObserver {
  static const channel=MethodChannel('membership_hub/launcher');
  static const catalogUrl='https://raw.githubusercontent.com/Hey966/Membership-Hub/main/assets/merchants.json';
  SharedPreferences? prefs;
  List<Merchant> catalog=[],custom=[];
  List<String> manualOrder=[];
  Set<String> favorites={};
  Map<String,int> counts={};
  Map<String,String> groups={};
  MerchantTags tags={};
  final selectedTags=<String>{};
  bool tagsReadable=true;
  bool _startupComplete=false,_shortcutBusy=false,_walletOpen=false,_remindersOpen=false;
  String query='',category='全部',status='載入中',routeFilter='全部',sortMode='常用';
  int tab=0;
  bool ready=false,busy=false,checkingUpdate=false,permissionSetupOpen=false,gridView=false;
  String installedVersion='1.8.0';
  final search=TextEditingController();
  List<Merchant> get all=>[...catalog,...custom];
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if(Platform.isAndroid)smartChannel.setMethodCallHandler((call) async {
      if(call.method=='shortcutAvailable')await _consumeShortcut();
    });
    load();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed)_consumeShortcut();
  }
  @override void didChangeLocales(List<Locale>? locales){
    if(hubLanguage.value=='system'&&mounted){setState((){});syncNativeLanguage(resync:true);}
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    if(Platform.isAndroid)smartChannel.setMethodCallHandler(null);
    search.dispose();super.dispose();
  }
  Future<bool> _consumeShortcut() async {
    if(!Platform.isAndroid||!mounted||!ready||!_startupComplete||_shortcutBusy||_walletOpen||
      WidgetsBinding.instance.lifecycleState!=AppLifecycleState.resumed)return false;
    _shortcutBusy=true;
    try{
      final route=await smartChannel.invokeMethod<String>('consumeShortcut');
      if(!mounted)return false;
      if(route=='wallet'){showWallet();return true;}
      if(route=='reminders'){showReminders();return true;}
      if(route=='favorites'||route=='usage'){
        if(ProScope.of(context)?.enabled!=true)return false;
        Navigator.of(context).popUntil((route)=>route.isFirst);
        if(route=='favorites'){changeTab(2);}else{showUsage();}
        return true;
      }
    }catch(_){}
    finally{_shortcutBusy=false;}
    return false;
  }
  Future<void> load() async {
    try {
      final p=await SharedPreferences.getInstance();
      await recoverAppRestore(p,WalletStore());
      // Store builds never run the self-hosted update check, so read the
      // installed version here for Settings, Version history and the catalog cache.
      try{installedVersion=(await UpdateService.installed()).version;}catch(_){}
      final bundled=Merchant.decode(await rootBundle.loadString('assets/merchants.json'));
      var c=bundled;
      try{final saved=p.getString('catalog');if(saved!=null&&p.getString('catalogBuild')==installedVersion){c=Merchant.decode(saved);}}catch(_){}
      List<Merchant> mine=[];
      try{mine=Merchant.decode(p.getString('custom')??'[]');}catch(_){}
      Map<String,int> usage={};
      try{usage=Map<String,int>.from(jsonDecode(p.getString('counts')??'{}') as Map);}catch(_){}
      Map<String,String> savedGroups={};
      try{savedGroups=decodeGroups(p.getString('smart_groups_v1')??'{}');}catch(_){}
      try{tags=decodeTags(p.getString('pro_tags_v1')??'{}');tagsReadable=true;}catch(_){tagsReadable=false;}
      if(!mounted)return;
      setState((){prefs=p;catalog=c;custom=mine;counts=usage;groups=savedGroups;favorites=(p.getStringList('favorites')??[]).toSet();
      status=p.getString('updated')??'內建資料';gridView=p.getBool('gridView')??false;manualOrder=p.getStringList(manualOrderKey)??[];sortMode=switch(p.getString('sortMode')){'名稱'=>'名稱','自訂'=>'自訂',_=>'常用'};ready=true;});
      refresh(silent:true);
      await syncNativeLanguage(resync:true);
      if(!storeBuild)await initialPermissionSetup();
      if(mounted){
        _startupComplete=true;
        final routed=await _consumeShortcut();
        if(mounted&&!routed&&!storeBuild)checkUpdate(silent:true);
      }
    }catch(e){if(mounted)setState((){prefs=null;status='載入失敗，請重試';ready=true;});}
  }
  Future<void> initialPermissionSetup() async {
    if(storeBuild||!Platform.isAndroid||prefs==null)return;
    try{
      final info=await UpdateService.installed();
      final key=info.version+'+'+info.buildNumber;
      if(prefs!.getString('permissionsCheckedBuild')==key)return;
      bool nav=false;
      for(var attempt=0;attempt<4;attempt++){
        nav=await channel.invokeMethod<bool>('ocardNavigationReady')??false;
        if(nav)break;
        await Future<void>.delayed(Duration(milliseconds:500));
      }
      final install=await UpdateService.canInstall();
      if(!mounted)return;
      if(!nav||!install)await showPermissionSetup();
      await prefs!.setString('permissionsCheckedBuild',key);
    }catch(_){/* Retry on next launch if the check itself failed. */}
  }
  Future<void> showPermissionSetup({bool firstLaunch=false}) async {
    if(storeBuild||!Platform.isAndroid||!mounted||permissionSetupOpen)return;
    permissionSetupOpen=true;
    try{
      await Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>_PermissionSetup()));
    }finally{permissionSetupOpen=false;}
  }
  Future<void> checkUpdate({bool silent=false}) async {
    if(storeBuild){if(!silent)msg(t('商店版由應用程式商店更新。'));return;}
    if(checkingUpdate)return;
    setState(()=>checkingUpdate=true);
    try {
      final installed=await UpdateService.installed();
      if(!mounted)return;
      setState(()=>installedVersion=installed.version);
      final release=await UpdateService.latest();
      if(!mounted)return;
      final installedBuild=int.tryParse(installed.buildNumber)??0;
      if(release==null||!release.newerThan(installedBuild)){
        final source=await UpdateService.sourceVersion();
        if(!mounted)return;
        if(!silent){
          msg(source.build>installedBuild?t('有新開發版本，尚未正式發布'):
            release==null?t('目前沒有可用的新版本'):t('目前已是最新正式版本'));
        }
        return;
      }
      final confirm=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(t('發現新版本')),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(english?'Current: v$installedVersion':'目前版本：v$installedVersion'),Text(english?'Latest: v${release.version}':'最新版本：v${release.version}'),
          const SizedBox(height:12),Text(bi('更新後可在版本紀錄查看修正內容。','See Version history for details after updating.')),
          if(Platform.isIOS)Padding(padding:EdgeInsets.only(top:12),child:Text(bi('此裝置目前沒有可直接安裝的更新。','There is no update available to install on this device.')))
        ])),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(Platform.isAndroid?t('稍後'):t('關閉'))),
          if(Platform.isAndroid)FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(t('立即更新')))]));
      if(confirm!=true||!mounted||!Platform.isAndroid)return;
      if(!await UpdateService.canInstall()){
        if(!mounted)return;
        final allow=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:Text(t('允許安裝更新')),content:Text(t('請允許 Membership Hub 安裝來源不明的應用程式。返回後再次點擊設定中的檢查更新。')),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('取消'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(t('前往設定')))]));
        if(allow==true)await UpdateService.requestPermission();
        return;
      }
      if(!mounted)return;
      await showDialog<void>(context:context,barrierDismissible:false,builder:(ctx)=>_UpdateProgress(release:release));
    }catch(_){if(!silent)msg(t('版本檢查失敗，請確認網路後再試'));}
    finally{if(mounted)setState(()=>checkingUpdate=false);}
  }
  Future<void> save() async {
    final p=prefs;if(p==null)return;
    await p.setStringList('favorites',favorites.toList());
    await p.setString('counts',jsonEncode(counts));
    await p.setString('custom',jsonEncode(custom.map((m)=>m.toJson()).toList()));
  }
  void msg(String value){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));}
  Future<void> refresh({bool silent=false}) async {
    if(busy||prefs==null)return;
    setState(()=>busy=true);
    try{
      final r=await http.get(Uri.parse(catalogUrl).replace(queryParameters:{'t':DateTime.now().millisecondsSinceEpoch.toString()}),headers:{'Cache-Control':'no-cache'}).timeout(Duration(seconds:12));
      if(r.statusCode!=200||r.bodyBytes.length>2000000)throw FormatException('catalog');
      final raw=utf8.decode(r.bodyBytes), next=Merchant.decode(raw);
      if(next.isEmpty||next.any((m)=>m.id.startsWith('local-')))throw FormatException('catalog');
      final p=prefs!;
      await p.setString('catalog',raw);
      await p.setString('catalogBuild',installedVersion);
      final date=DateTime.now().toLocal().toString().substring(0,16);
      await p.setString('updated',date);
      if(mounted)setState((){catalog=next;status=date;if(category!='全部'&&!all.any((m)=>matchesGroup(m,category,groups)))category='全部';});
      if(!silent)msg(t('商家資料更新完成'));
    }catch(_){if(!silent)msg(t('更新失敗，保留離線資料'));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<bool> openUrl(String url,{bool universal=false}) async {
    if(!Merchant.validHttps(url))return false;
    try{return await launchUrl(Uri.parse(url),mode:universal?LaunchMode.externalNonBrowserApplication:LaunchMode.externalApplication);}catch(_){return false;}
  }
  Future<bool> native(Merchant m) async {
    if(Platform.isAndroid&&m.androidPackage.isNotEmpty){
      try{if(await channel.invokeMethod<bool>('openPackage',m.androidPackage)==true)return true;}catch(_){}
    }
    if(Platform.isIOS&&m.iosLink.isNotEmpty)return openUrl(m.iosLink,universal:true);
    return false;
  }
  Future<void> opened(Merchant m) async {
    if(!mounted)return;
    setState(()=>counts[m.id]=(counts[m.id]??0)+1);
    await save();
  }
  Future<bool> openStore(Merchant m) async {
    final url=Platform.isAndroid?m.androidStore:m.iosStore;
    if(url.isEmpty)return false;
    if(Platform.isAndroid){
      try{if(await channel.invokeMethod<bool>('openPlayStore',m.androidPackage)==true)return true;}catch(_){}
    }
    return openUrl(url);
  }
  Future<bool> appOrStore(Merchant m) async {
    if(await native(m)){
      if(m.provider=='Ocard')msg(t('已開啟 Ocard，請在會員卡選擇品牌或集團'));
      return true;
    }
    if(await openStore(m)){
      msg(Platform.isIOS&&m.iosLink.isEmpty?t('已開啟 App Store；已安裝時可點「打開」'):t('無法直接開啟 APP，已前往下載頁面'));
      return true;
    }
    return false;
  }
  Future<bool> navigateOcard(Merchant m) async {
    if(storeBuild||!Platform.isAndroid||!m.supportsOcardNavigation||m.navigationNames.isEmpty)return false;
    try{
      final result=await channel.invokeMethod<String>('openOcardCard',{'names':m.navigationNames,'joinUrl':m.ocardJoinUrl});
      if(result=='started'){await opened(m);return true;}
      if(result=='permission'||result=='gesture_permission'){
        // A revoked/temporarily unavailable permission must not trigger repeated
        // onboarding or settings jumps. Allow manual use instead.
        final launched=await appOrStore(m);
        if(launched)await opened(m);
        if(mounted)msg(t('自動跳轉權限未生效，可在設定開啟；已改用一般入口'));
        return launched;
      }
      return false;
    }catch(_){return false;}
  }
  Future<void> openOcardJoin(Merchant m) async {
    if(m.ocardJoinUrl.isNotEmpty&&await openUrl(m.ocardJoinUrl))return;
    if(!storeBuild&&Platform.isAndroid&&m.supportsOcardNavigation){
      try{
        final result=await channel.invokeMethod<String>('openOcardCard',{'names':m.navigationNames,'joinUrl':'','joinOnly':true});
        if(result=='started')return;
      }catch(_){}
    }
    if(await appOrStore(m)){
      if(mounted)msg(t('請在 Ocard 探索搜尋品牌，或至品牌牆查看邀請'));
    }else if(mounted){msg(t('無法開啟入會入口'));}
  }
  Future<void> openMerchant(Merchant m) async {
    if(m.provider=='Ocard'&&await navigateOcard(m))return;
    if(m.hasApp&&await appOrStore(m)){await opened(m);return;}
    if(m.line.isNotEmpty&&await openUrl(m.line)){msg(t('已開啟 LINE 入口'));await opened(m);return;}
    if(m.web.isNotEmpty&&await openUrl(m.web)){msg(t('已開啟官方網頁'));await opened(m);return;}
    if(!mounted)return;
    msg(t('目前無可用的會員入口，請查看詳細資料'));
    await details(m);
  }
  Future<void> searchOcard(String name) async {
    final value=name.trim();
    if(value.isNotEmpty)await Clipboard.setData(ClipboardData(text:value));
    final matches=all.where((m)=>m.id=='ocard');
    if(matches.isEmpty){msg(t('Ocard 入口尚未載入'));return;}
    if(await appOrStore(matches.first)){
      if(value.isNotEmpty)msg(t('已複製搜尋名稱，請在 Ocard 搜尋或會員卡中查找'));
    }else{msg(t('無法開啟 Ocard'));}
  }
  Future<void> importOcard() async {
    String input='';
    final names=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(t('批次加入我的 Ocard 會員')),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(t('將 Ocard 會員名稱貼上，每行一間，或用逗號分隔。只加入本機，不需要提供會員帳號、電話或條碼。')),
        TextField(minLines:3,maxLines:8,onChanged:(v)=>input=v,decoration:InputDecoration(hintText:t('品牌 A\\n品牌 B')))
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(t('取消'))),FilledButton(onPressed:()=>Navigator.pop(ctx,input),child:Text(t('加入')))]));
    if(names==null||!mounted)return;
    final values=names.split(RegExp(r'[\n\r,，、；;]+')).map((s)=>s.trim()).where((s)=>s.isNotEmpty).take(200).toSet();
    final roots=all.where((m)=>m.id=='ocard');
    if(roots.isEmpty){msg(t('Ocard 入口尚未載入'));return;}
    final root=roots.first;
    final stamp=DateTime.now().microsecondsSinceEpoch;
    int count=0;
    setState((){
      for(final name in values){
        if(all.any((m)=>Merchant.normalize(m.name)==Merchant.normalize(name)&&m.provider=='Ocard'))continue;
        custom.add(Merchant(id:'local-ocard-$stamp-$count',name:name,category:'我的 Ocard',keywords:['Ocard'],
          androidPackage:root.androidPackage,iosStore:root.iosStore,provider:'Ocard',ocardCardNames:[name],note:'使用者自行新增；以會員卡名稱搜尋。'));
        count++;
      }
    });
    await save();
    msg(english?'Added $count Ocard brands.':'已新增 $count 筆 Ocard 會員');
  }
  Future<void> toggle(Merchant m) async {
    setState(()=>favorites.contains(m.id)?favorites.remove(m.id):favorites.add(m.id));
    await save();
  }
  Future<void> assignGroup(Merchant merchant) async {
    if(prefs==null)return;
    String value=groups[merchant.id]??'';
    final form=GlobalKey<FormState>();
    final names=groups.values.toSet().toList()..sort();
    final next=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(t('自訂群組 · ')+merchant.name),
      content:Form(key:form,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(t('輸入群組名稱即可建立或加入群組。原有商家分類不受影響。')),
        if(names.isNotEmpty)Padding(padding:EdgeInsets.symmetric(vertical:8),child:Text(t('已有群組：')+names.join('、'))),
        TextFormField(initialValue:value,maxLength:24,decoration:InputDecoration(labelText:t('群組名稱'),hintText:t('例如：我的常用店家')),onChanged:(v)=>value=v,
          validator:(v)=>(v??'').trim().isNotEmpty&&validGroup(v!)==null?t('請輸入有效名稱'):null)
      ]))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(t('取消'))),
        if(groups.containsKey(merchant.id))TextButton(onPressed:()=>Navigator.pop(ctx,''),child:Text(t('移除群組'))),
        FilledButton(onPressed:(){if(form.currentState!.validate())Navigator.pop(ctx,value.trim());},child:Text(t('儲存')))]
    ));
    if(next==null||!mounted)return;
    final updated=Map<String,String>.of(groups);
    if(next.isEmpty){updated.remove(merchant.id);}else{updated[merchant.id]=next;}
    try{
      if(!await prefs!.setString('smart_groups_v1',jsonEncode(updated)))throw StateError('storage');
      if(mounted)setState((){groups=updated;if(!all.any((m)=>matchesGroup(m,category,groups)))category='全部';});
      msg(next.isEmpty?t('已移除自訂群組'):t('已儲存自訂群組'));
    }catch(_){msg(t('群組儲存失敗，原有資料保留'));}
  }
  Future<void> details(Merchant m) async {
    final publicLinks=<String,String>{
      if(m.web.isNotEmpty)bi('官方網頁','Website'):m.web,
      if(m.line.isNotEmpty)bi('LINE 入口','LINE link'):m.line,
      if(Platform.isAndroid&&m.androidStore.isNotEmpty)'Google Play':m.androidStore,
      if(Platform.isIOS&&m.iosStore.isNotEmpty)'App Store':m.iosStore,
      if(Platform.isIOS&&m.iosLink.isNotEmpty)'Universal Link':m.iosLink,
    };
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,useSafeArea:true,builder:(ctx)=>SafeArea(child:SingleChildScrollView(child:Padding(
      padding:EdgeInsets.fromLTRB(20,0,20,24),child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      HubHero(title:m.name,subtitle:categoryLabel(m.category)+' · '+t(m.routeLabel),icon:categoryIcon(m.category)),
      SizedBox(height:12),Text(m.kinds.split(' / ').map(t).join(' / ')),
      if(groups[m.id]!=null)Text(t('自訂群組：')+groups[m.id]!),
      if(ProScope.of(ctx)?.enabled==true)...[
        if(tags[m.id]?.isNotEmpty==true)Text(tags[m.id]!.join(' · ')),
        OutlinedButton.icon(onPressed:(){Navigator.pop(ctx);showBatch(m.id);},icon:const Icon(Icons.label_outline),label:Text(bi('管理標籤','Manage tags'))),
      ],
      OutlinedButton.icon(onPressed:(){Navigator.pop(ctx);assignGroup(m);},icon:Icon(Icons.folder_outlined),label:Text(t('設定自訂群組'))),
      if(m.verifiedAt.isNotEmpty)Text(t('資料查證：')+m.verifiedAt),
      SizedBox(height:12),
      if(m.note.isNotEmpty)Text(m.note),
      if(m.provider=='Ocard')Text(storeBuild?bi('請在 Ocard 的會員卡分頁選擇品牌。','Choose the brand in Ocard’s membership cards tab.'):Platform.isAndroid&&m.supportsOcardNavigation?t('先開啟已加入的會員卡；找不到時改查入會入口，是否加入由你確認。'):t('Ocard 平台入口；iOS 暫不支援跨 APP 自動導航。')),
      if(m.supportsOcardNavigation&&m.ocardCardNames.isNotEmpty)Text(t('對應會員卡：')+m.ocardCardNames.first),
      HubSection(t('會員入口')),
      FilledButton.icon(onPressed:(){Navigator.pop(ctx);openMerchant(m);},icon:Icon(Icons.open_in_new),label:Text(!storeBuild&&Platform.isAndroid&&m.supportsOcardNavigation?t('直接進入會員卡'):t('開啟會員入口'))),
      if(m.supportsOcardNavigation)OutlinedButton.icon(onPressed:(){Navigator.pop(ctx);openOcardJoin(m);},icon:Icon(Icons.person_add_alt_1),label:Text(m.ocardJoinUrl.isNotEmpty?t('加入會員／官方入會頁'):t('查找入會入口'))),
      if(m.provider=='Ocard'&&m.id!='ocard')OutlinedButton(onPressed:()=>searchOcard(m.name),child:Text(t('複製品牌名稱並開啟 Ocard'))),
      if(m.hasApp)OutlinedButton(onPressed:() async {if(await appOrStore(m)){await opened(m);}else{msg(t('此裝置沒有可用的 APP 或下載入口'));}},child:Text(m.provider=='Ocard'?t('開啟 Ocard APP / 下載'):t('開啟商家 APP / 下載'))),
      if(m.line.isNotEmpty)OutlinedButton(onPressed:() async {if(await openUrl(m.line)){await opened(m);}else{msg(t('無法開啟 LINE'));}},child:Text(t('LINE 會員／官方帳號'))),
      if(m.web.isNotEmpty)OutlinedButton(onPressed:() async {if(await openUrl(m.web)){await opened(m);}else{msg(t('無法開啟網頁'));}},child:Text(m.provider=='Ocard'&&m.id!='ocard'?t('官方品牌入會頁'):t('官方網頁'))),
      if((Platform.isAndroid&&m.androidStore.isNotEmpty)||(Platform.isIOS&&m.iosStore.isNotEmpty))OutlinedButton(onPressed:()=>openStore(m),child:Text(Platform.isAndroid?t('Google Play 下載頁'):t('App Store 下載頁'))),
      if(!m.id.startsWith('local-')&&publicLinks.isNotEmpty)
        OutlinedButton.icon(onPressed:(){
          Navigator.pop(ctx);
          Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>EntryHealthPage(urls:publicLinks)));
        },icon:const Icon(Icons.link),label:Text(bi('檢查公開入口','Check public links'))),
      if(m.source.isNotEmpty||m.lineSource.isNotEmpty)HubSection(t('資料來源')),
      if(m.source.isNotEmpty)TextButton(onPressed:()=>openUrl(m.source),child:Text(t('查證來源'))),
      if(m.lineSource.isNotEmpty)TextButton(onPressed:()=>openUrl(m.lineSource),child:Text(t('LINE 查證來源'))),
      if(m.id.startsWith('local-'))TextButton(onPressed:() {Navigator.pop(ctx);edit(m);},child:Text(t('編輯自訂商家'))),
      if(m.id.startsWith('local-'))TextButton(onPressed:(){Navigator.pop(ctx);removeCustom(m);},child:Text(t('移除自訂商家'))),
    ])))));
  }
  Future<void> removeCustom(Merchant m) async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(bi('移除自訂商家？','Remove this custom entry?')),
      content:Text(bi('「${m.name}」的收藏、使用次數與自訂群組也會一併移除。','Its favorite, launch count and custom group for “${m.name}” are removed too.')),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('取消'))),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(bi('移除','Remove')))]));
    if(ok!=true||!mounted)return;
    setState((){custom.removeWhere((x)=>x.id==m.id);favorites.remove(m.id);counts.remove(m.id);groups.remove(m.id);
      manualOrder=manualOrder.where((id)=>id!=m.id).toList();});
    await save();
    await prefs?.setString('smart_groups_v1',jsonEncode(groups));
    await prefs?.setStringList(manualOrderKey,manualOrder);
  }
  Future<void> edit([Merchant? existing]) async {
    final form=GlobalKey<FormState>();
    String name=existing?.name??'',cat=existing?.category??'生活',keys=existing?.keywords.join(',')??'',pkg=existing?.androidPackage??'',ios=existing?.iosLink??'',line=existing?.line??'',web=existing?.web??'',iosStore=existing?.iosStore??'';
    final result=await showDialog<Merchant>(context:context,builder:(ctx)=>AlertDialog(title:Text(existing==null?t('新增商家'):t('編輯商家')),content:Form(key:form,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextFormField(initialValue:name,decoration:InputDecoration(labelText:t('商家名稱')),onChanged:(v)=>name=v,validator:(v)=>(v??'').trim().isEmpty?t('必填'):null),
      TextFormField(initialValue:cat,decoration:InputDecoration(labelText:t('分類')),onChanged:(v)=>cat=v,validator:(v)=>(v??'').trim().isEmpty?t('必填'):null),
      TextFormField(initialValue:keys,decoration:InputDecoration(labelText:t('別名（逗號分隔）')),onChanged:(v)=>keys=v),
      TextFormField(initialValue:pkg,decoration:InputDecoration(labelText:t('Android 套件名稱')),onChanged:(v)=>pkg=v),
      TextFormField(initialValue:ios,decoration:InputDecoration(labelText:'iOS Universal Link (HTTPS)'),onChanged:(v)=>ios=v),
      TextFormField(initialValue:iosStore,decoration:InputDecoration(labelText:t('App Store 下載連結 (HTTPS)')),onChanged:(v)=>iosStore=v),
      TextFormField(initialValue:line,decoration:InputDecoration(labelText:t('LINE HTTPS 連結')),onChanged:(v)=>line=v),
      TextFormField(initialValue:web,decoration:InputDecoration(labelText:t('官方 HTTPS 網頁')),onChanged:(v)=>web=v),
      Text(t('至少提供一個有效入口，不要填寫個人帳密。')),
    ]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(t('取消'))),FilledButton(onPressed:(){
      if(!form.currentState!.validate())return;
      try{
        final m=Merchant.fromJson({'id':existing?.id??'local-'+DateTime.now().microsecondsSinceEpoch.toString(),'name':name,'category':cat,
        'keywords':keys.split(RegExp('[,，]')).map((s)=>s.trim()).where((s)=>s.isNotEmpty).toList(),'androidPackage':pkg,'iosLink':ios,'iosStore':iosStore,'line':line,'web':web,'provider':existing?.provider??'','note':existing?.note??'','ocardCardNames':existing?.supportsOcardNavigation==true?[name]:<String>[]});
        Navigator.pop(ctx,m);
      }catch(_){msg(t('請確認套件名稱與 HTTPS 入口格式'));}
    },child:Text(t('儲存')))]));
    if(result==null||!mounted)return;
    if(hasDuplicateMerchant(all,result)){
      final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(bi('已有相同名稱的入口','An entry already uses this name')),
        content:Text(bi('如果是不同商家或不同會員入口，可以繼續儲存。','Continue if this is a different merchant or membership entry.')),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(t('取消'))),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(t('儲存'))),
        ],
      ));
      if(confirmed!=true||!mounted)return;
    }
    setState((){custom.removeWhere((m)=>m.id==result.id);custom.add(result);});
    await save();
  }

  Future<void> selectSort(String value) async {
    final p=prefs;
    if(p==null)return;
    if(value=='edit'){
      final order=await Navigator.of(context).push<List<String>>(MaterialPageRoute(
        builder:(_)=>MerchantOrderPage(merchants:all,savedOrder:manualOrder),
      ));
      if(order==null||!mounted)return;
      if(!await p.setStringList(manualOrderKey,order)){
        msg(bi('無法儲存排序。','Could not save the order.'));
        return;
      }
      if(!mounted)return;
      setState(()=>manualOrder=order);
      value='自訂';
    }
    if(await p.setString('sortMode',value)&&mounted)setState(()=>sortMode=value);
  }

  IconData categoryIcon(String c)=>switch(c){
    '超商'=>Icons.storefront_outlined,'餐飲'=>Icons.restaurant_outlined,'飲料'=>Icons.local_cafe_outlined,
    '百貨'=>Icons.apartment_outlined,'購物'=>Icons.shopping_bag_outlined,'美妝'=>Icons.spa_outlined,
    '服飾'=>Icons.checkroom_outlined,'會員平台'||'Ocard'||'我的 Ocard'=>Icons.credit_card,
    _=>Icons.store_outlined};
  Color routeColor(Merchant m){
    final dark=Theme.of(context).brightness==Brightness.dark;
    return m.provider=='Ocard'?(dark?Color(0xffffd77a):Color(0xff856000)):
      m.hasApp?Theme.of(context).colorScheme.primary:m.line.isNotEmpty?(dark?Color(0xff81dba0):Color(0xff17673c)):Theme.of(context).colorScheme.tertiary;
  }
  Widget merchantIcon(Merchant m,{double size=48})=>Container(width:size,height:size,alignment:Alignment.center,
    decoration:BoxDecoration(color:routeColor(m).withValues(alpha:.14),borderRadius:BorderRadius.circular(15)),
    child:Icon(categoryIcon(m.provider=='Ocard'?'Ocard':m.category),color:routeColor(m),size:size*.51));
  Widget routeTag(Merchant m)=>Text(t(m.routeLabel)+(groups[m.id]==null?'':' · '+groups[m.id]!),maxLines:1,overflow:TextOverflow.ellipsis,
    style:TextStyle(color:routeColor(m),fontSize:12,fontWeight:FontWeight.w600));
  Widget favoriteButton(Merchant m)=>IconButton(tooltip:favorites.contains(m.id)?t('取消收藏'):t('收藏'),
    icon:Icon(favorites.contains(m.id)?Icons.star_rounded:Icons.star_border_rounded,color:favorites.contains(m.id)?Theme.of(context).colorScheme.primary:null),
    onPressed:()=>toggle(m));
  Widget tile(Merchant m)=>Card(margin:EdgeInsets.only(bottom:8),clipBehavior:Clip.antiAlias,child:ListTile(
    contentPadding:EdgeInsets.only(left:12,right:4,top:4,bottom:4),
    leading:merchantIcon(m),title:Text(m.name,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.w700)),
    subtitle:routeTag(m),onTap:()=>openMerchant(m),onLongPress:()=>details(m),
    trailing:Row(mainAxisSize:MainAxisSize.min,children:[favoriteButton(m),IconButton(tooltip:t('其他入口'),icon:Icon(Icons.more_vert),onPressed:()=>details(m))])));
  Widget gridTile(Merchant m)=>Card(clipBehavior:Clip.antiAlias,child:InkWell(
    onTap:()=>openMerchant(m),onLongPress:()=>details(m),child:Padding(padding:EdgeInsets.fromLTRB(12,8,6,8),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[merchantIcon(m,size:40),Spacer(),favoriteButton(m)]),
        SizedBox(height:6),Expanded(child:Text(m.name,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.w700))),
        Row(children:[Expanded(child:routeTag(m)),IconButton(tooltip:t('其他入口'),onPressed:()=>details(m),icon:Icon(Icons.more_horiz,size:20))])
      ]))));
  void changeTab(int value){FocusScope.of(context).unfocus();setState((){tab=value;category='全部';routeFilter='全部';query='';selectedTags.clear();search.clear();});}
  Widget categoryPanel(List<String> cats)=>LayoutBuilder(builder:(context,box){
    final width=(box.maxWidth-8)/2;
    return Wrap(spacing:8,runSpacing:8,children:cats.where((c)=>c!='全部').map((c){
      final number=all.where((m)=>matchesGroup(m,c,groups)).length;
      return SizedBox(width:width,child:Card(clipBehavior:Clip.antiAlias,child:InkWell(
        onTap:()=>setState((){category=c;routeFilter='全部';tab=0;}),
        child:Padding(padding:EdgeInsets.all(12),child:Row(children:[
          Icon(categoryIcon(c),color:Theme.of(context).colorScheme.primary),SizedBox(width:9),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(categoryLabel(c),style:TextStyle(fontWeight:FontWeight.w700)),Text(english?'$number items':'$number 筆',style:Theme.of(context).textTheme.bodySmall)]))
        ])))));
    }).toList());
  });
  Widget settingsRow(IconData icon,String title,String subtitle,{VoidCallback? onTap})=>ListTile(
    leading:Icon(icon,color:Theme.of(context).colorScheme.primary),title:Text(title,style:TextStyle(fontWeight:FontWeight.w600)),
    subtitle:Text(subtitle),trailing:onTap==null?null:Icon(Icons.chevron_right),onTap:onTap);
  Future<void> showWallet() async {
    if(!mounted||_walletOpen)return;
    _walletOpen=true;
    try{
      final restored=await Navigator.of(context).push<bool>(MaterialPageRoute(
        settings:const RouteSettings(name:'/hub-wallet'),builder:(_)=>const WalletPage(),
      ));
      await _reloadAfterRestore(restored==true);
    }finally{_walletOpen=false;if(mounted)_consumeShortcut();}
  }
  /// Reloads everything after a full backup was applied (or a restore was
  /// interrupted and its journal is still present).
  Future<void> _reloadAfterRestore(bool restored) async {
    if(!mounted||prefs==null||!(restored||prefs!.containsKey(appBackupJournal)))return;
    final p=prefs!;
    setState((){selectedTags.clear();category='全部';ready=false;});
    await load();
    if(!mounted||prefs==null)return;
    hubLanguage.value=validLanguage(p.getString('hub_language'));
    hubThemeMode.value=ThemeMode.values.firstWhere((v)=>v.name==p.getString('themeMode'),orElse:()=>ThemeMode.system);
    await ProScope.of(context)?.reloadPreferences();
    if(!mounted)return;
    await syncNativeLanguage(resync:true);
    if(mounted&&restored)msg(bi('完整備份已還原。','Full backup restored.'));
  }
  Future<void> showCloudBackup() async {
    final restored=await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder:(_)=>CloudBackupPage(deps:CloudBackupDeps.production())));
    await _reloadAfterRestore(restored==true);
  }
  Future<void> showReminders() async {
    if(!mounted||_remindersOpen)return;
    _remindersOpen=true;
    try{await Navigator.of(context).push(MaterialPageRoute<void>(settings:RouteSettings(name:'/hub-reminders'),builder:(_)=>ReminderPage()));}
    finally{_remindersOpen=false;}
  }
  void showUsage()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>UsagePage(merchants:List.of(all),counts:Map.of(counts),favorites:Set.of(favorites),groups:Map.of(groups))));
  void showPro()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>ProPage(openBatch:()=>showBatch())));
  void showBatch([String? id]){
    if(ProScope.of(context)?.enabled!=true)return;
    if(!tagsReadable){msg(bi('無法讀取標籤，原有資料已保留。','Could not read tags. Existing data was preserved.'));return;}
    Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>BatchPage(merchants:List.of(all),
      tags:()=>tags,favorites:()=>favorites,initialId:id,apply:applyBatch)));
  }
  Future<void> applyBatch(BatchAction action,Set<String> ids,String label) async {
    if(!mounted||ProScope.of(context)?.enabled!=true||prefs==null)throw StateError('access');
    if(action==BatchAction.addTag||action==BatchAction.removeTag){
      final next=changeTags(tags,ids,label,add:action==BatchAction.addTag);
      if(!await prefs!.setString('pro_tags_v1',encodeTags(next)))throw StateError('storage');
      if(mounted)setState((){tags=next;selectedTags.retainAll(next.values.expand((v)=>v).toSet());});
    }else{
      final next=Set.of(favorites);
      if(action==BatchAction.favorite){next.addAll(ids);}else{next.removeAll(ids);}
      if(!await prefs!.setStringList('favorites',next.toList()))throw StateError('storage');
      if(mounted)setState(()=>favorites=next);
    }
  }
  void showFeedback()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>FeedbackPage(version:installedVersion)));
  void showHistory()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>HistoryPage(version:installedVersion)));
  void showHelp([String? topic])=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>HelpCenter(initialTopic:topic)));
  void showPrivacy()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const PrivacyPage()));
  Future<void> selectLanguage(String language) async {
    final p=prefs;if(p==null)return;
    try{
      if(!await p.setString('hub_language',language))throw StateError('language');
      if(!mounted)return;
      hubLanguage.value=language;
      setState((){});
      await syncNativeLanguage(resync:true);
    }catch(_){msg(t('語言設定失敗'));}
  }
  Widget settingsPage()=>ListView(padding:EdgeInsets.fromLTRB(16,8,16,24),children:[
    HubHero(title:'Membership Hub',subtitle:english?'v$installedVersion · Membership management':'v$installedVersion · 會員入口管理',icon:Icons.credit_card),
    HubSection(t('外觀與顯示')),
    HubPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(t('主題模式'),style:TextStyle(fontWeight:FontWeight.w700)),SizedBox(height:8),
      ValueListenableBuilder<ThemeMode>(valueListenable:hubThemeMode,builder:(context,mode,_)=>Wrap(spacing:8,runSpacing:4,children:[
        for(final entry in {ThemeMode.system:t('跟隨系統'),ThemeMode.light:t('淺色'),ThemeMode.dark:t('深色')}.entries)
          ChoiceChip(label:Text(entry.value),selected:mode==entry.key,onSelected:(_){hubThemeMode.value=entry.key;prefs?.setString('themeMode',entry.key.name);})
      ]))
    ])),
    const SizedBox(height:12),
    HubPanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(t('介面語言'),style:const TextStyle(fontWeight:FontWeight.w700)),
      const SizedBox(height:8),
      Wrap(spacing:8,runSpacing:4,children:[
        for(final entry in {'system':t('跟隨系統'),'zh-TW':'繁體中文','en':'English'}.entries)
          ChoiceChip(label:Text(entry.value),selected:hubLanguage.value==entry.key,onSelected:(_)=>selectLanguage(entry.key))
      ])
    ])),
    HubSection(t('會員管理')),
    HubPanel(padding:EdgeInsets.zero,child:Column(children:[
      if(!storeBuild||storeTestBuild)...[
        settingsRow(Icons.tune,'Membership Hub Pro',bi('卡片外觀、標籤與進階工具','Card styles, tags and advanced tools'),onTap:showPro),
        Divider(),
      ],
      settingsRow(Icons.wallet,t('會員錢包'),t('離線條碼、裝置解鎖及加密備份'),onTap:showWallet),
      if(cloudBackupVisible)...[Divider(),settingsRow(Icons.cloud_outlined,bi('雲端備份','Cloud backup'),bi('加密備份到雲端，換手機時還原','Encrypted cloud backup for a new phone'),onTap:showCloudBackup)],
      Divider(),settingsRow(Icons.event_available,t('到期提醒'),t('會員期限、優惠券與點數到期'),onTap:showReminders),
      Divider(),settingsRow(Icons.bar_chart,t('使用統計'),t('本機會員入口開啟次數'),onTap:showUsage),
      if(Platform.isAndroid)...[Divider(),settingsRow(Icons.widgets_outlined,t('桌面小工具'),t('長按主畫面 → 小工具 → Membership Hub'))],
      Divider(),settingsRow(Icons.sync,t('更新商家資料'),t(status),onTap:busy?null:()=>refresh()),
      Divider(),settingsRow(Icons.add_card,t('新增自訂會員'),t('建立自己的會員入口'),onTap:()=>edit()),
      Divider(),settingsRow(Icons.playlist_add,t('批次加入我的 Ocard 會員'),t('依品牌名稱加入本機清單'),onTap:importOcard)
    ])),
    HubSection(t('權限與診斷')),
    HubPanel(padding:EdgeInsets.zero,child:Column(children:[
      if(!storeBuild&&Platform.isAndroid)...[
        settingsRow(Icons.security,t('權限管理'),t('Ocard 自動跳轉與 APP 更新安裝'),onTap:()=>showPermissionSetup()),
        Divider(),settingsRow(Icons.fact_check_outlined,t('Ocard 跳轉診斷'),t('查看最近一次操作停止原因（本機）'),onTap:() async {
          try{final info=await channel.invokeMethod<String>('ocardNavigationDiagnostic')??t('尚無結果');if(!mounted)return;
          await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:Text(t('Ocard 跳轉診斷')),content:Text(info),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(t('關閉')))]));}catch(_){msg(t('無法取得診斷資訊'));}
        }),Divider(),
      ],
      settingsRow(Icons.privacy_tip_outlined,t('隱私與服務條款'),t('收藏與自訂入口僅儲存在本機，不需登入。'),onTap:showPrivacy),
      Divider(),settingsRow(Icons.link,t('跳轉限制'),storeBuild?bi('請在 Ocard 的會員卡分頁選擇品牌。','Choose the brand in Ocard’s membership cards tab.'):t('Android 優先開啟 APP，未安裝才使用 Google Play；Ocard 自動導航需授權。iOS 優先已確認的 Universal Link，否則前往 App Store。'))
    ])),
    HubSection(t('更新與支援')),
    HubPanel(padding:EdgeInsets.zero,child:Column(children:[
      settingsRow(Icons.system_update,storeBuild?bi('應用程式更新','App updates'):t('檢查 APP 更新'),storeBuild?bi('請至應用程式商店更新。','Update through your app store.'):checkingUpdate?t('檢查中'):(english?'Current v$installedVersion':'目前 v$installedVersion'),onTap:storeBuild||checkingUpdate?null:()=>checkUpdate()),
      Divider(),settingsRow(Icons.help_outline,t('功能說明'),bi('各項操作教學、限制與常見問題','Instructions, limitations and troubleshooting'),onTap:()=>showHelp()),
      Divider(),settingsRow(Icons.history,t('版本更新紀錄'),t('查看各版本修正內容與方法'),onTap:showHistory),
      Divider(),settingsRow(Icons.feedback_outlined,t('問題回報'),bi('回報使用問題或提供建議','Report a problem or suggest an improvement'),onTap:showFeedback),
      if(supportUrl!=null)...[
        Divider(),settingsRow(Icons.support_agent,bi('使用支援','Support'),bi('取得聯絡與支援資訊','Contact and support information'),onTap:()=>openUrl(supportUrl!)),
      ],
    ]))
  ]);
  @override Widget build(BuildContext context){
    Localizations.localeOf(context);
    final pro=ProScope.of(context)?.enabled==true;
    final tagNames=pro?(all.expand<String>((m)=>tags[m.id]??const <String>{}).toSet().toList()..sort()):<String>[];
    final customNames=all.map((m)=>groups[m.id]).whereType<String>().toSet().toList()..sort();
    final cats=['全部','Ocard',...all.map((m)=>m.category).toSet().where((c)=>c!='全部'&&c!='Ocard'),...customNames.map((n)=>groupPrefix+n)];
    final ranks=merchantRanks(manualOrder);
    final list=all.where((m)=>(m.matches(query)||(groups[m.id]!=null&&Merchant.normalize(groups[m.id]!).contains(Merchant.normalize(query))))&&m.matchesRoute(routeFilter)&&matchesGroup(m,category,groups)&&(!pro||hasTags(tags[m.id],selectedTags))&&(tab!=2||favorites.contains(m.id))).toList()
      ..sort((a,b){
        if(query.trim().isNotEmpty){final score=b.searchScore(query).compareTo(a.searchScore(query));if(score!=0)return score;}
        if(sortMode=='自訂')return compareMerchantOrder(a,b,ranks);
        if(sortMode=='常用'){
          final f=(favorites.contains(b.id)?1:0)-(favorites.contains(a.id)?1:0);if(f!=0)return f;
          final usage=(counts[b.id]??0).compareTo(counts[a.id]??0);if(usage!=0)return usage;
        }
        return a.name.compareTo(b.name);
      });
    final frequent=all.where((m)=>favorites.contains(m.id)||(counts[m.id]??0)>0).toList()..sort((a,b)=>(counts[b.id]??0).compareTo(counts[a.id]??0));
    final overview=query.isEmpty&&category=='全部'&&routeFilter=='全部'&&(!pro||selectedTags.isEmpty);
    final textScale=MediaQuery.textScalerOf(context).scale(14)/14;
    final useGrid=gridView&&MediaQuery.sizeOf(context).width>=340&&textScale<=1.5;
    return Scaffold(appBar:AppBar(title:Text(tab==1?t('會員分類'):tab==2?t('我的收藏'):tab==3?t('設定'):'Membership Hub',maxLines:1,overflow:TextOverflow.ellipsis),actions:[
      if(!storeBuild)IconButton(tooltip:t('問題回報'),onPressed:showFeedback,icon:Icon(Icons.feedback_outlined)),
      IconButton(tooltip:t('版本更新紀錄'),onPressed:showHistory,icon:Icon(Icons.history)),
      PopupMenuButton<String>(tooltip:t('更多操作'),onSelected:(v){if(v=='refresh')refresh();if(v=='add')edit();if(v=='import')importOcard();if(v=='wallet')showWallet();if(v=='reminders')showReminders();if(v=='usage')showUsage();if(v=='help')showHelp();},itemBuilder:(_)=>[
        PopupMenuItem(value:'help',child:Text(t('功能說明'))),
        PopupMenuItem(value:'wallet',child:Text(t('會員錢包'))),
        PopupMenuItem(value:'reminders',child:Text(t('到期提醒'))),
        PopupMenuItem(value:'usage',child:Text(t('使用統計'))),
        PopupMenuItem(value:'refresh',enabled:ready&&!busy,child:Text(t('更新商家資料'))),
        PopupMenuItem(value:'add',enabled:ready,child:Text(t('新增自訂商家'))),
        PopupMenuItem(value:'import',enabled:ready,child:Text(t('批次加入 Ocard 會員')))
      ])]),
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:changeTab,destinations:[
        NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home_rounded),label:t('首頁')),
        NavigationDestination(icon:Icon(Icons.grid_view_outlined),selectedIcon:Icon(Icons.grid_view_rounded),label:t('分類')),
        NavigationDestination(icon:Icon(Icons.star_outline),selectedIcon:Icon(Icons.star_rounded),label:t('收藏')),
        NavigationDestination(icon:Icon(Icons.settings_outlined),selectedIcon:Icon(Icons.settings_rounded),label:t('設定'))]),
      body:!ready?Center(child:CircularProgressIndicator()):prefs==null?Center(child:FilledButton(onPressed:load,child:Text(t(status)))):tab==3?SafeArea(child:settingsPage()):
      SafeArea(child:Column(children:[
        Padding(padding:EdgeInsets.fromLTRB(16,4,16,8),child:TextField(
          controller:search,textInputAction:TextInputAction.search,onChanged:(v)=>setState(()=>query=v),
          decoration:InputDecoration(prefixIcon:Icon(Icons.search_rounded),hintText:t('搜尋商家或會員名稱'),
            suffixIcon:query.isNotEmpty?IconButton(tooltip:t('清除搜尋'),onPressed:(){search.clear();setState(()=>query='');},icon:Icon(Icons.clear)):null))),
        if(busy)LinearProgressIndicator(minHeight:2),
        Expanded(child:RefreshIndicator(onRefresh:()=>refresh(),child:CustomScrollView(
          keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,physics:AlwaysScrollableScrollPhysics(),slivers:[
          if(tab==0&&overview)SliverToBoxAdapter(child:Padding(padding:EdgeInsets.fromLTRB(16,4,16,8),child:HubHero(
            title:t('你的會員入口'),subtitle:t('快速搜尋，一鍵開啟會員服務。'),icon:Icons.credit_card,
            footer:Row(children:[
              Expanded(child:HubStat(value:all.length.toString(),label:t('會員入口'))),SizedBox(width:8),
              Expanded(child:HubStat(value:favorites.length.toString(),label:t('已收藏'))),SizedBox(width:8),
              Expanded(child:HubStat(value:all.where((m)=>m.provider=='Ocard').length.toString(),label:'Ocard'))
            ])))),
          if(tab==0&&overview)SliverToBoxAdapter(child:Padding(padding:EdgeInsets.fromLTRB(16,4,16,4),child:Card(clipBehavior:Clip.antiAlias,child:ListTile(leading:Icon(Icons.wallet,color:Theme.of(context).colorScheme.primary),title:Text(t('會員錢包'),style:TextStyle(fontWeight:FontWeight.w700)),subtitle:Text(t('離線條碼 · 加密保存')),trailing:Icon(Icons.chevron_right),onTap:showWallet)))),
          if(tab==0&&overview)SliverToBoxAdapter(child:Padding(padding:EdgeInsets.fromLTRB(16,4,16,4),child:Row(children:[
            Expanded(child:Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:showReminders,child:Padding(padding:EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(Icons.event_available,color:Theme.of(context).colorScheme.primary),SizedBox(height:8),Text(t('到期提醒'),style:TextStyle(fontWeight:FontWeight.w700))]))))),
            SizedBox(width:8),
            Expanded(child:Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:showUsage,child:Padding(padding:EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(Icons.bar_chart,color:Theme.of(context).colorScheme.primary),SizedBox(height:8),Text(t('使用統計'),style:TextStyle(fontWeight:FontWeight.w700))])))))
          ]))),
          if(tab==0&&overview&&frequent.isNotEmpty)SliverToBoxAdapter(child:Padding(padding:EdgeInsets.symmetric(horizontal:16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            HubSection(t('常用會員'),subtitle:t('最近常用及已收藏的入口')),
            SizedBox(height:120*textScale.clamp(1.0,1.5).toDouble(),child:ListView.separated(scrollDirection:Axis.horizontal,itemCount:frequent.take(8).length,
              separatorBuilder:(_,__)=>SizedBox(width:8),itemBuilder:(ctx,i){
                final merchant=frequent[i];return SizedBox(width:112,child:Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:()=>openMerchant(merchant),onLongPress:()=>details(merchant),child:Padding(padding:EdgeInsets.all(10),child:Column(children:[
                  merchantIcon(merchant,size:42),SizedBox(height:8),Expanded(child:Text(merchant.name,maxLines:2,textAlign:TextAlign.center,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:12,fontWeight:FontWeight.w600)))
                ])))));}))
          ]))),
          if(tab==1&&overview)SliverToBoxAdapter(child:Padding(padding:EdgeInsets.symmetric(horizontal:16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            HubSection(t('依類別瀏覽'),subtitle:t('選擇類別，快速找出會員入口')),categoryPanel(cats)
          ]))),
          SliverToBoxAdapter(child:Padding(padding:EdgeInsets.fromLTRB(16,12,16,4),child:Text(t('類別'),style:Theme.of(context).textTheme.labelLarge))),
          SliverToBoxAdapter(child:SingleChildScrollView(scrollDirection:Axis.horizontal,padding:EdgeInsets.symmetric(horizontal:16),child:Row(children:cats.map((c)=>Padding(padding:EdgeInsets.only(right:7),child:ChoiceChip(label:Text(categoryLabel(c)),selected:category==c,onSelected:(_)=>setState(()=>category=c)))).toList()))),
          if(pro&&tagNames.isNotEmpty)SliverToBoxAdapter(child:SingleChildScrollView(scrollDirection:Axis.horizontal,
            padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[
              Text(bi('標籤','Tags')),const SizedBox(width:8),
              for(final tag in tagNames)Padding(padding:const EdgeInsets.only(right:6),
                child:FilterChip(label:Text(tag),selected:selectedTags.contains(tag),onSelected:(value)=>setState((){
                  if(value){selectedTags.add(tag);}else{selectedTags.remove(tag);}
                }))),
            ]))),
          SliverToBoxAdapter(child:Padding(padding:EdgeInsets.fromLTRB(16,7,16,0),child:Text(t('入口類型'),style:Theme.of(context).textTheme.labelLarge))),
          SliverToBoxAdapter(child:SingleChildScrollView(scrollDirection:Axis.horizontal,padding:EdgeInsets.symmetric(horizontal:16),child:Row(children:['全部','APP','Ocard','LINE','網頁'].map((f)=>Padding(padding:EdgeInsets.only(right:7),child:FilterChip(label:Text(f=='全部'?t('所有入口'):t(f)),selected:routeFilter==f,onSelected:(_)=>setState(()=>routeFilter=f)))).toList()))),
          SliverToBoxAdapter(child:Padding(padding:EdgeInsets.fromLTRB(16,12,8,4),child:Row(children:[
            Expanded(child:Text((tab==2?t('收藏'):query.isNotEmpty?t('搜尋結果'):t('所有會員'))+' · '+list.length.toString(),style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.w800))),
            PopupMenuButton<String>(tooltip:t('排序方式'),initialValue:sortMode,icon:Icon(Icons.sort),onSelected:selectSort,itemBuilder:(_)=>[
              PopupMenuItem(value:'常用',child:Text(t('常用優先'))),PopupMenuItem(value:'名稱',child:Text(t('名稱排序'))),
              PopupMenuItem(value:'自訂',child:Text(bi('自訂排序','Custom order'))),
              PopupMenuItem(value:'edit',child:Text(bi('編輯自訂排序','Edit custom order')))]),
            IconButton(tooltip:gridView?t('切換列表'):t('切換網格'),onPressed:(){setState(()=>gridView=!gridView);prefs?.setBool('gridView',gridView);},icon:Icon(gridView?Icons.view_list_outlined:Icons.grid_view_outlined))
          ]))),
          if(category=='Ocard'||routeFilter=='Ocard')
            SliverToBoxAdapter(child:Padding(padding:EdgeInsets.symmetric(horizontal:16,vertical:4),child:OutlinedButton.icon(onPressed:importOcard,icon:Icon(Icons.playlist_add),label:Text(t('批次加入我的 Ocard 會員'))))),
          if(list.isEmpty)SliverToBoxAdapter(child:Padding(padding:EdgeInsets.all(16),child:HubPanel(child:Column(children:[
            Icon(tab==2?Icons.star_border:Icons.search_off,size:40,color:Theme.of(context).colorScheme.primary),
            SizedBox(height:10),Text(tab==2?t('尚無符合的收藏'):t('找不到符合的商家'),style:Theme.of(context).textTheme.titleMedium),
            SizedBox(height:6),Text(t('試試其他關鍵字或清除篩選')),
            TextButton(onPressed:(){search.clear();setState((){query='';category='全部';routeFilter='全部';selectedTags.clear();});},child:Text(t('清除搜尋及篩選'))),
            if(query.trim().isNotEmpty&&tab!=2)OutlinedButton(onPressed:()=>searchOcard(query),child:Text(t('複製名稱並開啟 Ocard')))
          ])))),
          if(useGrid)SliverPadding(padding:EdgeInsets.fromLTRB(16,4,16,20),sliver:SliverGrid(
            gridDelegate:SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent:240,mainAxisExtent:164.0+((textScale-1).clamp(0.0,.5).toDouble()*44),crossAxisSpacing:8,mainAxisSpacing:8),
            delegate:SliverChildBuilderDelegate((ctx,i)=>gridTile(list[i]),childCount:list.length)))
          else SliverPadding(padding:EdgeInsets.fromLTRB(16,0,16,20),sliver:SliverList(
            delegate:SliverChildBuilderDelegate((ctx,i)=>tile(list[i]),childCount:list.length)))
        ])))
      ])));
  }
}

class _PermissionSetup extends StatefulWidget {
  const _PermissionSetup();
  @override State<_PermissionSetup> createState()=>_PermissionSetupState();
}
class _PermissionSetupState extends State<_PermissionSetup> with WidgetsBindingObserver {
  static const channel=MethodChannel('membership_hub/launcher');
  bool nav=false,install=false,loading=true;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refreshPermissions();
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed)refreshPermissions();
  }
  Future<void> refreshPermissions() async {
    bool n=false,i=false;
    try{n=await channel.invokeMethod<bool>('ocardNavigationReady')??false;}catch(_){}
    try{i=await UpdateService.canInstall();}catch(_){}
    if(mounted)setState((){nav=n;install=i;loading=false;});
  }
  Future<void> openSetting(bool navigation) async {
    try{
      if(navigation){
        await channel.invokeMethod<bool>('openAccessibilitySettings');
      }else{
        await UpdateService.requestPermission();
      }
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(t('無法開啟系統設定，請手動設定'))));
    }
  }
  Widget permissionTile({required String title,required String description,required bool granted,required bool navigation})=>Card(child:Padding(
    padding:EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[Icon(granted?Icons.check_circle:Icons.info_outline,color:granted?Colors.green:null),SizedBox(width:8),Expanded(child:Text(title,style:Theme.of(context).textTheme.titleMedium))]),
      SizedBox(height:8),Text(description),SizedBox(height:8),
      Text(loading?t('確認中…'):granted?t('已授權'):t('尚未授權'),style:TextStyle(color:granted?Theme.of(context).colorScheme.primary:Theme.of(context).colorScheme.onSurfaceVariant,fontWeight:FontWeight.w600)),
      if(!loading&&!granted)Align(alignment:Alignment.centerRight,child:OutlinedButton(onPressed:()=>openSetting(navigation),child:Text(t('前往設定'))))
    ])));
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:Text(t('權限設定')),actions:[helpAction(context,'permissions'),IconButton(tooltip:t('重新檢查權限'),onPressed:refreshPermissions,icon:Icon(Icons.refresh))]),
    body:SafeArea(child:ListView(padding:EdgeInsets.all(20),children:[
      HubHero(title:t('權限設定'),subtitle:t('選擇你需要的功能，隨時可以調整。'),icon:Icons.security),
      SizedBox(height:8),Text(t('以下權限均為選用。正常覆蓋更新通常會保留權限，不必每次重新開啟。若系統撤銷，可在此重新授權。')),
      SizedBox(height:12),
      permissionTile(title:t('Ocard 自動跳轉'),description:t('需要無障礙服務及手勢能力。僅在你選擇 Ocard 商家後操作 Ocard，會員卡搜尋最多 18 秒，入會備援最多另 10 秒。不蒐集、儲存或傳輸帳密、點數、條碼及畫面。無障礙屬高權限，可隨時關閉。'),granted:nav,navigation:true),
      SizedBox(height:10),
      permissionTile(title:t('APP 自動更新安裝'),description:t('允許 Membership Hub 安裝經驗證的新版 APK。每次安裝仍由 Android 顯示確認，不會自行安裝。'),granted:install,navigation:false),
      SizedBox(height:12),
      FilledButton(onPressed:loading?null:()=>Navigator.pop(context),child:Text(nav&&install?t('完成'):t('先開始使用'))),
      if(!nav||!install)Text(t('不授權也能使用搜尋、收藏及一般跳轉。'),textAlign:TextAlign.center)
    ])));
}
class _UpdateProgress extends StatefulWidget {
  final ReleaseInfo release;
  const _UpdateProgress({required this.release});
  @override State<_UpdateProgress> createState()=>_UpdateProgressState();
}
class _UpdateProgressState extends State<_UpdateProgress> {
  double? progress;
  String status=t('下載並驗證 APK…');
  bool done=false;
  @override void initState(){super.initState();run();}
  Future<void> run() async {
    try {
      await UpdateService.downloadAndInstall(widget.release,(p){if(mounted)setState(()=>progress=p);});
      if(mounted)setState((){done=true;status=t('已開啟系統安裝視窗，請確認安裝。若簽署不同，系統會拒絕覆蓋。');});
    }catch(_){if(mounted)setState((){done=true;status=t('下載、驗證或開啟安裝失敗。請稍後重試。');});}
  }
  @override Widget build(BuildContext context)=>PopScope(canPop:done,child:AlertDialog(
    title:Text(t('APP 更新')),content:Column(mainAxisSize:MainAxisSize.min,children:[
      Text(t(status)),if(!done)...[SizedBox(height:16),LinearProgressIndicator(value:progress),
      if(progress!=null)Text('${(progress!*100).clamp(0,100).toStringAsFixed(0)}%')]]),
    actions:[if(done)TextButton(onPressed:()=>Navigator.pop(context),child:Text(t('關閉')))]));
}
