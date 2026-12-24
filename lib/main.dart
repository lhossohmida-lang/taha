import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'core/constants/app_constants.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'firebase_options.dart';
import 'shared/services/print_queue_service.dart';
import 'shared/services/google_code_scanner.dart';
import 'shared/widgets/app_lock_screen.dart';
import 'features/employees/data/employee_repository.dart';
import 'shared/services/badge_scan.dart';
import 'shared/services/device_mode.dart';
import 'shared/services/enter_confirm.dart';
import 'shared/services/receipt_open.dart';
import 'shared/services/scan_digits.dart';
import 'shared/utils/receipt_code.dart';
import 'shared/services/update_controller.dart';
import 'shared/services/update_service.dart';
import 'shared/widgets/update_card.dart';
import 'features/settings/data/print_design_repository.dart';
import 'features/customers/presentation/providers/customer_provider.dart';
import 'features/sms/data/sms_repository.dart';
import 'features/sms/data/sms_sender.dart';
import 'features/sms/domain/sms_models.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    
    // Enable Firestore offline persistence (cache everything locally)
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );

    // Keep Auth session persistent across app restarts (Web)
    if (kIsWeb) {
      await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
    }
  } catch (e, stackTrace) {
    debugPrint('Firebase initialization error: $e\n$stackTrace');
  }
  
  // فحص توفّر ماسح جوجل في الخلفية، فلا يتأخّر أول مسح.
  unawaited(GoogleCodeScanner.warmUp());

  // دور هذا الجهاز يُقرأ قبل أول رسم حتى لا يظهر للكاشير ما ليس له.
  final deviceMode = await DeviceMode.load();

  runApp(
    ProviderScope(
      overrides: [
        deviceModeProvider
            .overrideWith(() => DeviceModeNotifier(deviceMode)),
      ],
      child: const TahaBoutiqueApp(),
    ),
  );
}

class TahaBoutiqueApp extends ConsumerStatefulWidget {
  const TahaBoutiqueApp({super.key});

  @override
  ConsumerState<TahaBoutiqueApp> createState() => _TahaBoutiqueAppState();
}

class _TahaBoutiqueAppState extends ConsumerState<TahaBoutiqueApp> {
  /// المحل الذي شُغّل عليه عامل الطباعة، حتى لا نُعيد تشغيله كل إعادة رسم.
  String? _printWorkerStore;

  /// هل فُتح قفل التطبيق في هذا التشغيل؟ لا يُحفظ عمداً: كل تشغيل يسأل.
  bool _appUnlocked = false;

  /// بطاقات العمال تُقرأ من أي شاشة، حتى من شاشة القفل.
  late final BadgeScanListener _badges = BadgeScanListener(
    employees: () {
      final storeId = ref.read(storeIdProvider);
      if (storeId == null || storeId.isEmpty) return const [];
      return ref.read(employeesListProvider).value ?? const [];
    },
    storeId: () => ref.read(storeIdProvider),
    // باركود آخر الوصل يُمسح من أي شاشة (لا من شاشة القفل).
    onOtherScan: (raw) {
      final prefix = ReceiptCode.decode(raw);
      if (prefix == null || !_appUnlocked) return false;
      openReceipt(ref, prefix);
      return true;
    },
  );

  /// الهاتف المرسل يبقى حيّاً بعد إغلاق التطبيق: فتحه من جديد يسأل عن القفل
  /// كأي تشغيل.
  late final AppLifecycleListener _lifecycle;

  /// يحوّل ما يكتبه قارئ الباركود إلى أرقام في كل الخانات.
  final _scanDigits = ScanDigitsListener();

  /// Enter يؤكّد أي نافذة منبثقة.
  final _enter = EnterConfirmListener();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onDetach: () {
        if (mounted) setState(() => _appUnlocked = false);
      },
    );
    // قبل البقية: يصحّح الخانة قبل أن يصلها Enter.
    _scanDigits.attach();
    _badges.attach();
    _enter.attach();
    // الفحص من هنا لا من شاشة القفل: يستمر بعد فتحها.
    updateController.isLocked = () => !_appUnlocked;
    if (!kDebugMode && UpdateService.supported) updateController.start();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _scanDigits.detach();
    _badges.detach();
    _enter.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storeId = ref.watch(storeIdProvider);
    if (storeId != null && storeId.isNotEmpty) {
      // نُبقي قائمة العمال محمّلة لقارئ البطاقات.
      ref.listen(employeesListProvider, (_, _) {});
      // وتصميم الوصل والتيكت جاهز قبل أول طباعة.
      ref.listen(printDesignProvider, (_, _) {});
      // أرقام الزبائن جاهزة لرسائل الدفعات والعربون.
      ref.listen(customersProvider, (_, _) {});
      // الرسائل التلقائية: هذا الهاتف يرسل إن كان هو المختار في الإعدادات.
      ref.listen<AsyncValue<SmsSettings>>(smsSettingsProvider, (_, next) {
        final s = next.value;
        if (s != null) unawaited(ref.read(smsSenderProvider).sync(s));
      });
      // sync لا يعيد التشغيل إن كان شغّالاً، فاستدعاؤه مع كل رسم آمن.
      final sms = ref.read(smsSettingsProvider).value;
      if (sms != null) unawaited(ref.read(smsSenderProvider).sync(sms));
    }

    // قفل التطبيق يسبق كل شيء — قبل الموجّه وقبل أي بيانات.
    if (!_appUnlocked) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: appMessengerKey,
        theme: AppTheme.lightTheme,
        locale: const Locale('ar', 'AE'),
        supportedLocales: const [Locale('ar', 'AE')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: AppLockScreen(
          onUnlocked: () => setState(() => _appUnlocked = true),
        ),
      );
    }

    // الحاسوب هو من يطبع: نشغّل عامل طابور الطباعة بمجرّد معرفة المحل،
    // فيلتقط أوامر الطباعة القادمة من الهاتف ويطبعها على طابعته.
    // حاسوب الكاشير لا يستقبل أوامر طباعة الهاتف: تُطبع على الرئيسي.
    final printStore = ref.watch(deviceModeProvider).isCashier ? null : storeId;
    if (isPrintHost && printStore != _printWorkerStore) {
      _printWorkerStore = printStore;
      final worker = ref.read(printQueueWorkerProvider);
      if (printStore == null || printStore.isEmpty) {
        worker.dispose();
      } else {
        worker.start();
      }
    }

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: appMessengerKey,
      
      // Theme
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.lightTheme,
      // الواجهة مصمّمة للوضع الفاتح (زجاج أبيض + كتابة داكنة). لو تركناها
      // على وضع النظام يصبح الهاتف (الوضع الليلي) بكتابة بيضاء والحاسوب
      // بكتابة سوداء، أي شكلان مختلفان لنفس التطبيق.
      themeMode: ThemeMode.light,
      
      // Routing
      routerConfig: ref.watch(appRouterProvider),
      
      // Localization (RTL Arabic Support)
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ar', 'AE'), // Arabic
      ],
      locale: const Locale('ar', 'AE'), // Default to Arabic
      
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0A0D14) : AppTheme.backgroundColor,
            image: DecorationImage(
              image: const AssetImage('assets/images/logo_bg2.png'),
              fit: BoxFit.contain,
              opacity: 0.3, // increased opacity so it's clearly visible
            ),
          ),
          child: UpdateFrame(child: child ?? const SizedBox()),
        );
      },
    );
  }
}
