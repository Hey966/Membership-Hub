import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:barcode_widget/barcode_widget.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const walletMaxCards=100;
const walletMaxBytes=512*1024;
const walletFormats=['Code128','Code39','EAN13','EAN8','QR Code'];
const walletColors=['default','teal','blue','plum','amber'];
const walletSymbols=['default','shop','cafe','star'];
Barcode walletBarcode(String format)=>switch(format){
  'Code128'=>Barcode.code128(),'Code39'=>Barcode.code39(),
  'EAN13'=>Barcode.ean13(),'EAN8'=>Barcode.ean8(),'QR Code'=>Barcode.qrCode(),
  _=>throw const FormatException('format')
};
bool validWalletBarcode(String format,String data){
  if(!walletFormats.contains(format)||data.isEmpty||data.length>(format=='QR Code'?256:48)||
     data.trim()!=data||RegExp(r'[\x00-\x1f\x7f]').hasMatch(data))return false;
  if(format=='EAN13'||format=='EAN8'){
    final length=format=='EAN13'?13:8;
    if(data.length!=length||!RegExp(r'^\d+$').hasMatch(data))return false;
    var sum=0;
    for(var i=length-2;i>=0;i--){
      sum+=int.parse(data[i])*((length-2-i).isEven?3:1);
    }
    if((10-sum%10)%10!=int.parse(data[length-1]))return false;
  }
  return walletBarcode(format).isValid(data);
}
class WalletCard {
  final String id,name,format,data,color,symbol;
  const WalletCard({required this.id,required this.name,required this.format,required this.data,this.color='default',this.symbol='default'});
  Map<String,String> toJson()=>{'id':id,'name':name,'format':format,'data':data,
    if(color!='default')'color':color,if(symbol!='default')'symbol':symbol};
  factory WalletCard.fromJson(Object? value){
    if(value is! Map||value.keys.any((key)=>!const {'id','name','format','data','color','symbol'}.contains(key)))throw const FormatException('card');
    final color=value.containsKey('color')?value['color']:'default';
    final symbol=value.containsKey('symbol')?value['symbol']:'default';
    if(color is! String||!walletColors.contains(color)||symbol is! String||!walletSymbols.contains(symbol))throw const FormatException('style');
    final id=value['id'],name=value['name'],format=value['format'],data=value['data'];
    if(id is! String||!RegExp(r'^[a-f0-9]{32}$').hasMatch(id)||name is! String||name.trim().isEmpty||name.length>80||
       format is! String||data is! String||!validWalletBarcode(format,data))throw const FormatException('card');
    return WalletCard(id:id,name:name.trim(),format:format,data:data,color:color,symbol:symbol);
  }
  static String newId(){
    final r=Random.secure();
    return List.generate(16,(_)=>r.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
  }
}
bool hasDuplicateWalletCode(Iterable<WalletCard> cards,WalletCard candidate)=>cards.any(
  (card)=>card.id!=candidate.id&&card.format==candidate.format&&card.data==candidate.data,
);
String encodeWallet(List<WalletCard> cards)=>jsonEncode(cards.map((c)=>c.toJson()).toList());
List<WalletCard> decodeWallet(String raw){
  if(utf8.encode(raw).length>walletMaxBytes)throw const FormatException('size');
  final json=jsonDecode(raw);
  if(json is! List||json.length>walletMaxCards)throw const FormatException('list');
  final cards=json.map(WalletCard.fromJson).toList();
  if(cards.map((c)=>c.id).toSet().length!=cards.length)throw const FormatException('duplicate');
  return cards;
}
class WalletStore {
  static const storage=FlutterSecureStorage(aOptions:AndroidOptions(resetOnError:false),iOptions:IOSOptions(accessibility:KeychainAccessibility.unlocked_this_device));
  static const key='membership_wallet_v1';
  Future<List<WalletCard>> read() async {
    final value=await storage.read(key:key);
    if(value==null)return [];
    if(value.startsWith('['))return decodeWallet(value);
    final envelope=jsonDecode(value);
    if(envelope is! Map||envelope['restore'] is! String)throw const FormatException('wallet envelope');
    return decodeWallet(jsonEncode(envelope['cards']));
  }
  Future<String?> restoreId() async {
    final value=await storage.read(key:key);
    if(value==null||value.startsWith('['))return null;
    final envelope=jsonDecode(value);
    if(envelope is! Map||envelope['restore'] is! String)throw const FormatException('wallet envelope');
    return envelope['restore'] as String;
  }
  Future<void> write(List<WalletCard> cards,{String? restoreId}) async {
    final raw=encodeWallet(cards);decodeWallet(raw);
    await storage.write(key:key,value:restoreId==null?raw:
      jsonEncode({'restore':restoreId,'cards':jsonDecode(raw)}));
  }
}
class WalletBackup {
  static const rounds=BackupEncryption.rounds;
  static const _tag='membership-hub-wallet-v1';
  static Future<Uint8List> encrypt(List<WalletCard> cards,String password) async {
    final raw=encodeWallet(cards);decodeWallet(raw);
    return BackupEncryption.encrypt(raw,password,tag:_tag,limit:walletMaxBytes);
  }
  static Future<List<WalletCard>> decrypt(Uint8List bytes,String password) async =>
    decodeWallet(await BackupEncryption.decrypt(bytes,password,tag:_tag,limit:walletMaxBytes));
}
class BackupEncryption {
  static const rounds=600000;
  static final _cipher=AesGcm.with256bits();
  static final _kdf=Pbkdf2(macAlgorithm:Hmac.sha256(),iterations:rounds,bits:256);
  static List<int> _random(int length){final r=Random.secure();return List.generate(length,(_)=>r.nextInt(256));}
  static void _password(String password){
    if(password.length<12||password.length>128)throw const FormatException('password');
  }
  static Future<Uint8List> encrypt(String raw,String password,{required String tag,required int limit}) async {
    _password(password);
    final plain=utf8.encode(raw);
    if(plain.length>limit*3~/4)throw const FormatException('size');
    final salt=_random(16);
    final secret=await _kdf.deriveKeyFromPassword(password:password,nonce:salt);
    final box=await _cipher.encrypt(plain,secretKey:secret,nonce:_random(12),aad:utf8.encode(tag));
    final bytes=Uint8List.fromList(utf8.encode(jsonEncode({
      'format':tag,'rounds':rounds,'salt':base64Encode(salt),'nonce':base64Encode(box.nonce),
      'ciphertext':base64Encode(box.cipherText),'mac':base64Encode(box.mac.bytes)
    })));
    if(bytes.length>limit)throw const FormatException('size');
    return bytes;
  }
  static Future<String> decrypt(Uint8List bytes,String password,{required String tag,required int limit}) async {
    _password(password);
    if(bytes.isEmpty||bytes.length>limit)throw const FormatException('size');
    final j=jsonDecode(utf8.decode(bytes));
    if(j is! Map||j.length!=6||j['format']!=tag||j['rounds']!=rounds)throw const FormatException('format');
    List<int> field(String name,int max,{int? exact}){
      final s=j[name];
      if(s is! String||s.length>max*2)throw const FormatException('field');
      final b=base64Decode(s);
      if(b.length>max||(exact!=null&&b.length!=exact))throw const FormatException('field');
      return b;
    }
    final salt=field('salt',16,exact:16),nonce=field('nonce',12,exact:12);
    final ct=field('ciphertext',limit),mac=field('mac',16,exact:16);
    final secret=await _kdf.deriveKeyFromPassword(password:password,nonce:salt);
    final raw=await _cipher.decrypt(SecretBox(ct,nonce:nonce,mac:Mac(mac)),secretKey:secret,aad:utf8.encode(tag));
    return utf8.decode(raw);
  }
}
