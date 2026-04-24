// lib/ui/theme/app_theme.dart
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  static const Color primary        = Color(0xFF1A6B3A);
  static const Color primaryLight   = Color(0xFFE8F5EE);
  static const Color primaryDark    = Color(0xFF145530);

  static const Color surface        = Color(0xFFF5F5F5);
  static const Color cardBg         = Colors.white;
  static const Color cartBg         = Color(0xFF1C1C1E);
  static const Color cartSurface    = Color(0xFF2C2C2E);
  static const Color cartBorder     = Color(0xFF3A3A3C);

  static const Color textPrimary    = Color(0xFF1C1C1E);
  static const Color textSecondary  = Color(0xFF6B7280);
  static const Color textHint       = Color(0xFFAEB4BC);
  static const Color border         = Color(0xFFE5E7EB);
  static const Color divider        = Color(0xFFF3F4F6);

  static const Color success        = Color(0xFF16A34A);
  static const Color successLight   = Color(0xFFDCFCE7);
  static const Color warning        = Color(0xFFF59E0B);
  static const Color danger         = Color(0xFFDC2626);
  static const Color dangerLight    = Color(0xFFFEE2E2);

  static const Color cashGreen      = Color(0xFF16A34A);
  static const Color cardBlue       = Color(0xFF2563EB);
  static const Color upiPurple      = Color(0xFF7C3AED);

  static const Color cartTotalGreen = Color(0xFF34D399);

  // Category palette
  static const List<Color> categoryColors = [
    Color(0xFF1A6B3A), // all
    Color(0xFF2196F3), // milk
    Color(0xFFF57C00), // curd
    Color(0xFFE91E63), // butter
    Color(0xFF9C27B0), // drinks
    Color(0xFFFF5722), // sweets
    Color(0xFF00BCD4), // ice cream
    Color(0xFF795548), // bakery
    Color(0xFF607D8B), // dry fruits
    Color(0xFF455A64), // others
  ];
}

class AppTheme {
  AppTheme._();

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: AppColors.surface,
        fontFamily: 'Roboto',
        dividerColor: AppColors.border,
        cardTheme: CardThemeData(
          color: AppColors.cardBg,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
}

// ── Text Styles (centralized) ─────────────────────────────────
class AppText {
  AppText._();

  static const TextStyle cartItemName = TextStyle(
    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500, height: 1.3,
  );
  static const TextStyle cartItemMeta = TextStyle(
    color: Color(0xFF9CA3AF), fontSize: 11,
  );
  static const TextStyle cartTotal = TextStyle(
    color: AppColors.cartTotalGreen, fontWeight: FontWeight.w800, fontSize: 18,
  );
  static const TextStyle productName = TextStyle(
    fontSize: 11, fontWeight: FontWeight.w600, height: 1.3, color: AppColors.textPrimary,
  );
  static const TextStyle sectionHeader = TextStyle(
    fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.textPrimary,
  );
  static const TextStyle categoryLabel = TextStyle(
    fontSize: 10, height: 1.3,
  );
  static const TextStyle summaryLabel = TextStyle(
    color: Color(0xFF9CA3AF), fontSize: 12,
  );
  static const TextStyle summaryValue = TextStyle(
    color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500,
  );
}
