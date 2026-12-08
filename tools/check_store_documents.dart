import 'dart:io';

import '../lib/store_links.dart';

// Drafts in backend/public mark unfinished fields like this. Never submit them.
const draftMarker = '【待填';

Future<void> main() async {
  final directory = await Directory.systemTemp.createTemp('store-documents');
  try {
    await checkDocuments(File('${directory.path}/page.html'));
  } finally {
    await directory.delete(recursive: true);
  }
}

Future<void> checkDocuments(File page) async {
  for (final variable in [
    'PRIVACY_POLICY_URL',
    'TERMS_OF_SERVICE_URL',
    'SUPPORT_URL',
  ]) {
    final url = publicSupportLink(Platform.environment[variable] ?? '');
    if (url == null) {
      stderr.writeln('$variable must be a public HTTPS URL.');
      exitCode = 1;
      continue;
    }

    final response = await Process.run('curl', [
      '--disable',
      '--silent',
      '--globoff',
      '--fail',
      '--location',
      '--max-redirs',
      '4',
      '--max-time',
      '20',
      '--proto',
      '=https',
      '--proto-redir',
      '=https',
      '--output',
      page.path,
      '--write-out',
      '%{http_code}\n%{content_type}\n%{url_effective}',
      '--',
      url,
    ]);
    final result = (response.stdout as String).split('\n');
    if (response.exitCode != 0 ||
        result.length != 3 ||
        result[0] != '200' ||
        !{
          'text/html',
          'application/xhtml+xml',
        }.contains(result[1].split(';').first.trim().toLowerCase()) ||
        publicSupportLink(result[2]) == null) {
      stderr.writeln('$variable must return a public HTTPS web page.');
      exitCode = 1;
      continue;
    }

    if ((await page.readAsString()).contains(draftMarker)) {
      stderr.writeln(
        '$variable still has unfinished draft fields ($draftMarker…).',
      );
      exitCode = 1;
      continue;
    }

    stdout.writeln('$variable is reachable.');
  }
}
