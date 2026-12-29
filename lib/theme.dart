import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The colors of the web, from the logo, and the same ones for the dark mode. Amber is only for
/// highlights and notices.
class AppColors {
  const AppColors._({
    required this.background,
    required this.foreground,
    required this.muted,
    required this.mutedForeground,
    required this.primary,
    required this.button,
    required this.primarySoft,
    required this.cobalt,
    required this.destructive,
    required this.border,
    required this.input,
    required this.notice,
    required this.success,
    required this.successSoft,
  });

  static const light = AppColors._(
    background: Color(0xFFFFFFFF),
    foreground: Color(0xFF112035),
    muted: Color(0xFFF2F6FD),
    mutedForeground: Color(0xFF4F5F78),
    primary: Color(0xFF005BFC),
    button: Color(0xFF005BFC),
    primarySoft: Color(0xFFE3EDFF),
    cobalt: Color(0xFF0039AB),
    destructive: Color(0xFFC0261C),
    border: Color(0xFFD9E2F0),
    input: Color(0xFF75859E),
    notice: Color(0xFFFFF1D3),
    success: Color(0xFF0F6B41),
    successSoft: Color(0xFFDCF5E8),
  );

  static const dark = AppColors._(
    background: Color(0xFF131F35),
    foreground: Color(0xFFE8EEF9),
    muted: Color(0xFF0B1424),
    mutedForeground: Color(0xFFA3B1C9),
    primary: Color(0xFF7AADFF),
    button: Color(0xFF1A66FF),
    primarySoft: Color(0xFF1B3156),
    cobalt: Color(0xFFB5D0FF),
    destructive: Color(0xFFFF8F85),
    border: Color(0xFF263550),
    input: Color(0xFF6F81A0),
    notice: Color(0xFF43330F),
    success: Color(0xFF7FDDB0),
    successSoft: Color(0xFF123A2B),
  );

  final Color background;
  final Color foreground;
  final Color muted;
  final Color mutedForeground;

  /// For text and icons. A button with white text uses [button].
  final Color primary;
  final Color button;
  final Color primarySoft;
  final Color cobalt;
  final Color destructive;
  final Color border;
  final Color input;
  final Color notice;
  final Color success;
  final Color successSoft;
}

extension ThemeColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  AppColors get colors => isDark ? AppColors.dark : AppColors.light;
}

final ThemeData lightTheme = _theme(Brightness.light);
final ThemeData darkTheme = _theme(Brightness.dark);

/// The bars of the system, transparent, with icons that can be seen over the app.
SystemUiOverlayStyle systemBars(Brightness app) {
  final icons = app == Brightness.dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: app,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
    systemNavigationBarContrastEnforced: false,
  );
}

ThemeData _theme(Brightness brightness) {
  final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  final colors = ColorScheme.fromSeed(seedColor: c.button, brightness: brightness).copyWith(
    primary: c.primary,
    onPrimary: c.background,
    surface: c.background,
    onSurface: c.foreground,
    onSurfaceVariant: c.mutedForeground,
    outline: c.input,
    outlineVariant: c.border,
    error: c.destructive,
  );
  final base = ThemeData(colorScheme: colors, fontFamily: 'Figtree');
  final text = base.textTheme;
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  // Large enough to hit with one hand while walking.
  const size = Size(64, 52);
  const buttonText = TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w600);
  return base.copyWith(
    scaffoldBackgroundColor: c.muted,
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
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: systemBars(brightness),
      shape: Border(bottom: BorderSide(color: c.border)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: size,
        shape: shape,
        textStyle: buttonText,
        backgroundColor: c.button,
        foregroundColor: Colors.white,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: size,
        shape: shape,
        textStyle: buttonText,
        foregroundColor: c.foreground,
        backgroundColor: c.background,
        side: BorderSide(color: c.input),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.background,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      backgroundColor: c.background,
      selectedColor: c.primarySoft,
      side: BorderSide(color: c.input),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      labelStyle: TextStyle(
        fontFamily: 'Figtree',
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: c.foreground,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
