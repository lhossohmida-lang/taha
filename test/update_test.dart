import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/core/constants/app_constants.dart';
import 'package:taha_boutique/shared/services/update_service.dart';

Map<String, dynamic> _release(String tag,
        {String? digest = 'sha256:abc', String? url}) =>
    {
      'tag_name': tag,
      'assets': [
        {
          'name': 'TahaBoutique_Setup.exe',
          'browser_download_url': url ??
              'https://github.com/${AppConstants.updateRepo}/releases/download/$tag/TahaBoutique_Setup.exe',
          'digest': digest,
          'size': 10,
        }
      ],
    };

UpdateInfo? _parse(Map<String, dynamic> json) =>
    parseRelease(json, current: '1.1.0', suffix: '.exe');

void main() {
  test('مقارنة الإصدارات رقمية لا نصية', () {
    expect(isNewerVersion('1.10.0', '1.9.0'), isTrue);
    expect(isNewerVersion('1.1.0', '1.1.0'), isFalse);
    expect(isNewerVersion('1.0.9', '1.1.0'), isFalse);
  });

  test('إصدار أحدث يُقبل', () {
    expect(_parse(_release('v1.2.0'))?.version, '1.2.0');
    expect(_parse(_release('v1.1.0')), isNull);
  });

  test('يُرفض ملف بلا بصمة أو من مكان آخر', () {
    expect(_parse(_release('v1.2.0', digest: null)), isNull);
    expect(_parse(_release('v1.2.0', url: 'https://example.com/a.exe')), isNull);
  });

  test('إصدار التطبيق يطابق pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: ${AppConstants.appVersion}+'));
  });
}
