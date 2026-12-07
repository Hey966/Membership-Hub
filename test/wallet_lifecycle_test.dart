import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/wallet_lifecycle.dart';

void main(){
  test('waits for delayed foreground after successful authentication',() async {
    var tick=0;
    final ready=await waitForWalletForeground(
      isForeground:()=>tick>=3,isCurrent:()=>true,
      delay:(_) async {tick++;},
    );
    expect(ready,isTrue);
    expect(tick,4);
  });
  test('rejects a temporary foreground transition',() async {
    var tick=0;
    final ready=await waitForWalletForeground(
      isForeground:()=>tick==1||tick>=4,isCurrent:()=>true,
      delay:(_) async {tick++;},
    );
    expect(ready,isTrue);
    expect(tick,5);
  });
  test('never unlocks while backgrounded or after timeout',() async {
    final ready=await waitForWalletForeground(
      isForeground:()=>false,isCurrent:()=>true,
      delay:(_) async {},attempts:3,
    );
    expect(ready,isFalse);
  });
  test('invalidated session cannot unlock',() async {
    var active=true;
    final ready=await waitForWalletForeground(
      isForeground:()=>true,isCurrent:()=>active,
      delay:(_) async {active=false;},
    );
    expect(ready,isFalse);
  });
}
