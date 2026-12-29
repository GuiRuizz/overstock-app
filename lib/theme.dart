import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The same colors as the web, from the logo. Amber is only for highlights and notices.
abstract final class AppColors {
  static const background = Color(0xFFFFFFFF);
  static const foreground = Color(0xFF112035);
  static const muted = Color(0xFFF2F6FD);
  static const mutedForeground = Color(0xFF4F5F78);
  static const primary = Color(0xFF005BFC);
  static const primarySoft = Color(0xFFE3EDFF);
  static const cobalt = Color(0xFF0039AB);
  static const destructive = Color(0xFFC0261C);
  static const border = Color(0xFFD9E2F0);
  static const input = Color(0xFF75859E);
  static const notice = Color(0xFFFFF1D3);
  static const success = Color(0xFF0F6B41);
  static const successSoft = Color(0xFFDCF5E8);
}

final ThemeData appTheme = _theme();

/// The app is always light, also on a phone in dark mode.
const systemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarContrastEnforced: false,
);

ThemeData _theme() {
  final colors = ColorScheme.fromSeed(seedColor: AppColors.primary).copyWith(
    primary: AppColors.primary,
    onPrimary: Colors.white,
    surface: AppColors.background,
    onSurface: AppColors.foreground,
    onSurfaceVariant: AppColors.mutedForeground,
    outline: AppColors.input,
    outlineVariant: AppColors.border,
    error: AppColors.destructive,
  );
  final base = ThemeData(colorScheme: colors, fontFamily: 'Figtree');
  final text = base.textTheme;
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  // Large enough to hit with one hand while walking.
  const size = Size(64, 52);
  const buttonText = TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w600);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.muted,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
      titleMedium: text.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
      bodyMedium: text.bodyMedium?.copyWith(fontSize: 16, letterSpacing: 0),
      bodySmall: text.bodySmall?.copyWith(fontSize: 14, letterSpacing: 0),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: systemBars,
      shape: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: size, shape: shape, textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: size,
        shape: shape,
        textStyle: buttonText,
        foregroundColor: AppColors.foreground,
        backgroundColor: AppColors.background,
        side: const BorderSide(color: AppColors.input),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.background,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    chipTheme: const ChipThemeData(
      showCheckmark: false,
      backgroundColor: AppColors.background,
      selectedColor: AppColors.primarySoft,
      side: BorderSide(color: AppColors.input),
      shape: StadiumBorder(),
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      labelStyle: TextStyle(
        fontFamily: 'Figtree',
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.foreground,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
