// lib/ui/theme/app_theme.dart
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // ── Brand — clean neutral dairy palette ──────────────────────
  static const Color primary        = Color(0xFF2D6A4F); // deep green
  static const Color primaryLight   = Color(0xFFEAF4EF);
  static const Color primaryDark    = Color(0xFF1B4332);
  static const Color accent         = Color(0xFFF59E0B); // warm amber

  // ── Surfaces — all white/neutral ─────────────────────────────
  static const Color surface        = Color(0xFFF8F9FA);
  static const Color cardBg         = Colors.white;
  static const Color sidebarBg      = Colors.white;

  // ── Cart panel — stays dark for contrast ─────────────────────
  static const Color cartBg         = Color(0xFF1A2332);
  static const Color cartSurface    = Color(0xFF243044);
  static const Color cartBorder     = Color(0xFF2F3D52);

  // ── Text ──────────────────────────────────────────────────────
  static const Color textPrimary    = Color(0xFF111827);
  static const Color textSecondary  = Color(0xFF6B7280);
  static const Color textHint       = Color(0xFFBBBEC5);
  static const Color border         = Color(0xFFE5E7EB);
  static const Color divider        = Color(0xFFF3F4F6);

  // ── Status ────────────────────────────────────────────────────
  static const Color success        = Color(0xFF16A34A);
  static const Color successLight   = Color(0xFFDCFCE7);
  static const Color warning        = Color(0xFFF59E0B);
  static const Color danger         = Color(0xFFDC2626);
  static const Color dangerLight    = Color(0xFFFEE2E2);

  // ── Payment ───────────────────────────────────────────────────
  static const Color cashGreen      = Color(0xFF16A34A);
  static const Color cardBlue       = Color(0xFF2563EB);
  static const Color upiPurple      = Color(0xFF7C3AED);

  // ── Cart total ────────────────────────────────────────────────
  static const Color cartTotalGreen = Color(0xFF34D399);

  static const List<Color> categoryColors = [
    Color(0xFF2D6A4F), Color(0xFF2563EB), Color(0xFFF59E0B),
    Color(0xFFEC4899), Color(0xFF8B5CF6), Color(0xFFEF4444),
    Color(0xFF06B6D4), Color(0xFF92400E), Color(0xFF10B981), Color(0xFF64748B),
  ];
}

class AppTheme {
  AppTheme._();
  static ThemeData get light => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
    scaffoldBackgroundColor: AppColors.surface,
    fontFamily: 'Roboto',
    dividerColor: AppColors.border,
    cardTheme: CardThemeData(
      color: AppColors.cardBg, elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
  );
}

class AppText {
  AppText._();
  static const TextStyle cartItemName = TextStyle(
    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600, height: 1.3);
  static const TextStyle cartItemMeta = TextStyle(
    color: Color(0xFF94A3B8), fontSize: 11);
  static const TextStyle cartTotal = TextStyle(
    color: AppColors.cartTotalGreen, fontWeight: FontWeight.w800, fontSize: 20);
  static const TextStyle productName = TextStyle(
    fontSize: 11, fontWeight: FontWeight.w600, height: 1.3, color: AppColors.textPrimary);
  static const TextStyle sectionHeader = TextStyle(
    fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.textPrimary);
  static const TextStyle categoryLabel = TextStyle(fontSize: 11, height: 1.3);
  static const TextStyle summaryLabel = TextStyle(
    color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.w500);
  static const TextStyle summaryValue = TextStyle(
    color: Color(0xFFCBD5E1), fontSize: 12, fontWeight: FontWeight.w600);
}