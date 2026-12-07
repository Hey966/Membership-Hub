import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/wallet_data.dart';

void main(){
  final card=WalletCard.fromJson({'id':'0123456789abcdef0123456789abcdef','name':'測試卡','format':'Code128','data':'00123456'});
  test('round trip preserves leading zeros',(){
    expect(decodeWallet(encodeWallet([card])).single.data,'00123456');
  });
  test('rejects invalid checksums and duplicate identifiers',(){
    expect(()=>WalletCard.fromJson({...card.toJson(),'format':'EAN13','data':'4006381333932'}),throwsFormatException);
    expect(()=>decodeWallet(encodeWallet([card,card])),throwsFormatException);
  });
  test('rejects oversized or unknown records',(){
    expect(()=>WalletCard.fromJson({...card.toJson(),'format':'invalid'}),throwsFormatException);
    expect(()=>WalletCard.fromJson({...card.toJson(),'data':List.filled(49,'a').join()}),throwsFormatException);
  });
  test('backup round trip and authenticated corruption rejection',() async {
    const password='Test-backup-password-123';
    final bytes=await WalletBackup.encrypt([card],password);
    expect(utf8.decode(bytes),isNot(contains('00123456')));
    expect((await WalletBackup.decrypt(bytes,password)).single.toJson(),card.toJson());
    await expectLater(WalletBackup.decrypt(bytes,'wrong-password-123'),throwsA(anything));
    final altered=jsonDecode(utf8.decode(bytes)) as Map;
    final mac=base64Decode(altered['mac'] as String);mac[0]^=1;altered['mac']=base64Encode(mac);
    await expectLater(WalletBackup.decrypt(Uint8List.fromList(utf8.encode(jsonEncode(altered))),password),throwsA(anything));
  },timeout:const Timeout(Duration(minutes:3)));
}
