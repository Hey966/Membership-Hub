import 'dart:convert';

class Merchant {
  final String id, name, category, androidPackage, iosLink, line, web, source, verifiedAt, lineSource, iosStore, provider, note;
  final List<String> keywords, ocardCardNames;
  const Merchant({required this.id, required this.name, required this.category,
    this.keywords = const [], this.ocardCardNames = const [], this.androidPackage = '', this.iosLink = '',
    this.line = '', this.web = '', this.source = '', this.verifiedAt = '', this.lineSource = '', this.iosStore = '', this.provider = '', this.note = ''});
  factory Merchant.fromJson(Map<String, dynamic> j) {
    String s(String k) => (j[k] as String? ?? '').trim();
    final m = Merchant(id:s('id'), name:s('name'), category:s('category'),
      keywords:(j['keywords'] as List? ?? []).cast<String>(),
      ocardCardNames:(j['ocardCardNames'] as List? ?? []).cast<String>(),
      androidPackage:s('androidPackage'), iosLink:s('iosLink'), line:s('line'),
      web:s('web'), source:s('source'), verifiedAt:s('verifiedAt'), lineSource:s('lineSource'), iosStore:s('iosStore'), provider:s('provider'), note:s('note'));
    if (m.id.isEmpty || m.name.isEmpty || m.category.isEmpty ||
      (m.androidPackage.isNotEmpty && !RegExp(r'^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+$').hasMatch(m.androidPackage)) ||
      [m.iosLink,m.line,m.web,m.source,m.lineSource,m.iosStore].any((v)=>v.isNotEmpty && !validHttps(v)) ||
      (m.iosStore.isNotEmpty && !validAppleStore(m.iosStore)) ||
      [m.androidPackage,m.iosLink,m.iosStore,m.line,m.web].every((v)=>v.isEmpty)) {
      throw const FormatException('Invalid merchant');
    }
    return m;
  }
  Map<String,dynamic> toJson()=>{'id':id,'name':name,'category':category,'keywords':keywords,'ocardCardNames':ocardCardNames,
    'androidPackage':androidPackage,'iosLink':iosLink,'line':line,'web':web,'source':source,
    'verifiedAt':verifiedAt,'lineSource':lineSource,'iosStore':iosStore,'provider':provider,'note':note};
  static bool validHttps(String v) {
    final u=Uri.tryParse(v);
    return u!=null && u.scheme=='https' && u.host.isNotEmpty && u.userInfo.isEmpty;
  }
  static List<Merchant> decode(String value) {
    final raw=jsonDecode(value) as List;
    if(raw.length>10000) throw const FormatException('Catalog too large');
    final rows=raw.map((j)=>Merchant.fromJson(Map<String,dynamic>.from(j as Map))).toList();
    if(rows.map((m)=>m.id).toSet().length!=rows.length) throw const FormatException('Duplicate ID');
    return rows;
  }
  static bool validAppleStore(String value) {
    final u=Uri.tryParse(value);
    return validHttps(value)&&u!=null&&u.host=='apps.apple.com'&&RegExp(r'/id\d+$').hasMatch(u.path);
  }
  String get androidStore=>androidPackage.isEmpty?'':'https://play.google.com/store/apps/details?id=$androidPackage&gl=TW';
  bool get supportsOcardNavigation=>provider=='Ocard'&&id!='ocard'&&androidPackage=='com.ocard';
  // Only a brand-specific official Ocard invitation page is eligible for
  // automatic fallback. Generic websites, payment and coupon URLs are excluded.
  String get ocardJoinUrl {
    if(!supportsOcardNavigation||!validHttps(web))return '';
    final u=Uri.tryParse(web);
    if(u==null||u.host!='ocard.co'||u.hasPort||
        !RegExp(r'^/W/[A-Za-z0-9]+$').hasMatch(u.path)||
        u.queryParametersAll['m']?.length!=1||u.queryParameters['m']!='invite_page'||
        u.hasFragment)return '';
    return web;
  }
  List<String> get navigationNames=>supportsOcardNavigation
    ? <String>{...ocardCardNames,name}.map((s)=>s.trim()).where((s)=>s.isNotEmpty&&s.length<=100).take(8).toList()
    : const <String>[];
  bool get hasApp=>androidPackage.isNotEmpty||iosLink.isNotEmpty||iosStore.isNotEmpty;
  String get kinds=>[if(hasApp)(provider.isNotEmpty&&provider!='LINE'?provider:'APP'),if(line.isNotEmpty)'LINE',if(web.isNotEmpty)'網頁'].join(' / ');
  static String normalize(String s)=>s.toLowerCase().replaceAll(RegExp(r'[\s\-_/・]+'),'');
  String get routeLabel=>supportsOcardNavigation?'Ocard 會員卡':provider=='Ocard'?'Ocard':hasApp?(provider.isNotEmpty?provider:'商家 APP'):line.isNotEmpty?'LINE 會員':'會員網頁';
  bool matchesRoute(String filter)=>filter=='全部'||(filter=='Ocard'&&provider=='Ocard')||
    (filter=='APP'&&hasApp&&provider!='Ocard')||(filter=='LINE'&&line.isNotEmpty)||(filter=='網頁'&&web.isNotEmpty);
  int searchScore(String q) {
    final k=normalize(q);
    if(k.isEmpty)return 0;
    final n=normalize(name), aliases=keywords.map(normalize).toList();
    if(n==k)return 1000;
    if(aliases.contains(k))return 900;
    if(n.startsWith(k))return 800;
    if(n.contains(k))return 700;
    if(aliases.any((w)=>w.startsWith(k)))return 600;
    if(aliases.any((w)=>w.contains(k)))return 500;
    if([category,provider,...ocardCardNames].map(normalize).any((w)=>w.contains(k)))return 400;
    if(k.length>=3&&[n,...aliases].any((w)=>(w.length-k.length).abs()<=1&&distance(w,k)<=1))return 100;
    return -1;
  }
  bool matches(String q)=>searchScore(q)>=0;
  static int distance(String a,String b) {
    var prev=List<int>.generate(b.length+1,(i)=>i);
    for(var i=1;i<=a.length;i++){
      final next=[i];
      for(var j=1;j<=b.length;j++){
        final x=prev[j]+1, y=next[j-1]+1,z=prev[j-1]+(a[i-1]==b[j-1]?0:1);
        next.add([x,y,z].reduce((a,b)=>a<b?a:b));
      }
      prev=next;
    }
    return prev.last;
  }
}
