import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  // Brand utama
  static const deepTeal = Color(0xFF1E4A4A); // Header, navbar
  static const teal = Color(0xFF2D6B67); // Primary, CTA
  static const terracotta = Color(0xFFA3472E); // Pesan / step 1
  static const ochre = Color(0xFF8A6A22); // Berkah / step 3
  static const gold = Color(0xFFE3B54E); // Aksen logo, tagline

  // Tint (background ikon / badge)
  static const tealTint = Color(0xFFE4EFEC); // Badge, ikon
  static const terracottaTint = Color(0xFFF8E5DF); // Step 1 bg
  static const goldTint = Color(0xFFFBF0D9); // Step 3, ikon
  static const tealBorder = Color(0xFFB9D4CF); // Outline badge

  // Netral
  static const cream = Color(0xFFF5F2EC); // Background hero
  static const white = Color(0xFFFFFFFF); // Card, section
  static const sandBorder = Color(0xFFE6E1D8); // Border, divider
  static const slate = Color(0xFF5E6969); // Body text
  static const ink = Color(0xFF1C2B2B); // Heading

  // Alias semantik yang dipakai widget
  static const primary = teal;
  static const primarySoft = tealTint;
  static const textDark = ink;
  static const textMuted = slate;
  static const hint = slate;
  static const border = sandBorder;
  static const error = terracotta;
  static const background = cream;
}

class AppTheme {
  /// Inter dengan ketebalan asli. `fontFamily` tema hanya memuat Inter
  /// regular, jadi `TextStyle(fontWeight: ...)` biasa tidak benar-benar tebal.
  static TextStyle inter(
    double size,
    FontWeight weight, {
    Color color = AppColors.ink,
    double? height,
    double? letterSpacing,
  }) => GoogleFonts.inter(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      fontFamily: GoogleFonts.inter().fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.teal,
        primary: AppColors.teal,
        onPrimary: AppColors.white,
        secondary: AppColors.gold,
        onSecondary: AppColors.ink,
        tertiary: AppColors.gold,
        error: AppColors.error,
        surface: AppColors.white,
        onSurface: AppColors.ink,
        outline: AppColors.sandBorder,
      ),
      scaffoldBackgroundColor: AppColors.background,
      dividerColor: AppColors.sandBorder,
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.deepTeal,
        contentTextStyle: TextStyle(color: AppColors.white, fontSize: 15),
        behavior: SnackBarBehavior.floating,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.white,
      ),
    );
  }
}
