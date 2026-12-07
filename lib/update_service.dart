import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'build_profile.dart';

class ReleaseInfo {
  final String version, notes, apkUrl, sha256, page;
  final int build;
  const ReleaseInfo({required this.version,required this.build,required this.notes,required this.apkUrl,required this.sha256,required this.page});
  factory ReleaseInfo.parse(Map<String,dynamic> m,String tag,String page) {
    final version=m['version'] as String, build=m['build'] as int;
    final hash=m['androidSha256'] as String, url=m['androidUrl'] as String;
    if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) || build<1 || tag!='v$version' ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash) ||
        url!='https://github.com/Hey966/Membership-Hub/releases/download/$tag/Membership-Hub.apk' ||
        page!='https://github.com/Hey966/Membership-Hub/releases/tag/$tag') {
      throw const FormatException('Invalid release');
    }
    return ReleaseInfo(version:version,build:build,notes:(m['notes'] as String? ?? '').trim(),
      apkUrl:url,sha256:hash,page:page);
  }
  bool newerThan(int installedBuild)=>build>installedBuild;
}

class UpdateService {
  static const channel=MethodChannel('membership_hub/launcher');
  static const api='https://api.github.com/repos/Hey966/Membership-Hub/releases/latest';
  static Future<PackageInfo> installed()=>PackageInfo.fromPlatform();
  // Source version is informational only: never use it as an installable release.
  static ({String version, int build}) parseSourceVersion(String text) {
    final match=RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$',multiLine:true).firstMatch(text);
    if(match==null)throw const FormatException('Invalid source version');
    return (version:match.group(1)!,build:int.parse(match.group(2)!));
  }
  static Future<({String version, int build})> sourceVersion() async {
    if(storeBuild)throw UnsupportedError('Store updates only');
    final uri=Uri.parse('https://raw.githubusercontent.com/Hey966/Membership-Hub/main/pubspec.yaml')
      .replace(queryParameters:{'t':DateTime.now().millisecondsSinceEpoch.toString()});
    final r=await http.get(uri,headers:{'Cache-Control':'no-cache'}).timeout(const Duration(seconds:12));
    if(r.statusCode!=200||r.bodyBytes.length>64000)throw const HttpException('Source lookup failed');
    return parseSourceVersion(utf8.decode(r.bodyBytes));
  }
  static Future<ReleaseInfo?> latest() async {
    if(storeBuild)return null;
    final r=await http.get(Uri.parse(api),headers:{'Accept':'application/vnd.github+json'}).timeout(const Duration(seconds:12));
    if(r.statusCode==404)return null;
    if(r.statusCode!=200)throw const HttpException('Release lookup failed');
    final j=jsonDecode(r.body) as Map<String,dynamic>;
    if(j['draft']==true||j['prerelease']==true)return null;
    final tag=j['tag_name'] as String;
    if(!RegExp(r'^v\d+\.\d+\.\d+$').hasMatch(tag))throw const FormatException('Invalid tag');
    final assets=(j['assets'] as List).cast<Map<String,dynamic>>();
    String asset(String name) {
      final expected='https://github.com/Hey966/Membership-Hub/releases/download/$tag/$name';
      if(!assets.any((a)=>a['name']==name&&a['browser_download_url']==expected))throw const FormatException('Missing asset');
      return expected;
    }
    final manifest=asset('update.json');
    asset('Membership-Hub.apk');
    asset('Membership-Hub-iOS-unsigned.zip');
    final response=await http.get(Uri.parse(manifest)).timeout(const Duration(seconds:15));
    if(response.statusCode!=200||response.bodyBytes.length>64000)throw const FormatException('Invalid manifest');
    return ReleaseInfo.parse(jsonDecode(utf8.decode(response.bodyBytes)) as Map<String,dynamic>,tag,j['html_url'] as String);
  }
  static Future<bool> canInstall() async => !storeBuild&&(await channel.invokeMethod<bool>('canInstallUpdates')??false);
  static Future<void> requestPermission() async {if(storeBuild)return;await channel.invokeMethod<void>('requestInstallPermission');}
  static Future<void> downloadAndInstall(ReleaseInfo release,void Function(double?) progress) async {
    if(storeBuild)throw UnsupportedError('Store updates only');
    final dir=await getTemporaryDirectory();
    final file=File('${dir.path}/membership-update.apk');
    final client=http.Client();
    IOSink? sink;
    var verified=false;
    try {
      final req=http.Request('GET',Uri.parse(release.apkUrl));
      final response=await client.send(req).timeout(const Duration(seconds:30));
      if(response.statusCode!=200)throw const HttpException('Download failed');
      final size=response.contentLength;
      const maxSize=250*1024*1024;
      if(size!=null&&(size<=0||size>maxSize))throw const FormatException('Invalid size');
      sink=file.openWrite();
      var received=0;
      await for(final chunk in response.stream.timeout(const Duration(seconds:40))){
        received+=chunk.length;
        if(received>maxSize)throw const FormatException('Too large');
        sink.add(chunk);
        progress(size==null?null:received/size);
      }
      await sink.flush();await sink.close();sink=null;
      if(size!=null&&received!=size)throw const FormatException('Incomplete download');
      final digest=await sha256.bind(file.openRead()).first;
      if(digest.toString()!=release.sha256)throw const FormatException('SHA-256 mismatch');
      verified=true;
      final opened=await channel.invokeMethod<bool>('installUpdate',file.path);
      if(opened!=true)throw const FileSystemException('Installer unavailable');
    } finally {
      await sink?.close();client.close();
      if(!verified&&await file.exists())await file.delete();
    }
  }
}
