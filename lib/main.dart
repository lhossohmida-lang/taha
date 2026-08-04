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
import 'firebase_options.dart';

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
  
  runApp(
    const ProviderScope(
      child: TahaBoutiqueApp(),
    ),
  );
}

class TahaBoutiqueApp extends ConsumerWidget {
  const TahaBoutiqueApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      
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
          child: child ?? const SizedBox(),
        );
      },
    );
  }
}
