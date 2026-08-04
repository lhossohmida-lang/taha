import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // Custom colors derived from logo
  static const Color primary = Color(0xFFA2829F); // Soft Mauve/Purple
  static const Color primaryVariant = Color(0xFF8E6B7C);
  static const Color secondary = Color(0xFFC6A449); // Gold
  static const Color backgroundColor = Color(0xFFF9F7FA);
  static const Color surface = Colors.white;
  static const Color textPrimary = Color(0xFF4A3546); // Dark Purple for text
  static const Color textSecondary = Color(0xFF7A6B76);
  static const Color error = Color(0xFFE57373);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        secondary: secondary,
        surface: Colors.white.withOpacity(0.62),
        brightness: Brightness.light,
      ),
      textTheme: GoogleFonts.cairoTextTheme().apply(
        bodyColor: textPrimary,
        displayColor: textPrimary,
      ),
      // الخلفيات فاتحة، لذا يجب أن تكون العناوين والنصوص التوضيحية داكنة
      // وإلا صارت بيضاء على أبيض ولا تُقرأ.
      inputDecorationTheme: const InputDecorationTheme(
        labelStyle: TextStyle(color: textSecondary, fontWeight: FontWeight.bold),
        hintStyle: TextStyle(color: textSecondary),
        floatingLabelStyle: TextStyle(color: primary, fontWeight: FontWeight.bold),
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        iconTheme: IconThemeData(color: textPrimary),
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white.withOpacity(0.3),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withOpacity(0.65), width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 4,
          shadowColor: primary.withOpacity(0.32),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        secondary: secondary,
        brightness: Brightness.dark,
        surface: const Color(0xFF151C2E).withOpacity(0.8),
      ),
      textTheme: GoogleFonts.cairoTextTheme(ThemeData.dark().textTheme),
      inputDecorationTheme: const InputDecorationTheme(
        labelStyle: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        hintStyle: TextStyle(color: Colors.white70),
        floatingLabelStyle: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF151C2E).withOpacity(0.62),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withOpacity(0.06), width: 1),
        ),
      ),
    );
  }
}
