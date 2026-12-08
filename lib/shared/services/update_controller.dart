import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'update_service.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  downloading,
  ready,
  installing,
  failed,
}

/// حالة التحديث للتطبيق كله.
///
/// كانت تعيش داخل بطاقة شاشة القفل، فمن فتح القفل قبل اكتمال التنزيل لم يرَ
/// تحديثاً ولم يُثبَّت له شيء. الآن يستمر التنزيل بعد الفتح ويظهر شريط أعلى
/// كل شاشة حتى يُثبَّت.
class UpdateController extends ChangeNotifier {
  UpdateController({
    Future<UpdateInfo?> Function() fetch = UpdateService.fetch,
    Future<File> Function(UpdateInfo, void Function(double)) download =
        UpdateService.download,
    Future<void> Function(UpdateInfo, File?) install = _installHere,
    bool? windows,
  })  : _fetch = fetch,
        _download = download,
        _install = install,
        isWindows = windows ?? (!kIsWeb && Platform.isWindows);

  final Future<UpdateInfo?> Function() _fetch;
  final Future<File> Function(UpdateInfo, void Function(double)) _download;
  final Future<void> Function(UpdateInfo, File?) _install;

  /// ويندوز يُنزّل ويثبّت بنفسه؛ غيره يُسلَّم للمتصفّح.
  final bool isWindows;

  static const _kTried = 'update.autoTried';
  static const interval = Duration(minutes: 30);

  UpdatePhase phase = UpdatePhase.idle;
  UpdateInfo? info;
  double progress = 0;
  String? error;
  bool dismissed = false;

  /// هل شاشة القفل ظاهرة؟ عندها يثبَّت وحده دون أن يقطع بيعة.
  bool Function() isLocked = () => false;

  File? _file;
  bool _busy = false;
  Timer? _timer;

  /// هل يوجد ما يُعرض على صاحب المحل؟
  bool get visible =>
      !dismissed &&
      info != null &&
      const [
        UpdatePhase.downloading,
        UpdatePhase.ready,
        UpdatePhase.installing,
        UpdatePhase.failed,
      ].contains(phase);

  /// يفحص الآن ثم كل [interval] ما دام التطبيق مفتوحاً.
  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(interval, (_) => check());
    check();
  }

  Future<void> check({bool manual = false}) async {
    if (_busy) return;
    _busy = true;
    if (manual) dismissed = false;
    try {
      final hadReady = phase == UpdatePhase.ready;
      if (!hadReady) _set(UpdatePhase.checking);

      final UpdateInfo? found;
      try {
        found = await _fetch();
      } catch (e) {
        error = 'تعذّر الاتصال: $e';
        // تحديث نُزّل من قبل يبقى جاهزاً ولو انقطعت الشبكة.
        _set(hadReady ? UpdatePhase.ready : UpdatePhase.failed);
        return;
      }

      if (found == null) {
        info = null;
        _file = null;
        _set(UpdatePhase.upToDate);
        return;
      }
      if (found.version != info?.version) {
        _file = null;
        progress = 0;
        dismissed = false;
      }
      info = found;
      error = null;

      if (isWindows && _file == null) {
        _set(UpdatePhase.downloading);
        _file = await _download(found, (p) {
          // إشعار عند كل 1% لا عند كل دفعة بيانات.
          if (p - progress < 0.01 && p < 1) return;
          progress = p;
          notifyListeners();
        });
      }
      _set(UpdatePhase.ready);
      await _autoInstall();
    } catch (e) {
      error = '$e';
      _set(UpdatePhase.failed);
    } finally {
      _busy = false;
    }
  }

  Future<void> install() async {
    final target = info;
    if (target == null || phase == UpdatePhase.installing) return;
    _set(UpdatePhase.installing);
    try {
      // على ويندوز يُغلق التطبيق هنا ولا نعود.
      await _install(target, _file);
      _set(UpdatePhase.ready);
    } catch (e) {
      error = '$e';
      _set(UpdatePhase.failed);
    }
  }

  void dismiss() {
    dismissed = true;
    notifyListeners();
  }

  Future<void> _autoInstall() async {
    if (!isWindows || dismissed || !isLocked()) return;
    final version = info!.version;
    final prefs = await SharedPreferences.getInstance();
    // جُرّب هذا الإصدار ولم يتغيّر شيء (رُفض إذن ويندوز مثلاً): لا نغلق
    // التطبيق مع كل تشغيل، بل نترك زر «تثبيت الآن».
    if (prefs.getString(_kTried) == version) return;
    await prefs.setString(_kTried, version);
    if (dismissed || !isLocked()) return;
    await install();
  }

  void _set(UpdatePhase next) {
    phase = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static Future<void> _installHere(UpdateInfo info, File? file) async {
    if (!kIsWeb && Platform.isWindows && file != null) {
      await UpdateService.installWindows(file);
    }
    await UpdateService.openInBrowser(info);
  }
}

final updateController = UpdateController();
