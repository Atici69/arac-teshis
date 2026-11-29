import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Göstergem renkleri: lacivert (ana), turuncu (vurgu), açık zemin.
class AppColors {
  static const navy = Color(0xFF0F1B2D);
  static const navySoft = Color(0xFF18283F);
  static const amber = Color(0xFFF5A623);

  static const bg = Color(0xFFF3F5F8);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFFFFFFF);
  static const border = Color(0xFFE2E6EC);
  static const text = navy;
  static const muted = Color(0xFF5B6779);

  /// Ana vurgu (butonlar, seçili öğeler). Üzerindeki yazı [navy] olur.
  static const accent = amber;
  static const accentBg = Color(0xFFFFF4DB);

  /// "İyi / tamam" durumları için yeşil.
  static const ok = Color(0xFF1B6B40);
  static const okBg = Color(0xFFE6F5EC);

  static const info = Color(0xFF1F4A8A);
  static const infoBg = Color(0xFFE8EEF8);
  static const warn = Color(0xFF8A5A00);
  static const warnBg = Color(0xFFFFF4DB);
  static const danger = Color(0xFFB42318);
  static const dangerBg = Color(0xFFFDECEA);
}

/// Butonlar ve kartlar için yumuşak gölge.
List<BoxShadow> softShadow([Color color = AppColors.navy, double strength = 0.18]) => [
      BoxShadow(color: color.withValues(alpha: strength), blurRadius: 26, offset: const Offset(0, 10), spreadRadius: -12),
    ];

ThemeData buildTheme() {
  final base = ThemeData.light(useMaterial3: true);
  // Manrope: ince, yuvarlak hatlı yazı tipi. Kalınlıklar bilinçli olarak hafif tutuldu.
  final text = GoogleFonts.manropeTextTheme(base.textTheme).apply(
    bodyColor: AppColors.text,
    displayColor: AppColors.text,
  );
  const pill = StadiumBorder();

  return base.copyWith(
    scaffoldBackgroundColor: AppColors.bg,
    textTheme: text,
    primaryTextTheme: text,
    colorScheme: base.colorScheme.copyWith(
      primary: AppColors.navy,
      onPrimary: Colors.white,
      secondary: AppColors.amber,
      onSecondary: AppColors.navy,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      error: AppColors.danger,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.manrope(fontSize: 19, fontWeight: FontWeight.w500, color: AppColors.text),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.amber,
        foregroundColor: AppColors.navy,
        disabledBackgroundColor: AppColors.border,
        minimumSize: const Size.fromHeight(56),
        elevation: 0,
        textStyle: GoogleFonts.manrope(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: 0.2),
        shape: pill,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: AppColors.border),
        backgroundColor: AppColors.surface,
        textStyle: GoogleFonts.manrope(fontSize: 14, fontWeight: FontWeight.w500),
        shape: pill,
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.navy,
      checkmarkColor: Colors.white,
      side: const BorderSide(color: AppColors.border),
      shape: pill,
      labelStyle: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.text),
      secondaryLabelStyle: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    ),
    tabBarTheme: base.tabBarTheme.copyWith(
      labelColor: AppColors.navy,
      unselectedLabelColor: AppColors.muted,
      indicatorColor: AppColors.amber,
      labelStyle: GoogleFonts.manrope(fontSize: 14, fontWeight: FontWeight.w600),
      unselectedLabelStyle: GoogleFonts.manrope(fontSize: 14, fontWeight: FontWeight.w400),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w300),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: const BorderSide(color: AppColors.amber, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.navy,
      contentTextStyle: GoogleFonts.manrope(color: Colors.white, fontSize: 14),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.accentBg,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? AppColors.navy : AppColors.muted,
          )),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => GoogleFonts.manrope(
            fontSize: 11,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
            color: s.contains(WidgetState.selected) ? AppColors.navy : AppColors.muted,
          )),
    ),
  );
}
