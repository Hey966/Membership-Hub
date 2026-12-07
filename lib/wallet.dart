import 'dart:io';
import 'dart:typed_data';
import 'package:barcode_widget/barcode_widget.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'hub_ui.dart';
import 'hub_language.dart';
import 'help_center.dart';
import 'wallet_data.dart';
import 'wallet_lifecycle.dart';
import 'pro_access.dart';
import 'wallet_scan.dart';
import 'app_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WalletPage extends StatefulWidget {
  const WalletPage({super.key});
  @override State<WalletPage> createState()=>_WalletPageState();
}
class _WalletPageState extends State<WalletPage> with WidgetsBindingObserver {
  final _store=WalletStore();
  final _auth=LocalAuthentication();
  static const _channel=MethodChannel('membership_hub/launcher');
  List<WalletCard>? _cards;
  WalletCard? _selected;
  Uint8List? _pendingBackup;
  AppBackup? _reviewedBackup;
  WalletScan? _pendingScan;
  bool _pendingFullBackup=false,_appRestoreInProgress=false;
  final _name=TextEditingController(),_data=TextEditingController(),_pass=TextEditingController(),_confirm=TextEditingController();
  String _format='Code128',_mode='list',_error='';
  String _color='default',_symbol='default';
  bool _busy=false,_authenticating=false,_accepted=false,_replace=false;
  int _session=0;
  bool get _foreground=>WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed;
  @override void initState(){
    super.initState();WidgetsBinding.instance.addObserver(this);
    _secure(true);
  }
  Future<void> _secure(bool enabled) async {
    if(Platform.isAndroid){try{await _channel.invokeMethod<bool>('walletSecureWindow',enabled);}catch(_){}}
  }
  void _clearFields(){_name.clear();_data.clear();_pass.clear();_confirm.clear();_accepted=false;_replace=false;}
  void _lock(){
    _session++;
    _pendingScan=null;
    _reviewedBackup=null;
    _cards=null;_selected=null;_mode='list';_clearFields();
    if(mounted)setState((){});
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state!=AppLifecycleState.resumed&&!_authenticating){_lock();}
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    _session++;_cards=null;_selected=null;_pendingBackup=null;_pendingScan=null;_reviewedBackup=null;
    _name.dispose();_data.dispose();_pass.dispose();_confirm.dispose();
    _secure(false);super.dispose();
  }
  void _notice(String message){if(mounted)setState(()=>_error=message);}
  Future<void> _unlock() async {
    if(_busy)return;
    if(!_foreground){_notice(t('請先返回會員錢包，再進行裝置驗證。'));return;}
    final session=++_session;
    setState((){_busy=true;_authenticating=true;_error='';});
    try{
      final ok=await _auth.authenticate(localizedReason:t('解鎖你的本機會員錢包'),biometricOnly:false,persistAcrossBackgrounding:false);
      if(!mounted||session!=_session)return;
      if(!ok){_notice(t('驗證未完成，請再次解鎖。'));return;}
      // Android's biometric/credential dialog may return success before the
      // Flutter activity has regained window focus. Keep the wallet locked
      // until foreground state is stable; never discard successful auth silently.
      final resumed=await waitForWalletForeground(
        isForeground:()=>_foreground,
        isCurrent:()=>mounted&&session==_session,
      );
      if(!mounted||session!=_session)return;
      if(!resumed){_notice(t('驗證成功，但 APP 尚未回到前景。請返回錢包並重新解鎖。'));return;}
      _authenticating=false;
      await recoverAppRestore(await SharedPreferences.getInstance(),_store);
      final cards=await _store.read();
      if(!mounted||session!=_session)return;
      if(!_foreground){_lock();_notice(t('APP 已離開前景，請重新解鎖。'));return;}
      setState((){_cards=cards;_mode=_pendingBackup==null?'list':_pendingFullBackup?'full-restore':'restore';});
      final scan=_pendingScan;
      _pendingScan=null;
      if(scan!=null)_edit(scan:scan);
    }catch(_){_notice(t('無法解鎖或讀取安全儲存。請確認手機已設定螢幕鎖；資料不會被自動清除。'));}
    finally{_authenticating=false;if(mounted)setState(()=>_busy=false);}
  }
  void _backToList(){setState((){_selected=null;_pendingBackup=null;_reviewedBackup=null;_mode='list';_error='';_clearFields();});}
  void _edit({WalletCard? card,WalletScan? scan}){
    setState((){
      _clearFields();_selected=card;_mode='edit';_error='';
      _name.text=card?.name??'';_data.text=scan?.data??card?.data??'';_format=scan?.format??card?.format??'Code128';_accepted=card!=null;
      _color=card?.color??'default';_symbol=card?.symbol??'default';
    });
  }
  Future<void> _scan({required bool image}) async {
    if(_busy||_cards==null)return;
    setState((){_busy=true;_error='';});
    try{
      WalletScan? scan;
      if(image){
        _lock();
        final results=await scanWalletImage();
        if(!mounted||results==null)return;
        if(results.length!=1){
          _notice(results.isEmpty
            ?bi('找不到支援的會員條碼。','No supported membership barcode was found.')
            :bi('辨識到多個條碼。請選擇只包含一個條碼的圖片。','Multiple barcodes found. Choose an image containing only one barcode.'));
          return;
        }
        scan=results.single;
      }else{
        scan=await Navigator.of(context).push<WalletScan>(
          MaterialPageRoute(builder:(_)=>const WalletCameraPage()),
        );
      }
      if(!mounted||scan==null||!_foreground)return;
      if(_cards==null){
        _pendingScan=scan;
        _notice(bi('已辨識條碼。解鎖後可確認並儲存。','Barcode found. Unlock to review and save it.'));
      }else{
        _edit(scan:scan);
      }
    }catch(_){
      _notice(bi('無法辨識圖片。請使用清楚的 JPG、PNG 或 WebP 檔案（最多 12 MB、2,000 萬像素）。',
        'Could not scan the image. Use a clear JPG, PNG or WebP file (up to 12 MB and 20 megapixels).'));
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _write(List<WalletCard> next) async {
    if(_busy||_cards==null)return;
    final session=_session;setState((){_busy=true;_error='';});
    try{
      await _store.write(next);
      if(!mounted||session!=_session||!_foreground)return;
      setState(()=>_cards=next);_backToList();
    }catch(_){_notice(t('安全儲存失敗，請勿移除 APP，並重新確認資料。'));}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _save() async {
    try{
      if(!_accepted)throw FormatException('consent');
      final pro=ProScope.of(context)?.enabled==true;
      final c=WalletCard.fromJson({'id':_selected?.id??WalletCard.newId(),'name':_name.text.trim(),'format':_format,'data':_data.text,
        'color':pro?_color:_selected?.color??'default','symbol':pro?_symbol:_selected?.symbol??'default'});
      final next=[..._cards!];
      final i=next.indexWhere((x)=>x.id==c.id);
      if(i<0){if(next.length>=walletMaxCards)throw FormatException('limit');next.add(c);}else{next[i]=c;}
      if(hasDuplicateWalletCode(_cards!,c)){
        final session=_session;
        final confirm=await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(
          title:Text(bi('已有相同條碼','This barcode is already saved')),
          content:Text(bi('如果不同會員卡共用此條碼，可以繼續儲存。','Continue if different cards share this barcode.')),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(dialog,false),child:Text(t('取消'))),
            FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:Text(t('儲存'))),
          ],
        ));
        if(!mounted||session!=_session||!_foreground||confirm!=true)return;
      }
      await _write(next);
    }catch(_){_notice(t('請檢查名稱、條碼格式、長度、檢查碼與使用確認。最多保存 100 張。'));}
  }
  Future<void> _export({bool full=false}) async {
    if(_busy||_cards==null)return;
    final password=_pass.text;
    if(password.length<12||password.length>128||password!=_confirm.text){_notice(t('請輸入相同的備份密碼（12 至 128 字元）。'));return;}
    final session=_session;final cards=List<WalletCard>.of(_cards!);
    setState(()=>_busy=true);
    try{
      final bytes=full
        ?await AppBackup.snapshot(await SharedPreferences.getInstance(),cards).encrypt(password)
        :await WalletBackup.encrypt(cards,password);
      if(!mounted||session!=_session||!_foreground)return;
      _lock();
      final result=await FilePicker.saveFile(fileName:(full?'membership-hub-':'membership-wallet-')+DateTime.now().millisecondsSinceEpoch.toString()+'.json',bytes:bytes,mimeType:'application/json');
      _notice(result==null?t('已取消備份。'):t('加密備份已儲存。請另外保管備份密碼。'));
    }catch(_){_notice(t('備份失敗，請重新解鎖後再試。'));}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _pickBackup({bool full=false}) async {
    if(_busy||_cards==null)return;
    setState(()=>_busy=true);_lock();_pendingBackup=null;
    try{
      final file=await FilePicker.pickFile(type:FileType.custom,allowedExtensions:['json']);
      if(file==null){_notice(t('已取消還原。'));return;}
      final limit=full?appBackupMaxBytes:walletMaxBytes;
      final size=file.lengthSync()??await file.length();
      if(size!=null&&(size<=0||size>limit))throw FormatException('size');
      final buffer=BytesBuilder(copy:false);
      await for(final chunk in file.readAsByteStream()){
        if(buffer.length+chunk.length>limit)throw FormatException('size');
        buffer.add(chunk);
      }
      final bytes=buffer.takeBytes();
      if(bytes.isEmpty)throw FormatException('size');
      if(mounted){_pendingBackup=bytes;_pendingFullBackup=full;_notice(t('已選擇加密備份。請先解鎖，再輸入備份密碼。'));}
    }catch(_){_pendingBackup=null;_notice(t('無法開啟備份，請選擇有效的 Membership Hub 加密 JSON。'));}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _restore() async {
    if(_busy||_cards==null||_pendingBackup==null||(!_pendingFullBackup&&!_replace))return;
    final session=_session;final bytes=_pendingBackup!,password=_pass.text;
    setState((){_busy=true;_error='';});
    try{
      if(_pendingFullBackup){
        final backup=_reviewedBackup;
        if(backup==null){
          final decoded=await AppBackup.decrypt(bytes,password);
          if(!mounted||session!=_session||!_foreground)return;
          setState((){
            _pass.clear();
            _reviewedBackup=decoded;
            _mode='full-restore-review';
          });
          return;
        }
        final prefs=await SharedPreferences.getInstance();
        if(!mounted||session!=_session||!_foreground)return;
        setState(()=>_appRestoreInProgress=true);
        await restoreAppBackup(prefs,_store,backup);
        if(mounted)Navigator.of(context).pop(true);
        return;
      }
      final next=await WalletBackup.decrypt(bytes,password);
      if(!mounted||session!=_session||!_foreground)return;
      await _store.write(next);
      if(!mounted||session!=_session||!_foreground)return;
      setState(()=>_cards=next);_backToList();
      _notice(t('錢包還原完成。'));
    }catch(_){
      if(mounted&&_appRestoreInProgress)_lock();
      _notice(t('還原失敗：密碼錯誤、檔案損壞或安全儲存不可用。'));
    }
    finally{if(mounted)setState((){_busy=false;_appRestoreInProgress=false;});}
  }
  Widget _fullRestoreReview() {
    final summary=_reviewedBackup!.summary;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        HubHero(
          title:bi('核對要移轉的資料','Review the data to transfer'),
          subtitle:bi('套用後會取代這個 App 目前的本機資料。','Applying this backup replaces the local data in this app.'),
          icon:Icons.unarchive_outlined,
        ),
        const SizedBox(height:16),
        Text(bi('會員卡：${summary.cards} 張','Wallet cards: ${summary.cards}')),
        Text(bi('自訂入口：${summary.customEntries} 個','Custom entries: ${summary.customEntries}')),
        Text(bi('收藏：${summary.favorites} 個','Favorites: ${summary.favorites}')),
        Text(bi('提醒：${summary.reminders} 筆','Reminders: ${summary.reminders}')),
        const SizedBox(height:12),
        FilledButton(onPressed:_busy?null:_restore,child:Text(bi('套用備份','Apply backup'))),
        TextButton(onPressed:_busy?null:_backToList,child:Text(t('取消'))),
    ]);
  }
  Widget _password(TextEditingController controller,String label)=>TextField(controller:controller,enabled:!_busy,obscureText:true,autocorrect:false,enableSuggestions:false,maxLength:128,decoration:InputDecoration(labelText:label));
  Widget _errorText()=>_error.isEmpty?SizedBox.shrink():Padding(padding:EdgeInsets.symmetric(vertical:10),child:Text(_error));
  Widget _locked()=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    HubHero(title:t('會員錢包已鎖定'),subtitle:t('資料保存在裝置上。使用系統驗證解鎖。'),icon:Icons.lock_outline),
    SizedBox(height:16),_errorText(),
    FilledButton.icon(onPressed:_busy?null:_unlock,icon:Icon(Icons.fingerprint),label:Text(_busy?t('處理中…'):t('解鎖會員錢包'))),
    if(_pendingBackup!=null)TextButton(onPressed:_busy?null:(){setState((){_pendingBackup=null;_error='';});},child:Text(t('取消待還原備份'))),
    if(_pendingScan!=null)TextButton(onPressed:_busy?null:(){setState((){_pendingScan=null;_error='';});},
      child:Text(bi('取消這次掃描','Discard this scan'))),
    SizedBox(height:12),Text(t('需要先在手機設定螢幕鎖。未設定或驗證失敗時，不會開啟錢包。'))
  ]);
  Widget _list()=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    HubHero(title:t('我的會員卡'),subtitle:t('已保存 ')+_cards!.length.toString()+' / '+walletMaxCards.toString()+t(' 張 · 無須網路'),icon:Icons.wallet),
    SizedBox(height:12),
    FilledButton.icon(onPressed:_busy?null:()=>_edit(),icon:Icon(Icons.add),label:Text(t('新增會員卡'))),
    Wrap(spacing:8,runSpacing:8,children:[
      OutlinedButton.icon(onPressed:_busy?null:()=>_scan(image:false),icon:const Icon(Icons.qr_code_scanner),
        label:Text(bi('相機掃碼','Scan with camera'))),
      OutlinedButton.icon(onPressed:_busy?null:()=>_scan(image:true),icon:const Icon(Icons.image_search),
        label:Text(bi('辨識圖片','Scan image'))),
      OutlinedButton.icon(onPressed:_busy||_cards!.isEmpty?null:(){setState((){_mode='export';_error='';_clearFields();});},icon:Icon(Icons.file_upload_outlined),label:Text(t('加密備份'))),
      OutlinedButton.icon(onPressed:_busy?null:_pickBackup,icon:Icon(Icons.file_download_outlined),label:Text(t('還原備份'))),
      OutlinedButton.icon(onPressed:_busy?null:(){setState((){_mode='full-export';_error='';_clearFields();});},
        icon:const Icon(Icons.archive_outlined),label:Text(bi('完整加密備份','Full encrypted backup'))),
      OutlinedButton.icon(onPressed:_busy?null:()=>_pickBackup(full:true),
        icon:const Icon(Icons.unarchive_outlined),label:Text(bi('還原完整備份','Restore full backup'))),
    ]),_errorText(),
    if(_cards!.isEmpty)HubPanel(child:Text(t('尚無會員卡。新增你合法持有且商家允許重複使用的靜態條碼。'))),
    for(final c in _cards!)Padding(padding:EdgeInsets.only(bottom:8),child:Card(clipBehavior:Clip.antiAlias,child:ListTile(
      leading:_cardIcon(c),
      title:Text(c.name),subtitle:Text(c.format+t(' · 點擊顯示')),
      trailing:Icon(Icons.chevron_right),onTap:_busy?null:(){setState((){_selected=c;_mode='show';_error='';});}
    )))
  ]);
  IconData _cardSymbol(String symbol,String format)=>switch(symbol){
    'shop'=>Icons.storefront,'cafe'=>Icons.local_cafe,'star'=>Icons.star,_=>format=='QR Code'?Icons.qr_code:Icons.credit_card,
  };
  Widget _cardIcon(WalletCard card){
    final palette=Theme.of(context).brightness==Brightness.dark
      ?const {'teal':Color(0xff85dbc5),'blue':Color(0xffadc6ff),'plum':Color(0xffe7b3eb),'amber':Color(0xffffcf82)}
      :const {'teal':Color(0xff006b55),'blue':Color(0xff235a9c),'plum':Color(0xff813c81),'amber':Color(0xff795000)};
    final color=palette[card.color]??Theme.of(context).colorScheme.primary;
    return CircleAvatar(backgroundColor:color.withValues(alpha:.14),child:Icon(_cardSymbol(card.symbol,card.format),color:color));
  }
  Widget _editor()=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    HubHero(title:_selected==null?t('新增會員卡'):t('編輯會員卡'),subtitle:t('僅限合法持有的靜態會員條碼。'),icon:Icons.add_card),
    SizedBox(height:16),
    TextField(controller:_name,enabled:!_busy,maxLength:80,decoration:InputDecoration(labelText:t('商家／會員卡名稱'))),
    if(ProScope.of(context)?.enabled==true)...[
      DropdownButtonFormField<String>(initialValue:_color,decoration:InputDecoration(labelText:bi('卡片顏色','Card color')),
        items:{'default':bi('預設','Default'),'teal':bi('青綠','Teal'),'blue':bi('藍色','Blue'),'plum':bi('梅紫','Plum'),'amber':bi('琥珀','Amber')}.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),
        onChanged:_busy?null:(v)=>setState(()=>_color=v!)),
      DropdownButtonFormField<String>(initialValue:_symbol,decoration:InputDecoration(labelText:bi('卡片圖示','Card icon')),
        items:{'default':bi('預設','Default'),'shop':bi('商店','Shop'),'cafe':bi('咖啡','Coffee'),'star':bi('星星','Star')}.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),
        onChanged:_busy?null:(v)=>setState(()=>_symbol=v!)),
    ],
    DropdownButtonFormField<String>(initialValue:_format,items:walletFormats.map((f)=>DropdownMenuItem(value:f,child:Text(f))).toList(),onChanged:_busy?null:(f){setState(()=>_format=f!);},decoration:InputDecoration(labelText:t('條碼格式'))),
    SizedBox(height:12),
    TextField(controller:_data,enabled:!_busy,autocorrect:false,enableSuggestions:false,maxLength:_format=='QR Code'?256:48,decoration:InputDecoration(labelText:t('完整條碼內容（含前導零）'))),
    CheckboxListTile(value:_accepted,onChanged:_busy?null:(v)=>setState(()=>_accepted=v??false),title:Text(t('這是我合法持有且商家允許保存的靜態會員碼，不是付款碼、動態驗證碼或登入憑證。'))),
    _errorText(),FilledButton(onPressed:_busy||!_accepted?null:_save,child:Text(t('儲存會員卡'))),
    TextButton(onPressed:_busy?null:_backToList,child:Text(t('取消')))
  ]);
  Widget _preview(){
    final c=_selected!;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      ListTile(leading:_cardIcon(c),title:Text(c.name,style:Theme.of(context).textTheme.titleLarge),subtitle:Text(c.format+t(' · 靜態會員條碼'))),
      SizedBox(height:16),
      Container(decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(16)),padding:EdgeInsets.all(24),child:Center(child:BarcodeWidget(
        barcode:walletBarcode(c.format),data:c.data,color:Colors.black,backgroundColor:Colors.white,
        drawText:false,height:c.format=='QR Code'?220:100,width:c.format=='QR Code'?220:double.infinity,
        errorBuilder:(context,error)=>Text(t('無法顯示此條碼'),style:TextStyle(color:Colors.black))))),
      SizedBox(height:10),Text(c.data,textAlign:TextAlign.center),
      SizedBox(height:12),Text(t('能否使用仍由商家規則與掃描設備決定。')),
      OutlinedButton(onPressed:_busy?null:()=>_edit(card:c),child:Text(t('編輯'))),
      TextButton(onPressed:_busy?null:(){setState(()=>_mode='delete');},child:Text(t('刪除'))),
      TextButton(onPressed:_busy?null:_backToList,child:Text(t('返回會員卡')))
    ]);
  }
  Widget _backupForm(bool restoring,{bool full=false})=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    HubHero(
      title:full?(restoring?bi('還原完整備份','Restore full backup'):bi('完整加密備份','Full encrypted backup')):
        restoring?t('還原加密備份'):t('建立加密備份'),
      subtitle:full?(restoring
        ?bi('還原會取代目前錢包、入口、收藏、提醒與設定。','Restoring replaces your wallet, entries, favorites, reminders and preferences.')
        :bi('保存錢包、入口、收藏、提醒與設定。','Save your wallet, entries, favorites, reminders and preferences.')):
        restoring?t('還原將取代本機錢包。'):t('備份只包含會員錢包，不含收藏或其他設定。'),
      icon:Icons.enhanced_encryption,
    ),
    SizedBox(height:16),
    Text(t('請使用至少 12 字元的強密碼。密碼不會儲存，遺失無法找回。')),
    SizedBox(height:12),_password(_pass,t('備份密碼')),
    if(!restoring)_password(_confirm,t('再次輸入密碼')),
    if(restoring&&!full)CheckboxListTile(value:_replace,onChanged:_busy?null:(v)=>setState(()=>_replace=v??false),title:Text(t('確認以備份完整取代目前會員錢包。'))),
    _errorText(),
    FilledButton(
      onPressed:_busy||(restoring&&!full&&!_replace)?null:(restoring?_restore:()=>_export(full:full)),
      child:Text(_busy?t('處理中…'):restoring
        ?(full?bi('檢查備份','Review backup'):t('確認還原'))
        :t('加密並儲存檔案')),
    ),
    TextButton(onPressed:_busy?null:_backToList,child:Text(t('取消')))
  ]);
  @override Widget build(BuildContext context)=>PopScope(
    canPop:!_appRestoreInProgress,child:Scaffold(
    appBar:AppBar(title:Text(t('會員錢包')),actions:[IconButton(tooltip:t('功能說明'),icon:const Icon(Icons.help_outline),onPressed:_busy?null:(){_lock();Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const HelpCenter(initialTopic:'wallet')));}),if(_cards!=null)IconButton(tooltip:t('立即上鎖'),onPressed:_lock,icon:Icon(Icons.lock_outline))]),
    body:SafeArea(child:ListView(padding:EdgeInsets.all(16),children:[
      if(_busy)LinearProgressIndicator(),
      if(_cards==null)_locked() else switch(_mode){
        'edit'=>_editor(),'show'=>_preview(),'export'=>_backupForm(false),'restore'=>_backupForm(true),
        'full-export'=>_backupForm(false,full:true),'full-restore'=>_backupForm(true,full:true),
        'full-restore-review'=>_fullRestoreReview(),
        'delete'=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(t('確定刪除此會員卡？此操作無法復原。')),_errorText(),
          FilledButton(onPressed:_busy?null:()=>_write(_cards!.where((c)=>c.id!=_selected!.id).toList()),child:Text(t('確認刪除'))),
          TextButton(onPressed:_busy?null:(){setState(()=>_mode='show');},child:Text(t('取消')))
        ]),
        _=>_list()
      }
    ]))));
}
