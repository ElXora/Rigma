import 'package:flutter/material.dart';

class RigmaColors {
  static const bg = Color(0xFF080D18);
  static const bg2 = Color(0xFF101827);
  static const panel = Color(0xFF142238);
  static const blue = Color(0xFF2583FF);
  static const accent = Color(0xFF40B4FF);
  static const border = Color(0xFF243B59);
  static const text = Color(0xFFFFFFFF);
  static const text2 = Color(0xFF9AAFC8);
  static const danger = Color(0xFFFF5C6C);
}

const String kPixelFont = 'PixelifySans';

/// Blocky heading style (branding, headings, selected UI).
TextStyle pixelStyle(double size, {Color color = RigmaColors.text}) => TextStyle(
      fontFamily: kPixelFont,
      fontSize: size,
      color: color,
      height: 1.1,
      fontVariations: const [FontVariation('wght', 600)],
    );

ThemeData buildRigmaTheme() {
  final scheme = ColorScheme.dark(
    primary: RigmaColors.blue,
    onPrimary: Colors.white,
    secondary: RigmaColors.accent,
    surface: RigmaColors.bg2,
    onSurface: RigmaColors.text,
    outline: RigmaColors.border,
    error: RigmaColors.danger,
  );
  final base = ThemeData(brightness: Brightness.dark, colorScheme: scheme, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: RigmaColors.bg,
    textTheme: base.textTheme.apply(bodyColor: RigmaColors.text, displayColor: RigmaColors.text),
    appBarTheme: AppBarTheme(
      backgroundColor: RigmaColors.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: pixelStyle(22),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: RigmaColors.bg2,
      height: 68,
      indicatorColor: RigmaColors.blue.withValues(alpha: 0.28),
      labelTextStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 11, color: RigmaColors.text2)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: RigmaColors.bg2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: RigmaColors.panel,
      labelStyle: const TextStyle(color: RigmaColors.text2),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: RigmaColors.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: RigmaColors.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: RigmaColors.accent, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: RigmaColors.blue,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    dividerColor: RigmaColors.border,
  );
}
