import 'package:flutter_test/flutter_test.dart';
import 'package:membership_hub/update_service.dart';
void main(){
  test('source version is parsed separately from published release',(){
    final v=UpdateService.parseSourceVersion('name: membership_hub\nversion: 0.3.4+7\n');
    expect(v.version,'0.3.4');expect(v.build,7);
    expect(()=>UpdateService.parseSourceVersion('version: invalid'),throwsFormatException);
  });
  final json={'version':'0.2.0','build':2,'notes':'test','androidSha256':List.filled(64,'a').join(),
    'androidUrl':'https://github.com/Hey966/Membership-Hub/releases/download/v0.2.0/Membership-Hub.apk'};
  const page='https://github.com/Hey966/Membership-Hub/releases/tag/v0.2.0';
  test('build number comparison',(){final r=ReleaseInfo.parse(json,'v0.2.0',page);expect(r.newerThan(1),true);expect(r.newerThan(2),false);expect(r.newerThan(3),false);});
  test('reject foreign URL',(){expect(()=>ReleaseInfo.parse({...json,'androidUrl':'https://example.org/a.apk'},'v0.2.0',page),throwsFormatException);});
  test('reject missing checksum',(){expect(()=>ReleaseInfo.parse({...json,'androidSha256':''},'v0.2.0',page),throwsFormatException);});
}
