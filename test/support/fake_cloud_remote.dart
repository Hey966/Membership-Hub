import 'dart:typed_data';

import 'package:membership_hub/cloud_backup.dart';

/// An in-memory backend with the same revision rule the real one must keep.
class FakeCloudRemote implements CloudBackupRemote {
  RemoteBackup? stored;
  int _lastRevision = 0;
  int puts = 0;

  @override
  Future<RemoteBackup?> fetch() async => stored;

  @override
  Future<int> put(Uint8List bytes,{required int? expectedRevision,required String deviceLabel}) async {
    if (stored?.revision != expectedRevision) throw CloudBackupConflict(stored?.revision ?? 0);
    puts++;
    final revision = ++_lastRevision;
    stored = (bytes:Uint8List.fromList(bytes),revision:revision,updatedAt:DateTime.utc(2026,12,8),deviceLabel:deviceLabel);
    return revision;
  }

  @override
  Future<void> delete() async => stored = null;
}
