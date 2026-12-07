/// Wait for the OS authentication UI to relinquish focus. The caller must
/// already have obtained successful OS authentication. Two consecutive
/// resumed observations are required; an invalidated session is never reused.
Future<bool> waitForWalletForeground({
  required bool Function() isForeground,
  required bool Function() isCurrent,
  Future<void> Function(Duration)? delay,
  int attempts=26,
}) async {
  final pause=delay??(duration)=>Future<void>.delayed(duration);
  var consecutive=0;
  for(var i=0;i<attempts;i++){
    if(!isCurrent())return false;
    if(isForeground()){
      consecutive++;
      if(consecutive>=2)return true;
    }else{
      consecutive=0;
    }
    if(i+1<attempts)await pause(const Duration(milliseconds:200));
  }
  return false;
}
