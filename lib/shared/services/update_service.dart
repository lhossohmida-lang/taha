import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';

class UpdateInfo {
  final String version;
  final String url;
  final String sha256Hex;
  final int size;

  const UpdateInfo({
    required this.version,
    required this.url,
    required this.sha256Hex,
    required this.size,
  });
}

/// هل [remote] أحدث من [current]؟ (أرقام مفصولة بنقاط)
bool isNewerVersion(String remote, String current) {
  List<int> parts(String v) =>
      v.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final a = parts(remote);
  final b = parts(current);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

/// يقرأ ردّ GitHub عن آخر إصدار. يرجع null إن لم يكن هناك ما يُثبَّت.
///
/// لا يُقبل ملف بلا بصمة SHA-256 ولا من خارج صفحة إصدارات مستودعنا، لأن ما
/// يُنزَّل هنا **يُنفَّذ** على حاسوب المحل.
UpdateInfo? parseRelease(
  Map<String, dynamic> json, {
  required String current,
  required String suffix,
  String repo = AppConstants.updateRepo,
}) {
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final version = '${json['tag_name']}'.replaceFirst(RegExp('^v'), '');
  if (!isNewerVersion(version, current)) return null;

  for (final asset in (json['assets'] as List? ?? const [])) {
    final name = '${asset['name']}';
    final url = '${asset['browser_download_url']}';
    final digest = '${asset['digest']}';
    if (!name.endsWith(suffix)) continue;
    if (!url.startsWith('https://github.com/$repo/releases/download/')) {
      continue;
    }
    if (!digest.startsWith('sha256:')) continue;
    return UpdateInfo(
      version: version,
      url: url,
      sha256Hex: digest.substring(7),
      size: (asset['size'] as num? ?? 0).toInt(),
    );
  }
  return null;
}

class UpdateService {
  static String? get _suffix {
    if (kIsWeb) return null;
    if (Platform.isWindows) return '.exe';
    if (Platform.isAndroid) return '.apk';
    return null;
  }

  /// هل لهذا النظام مثبّت ننزّله؟
  static bool get supported => _suffix != null;

  /// null = لا تحديث. يرمي خطأً إن تعذّر الاتصال، ليراه من طلب الفحص.
  static Future<UpdateInfo?> fetch() async {
    final suffix = _suffix;
    if (suffix == null) return null;
    final response = await http.get(
      Uri.parse(
          'https://api.github.com/repos/${AppConstants.updateRepo}/releases/latest'),
      headers: const {'Accept': 'application/vnd.github+json'},
    ).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode}');
    }
    return parseRelease(
      jsonDecode(response.body) as Map<String, dynamic>,
      current: AppConstants.appVersion,
      suffix: suffix,
    );
  }

  /// ينزّل المثبّت ويتحقّق من بصمته.
  static Future<File> download(
      UpdateInfo info, void Function(double) onProgress) async {
    final dir = await Directory.systemTemp.createTemp('taha_update');
    final file = File('${dir.path}${Platform.pathSeparator}setup.exe');
    final client = http.Client();
    try {
      final response =
          await client.send(http.Request('GET', Uri.parse(info.url)));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final sink = file.openWrite();
      var received = 0;
      try {
        await for (final chunk
            in response.stream.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          received += chunk.length;
          if (info.size > 0) onProgress(received / info.size);
        }
      } finally {
        await sink.close();
      }
    } finally {
      client.close();
    }
    final actual = await sha256.bind(file.openRead()).first;
    if (actual.toString() != info.sha256Hex) {
      await file.delete();
      throw const FormatException('بصمة الملف لا تطابق — أُلغي التحديث');
    }
    return file;
  }

  /// ويندوز: مثبّت صامت يغلق التطبيق ويعيد تشغيله.
  static Future<Never> installWindows(File setup) async {
    await Process.start(
      setup.path,
      ['/SILENT', '/SUPPRESSMSGBOXES', '/CLOSEAPPLICATIONS', '/NORESTART'],
      mode: ProcessStartMode.detached,
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    exit(0);
  }

  /// المتصفّح ينزّل الملف: طريق أندرويد، ومخرج ويندوز إن تعذّر التنزيل هنا.
  static Future<void> openInBrowser(UpdateInfo info) =>
      launchUrl(Uri.parse(info.url), mode: LaunchMode.externalApplication);
}
