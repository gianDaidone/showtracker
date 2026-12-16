import 'package:flutter/material.dart';

abstract class AppColors {
  static const scrim = Color(0x8A000000);
  static const fadeStart = Color(0x40101019);
  static const fadeEnd = Color(0xEF101019);
  static const tmdb = Color(0xFF01B4E4);
  static const rawg = Color(0xFF202020);
  static const ink = Color(0xFF101019);
  static const shadow = Color(0xFF000000);
  static const selected = Color(0xFF543415);
  static const highlight = Color(0xFFFFA623);
  static const muted = Color(0xFFC1C1D2);
  static const failure = Color(0xFFFF8383);
  static const success = Color(0xFF66CF98);
  static const background = Color(0xFF161622);
  static const surface = Color(0xFF1E1E2E);
  static const accent = Color(0xFFE68A00);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFF9A9AB0);
  static const divider = Color(0xFF2C2C3E);
}

/// Raggi condivisi: immagini, righe, pannelli, elementi in evidenza e fogli.
abstract class AppRadii {
  static const image = 12.0;
  static const row = 14.0;
  static const panel = 18.0;
  static const featured = 22.0;
  static const sheet = 28.0;
  static const chip = 8.0;
}

class AppTheme {
  static ThemeData dark() {
    const panel = RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.panel)));
    const control = RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.row)));
    const buttonText = TextStyle(fontWeight: FontWeight.w700, fontSize: 15);
    const input = OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(24)),
        borderSide: BorderSide(color: AppColors.divider));
    const text = TextStyle(
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6);
    final base = ThemeData.dark(useMaterial3: true).textTheme;
    return ThemeData(
      fontFamily: 'Geist',
      textTheme: base.copyWith(
        headlineSmall: text.copyWith(fontSize: 24),
        titleLarge: text.copyWith(fontSize: 21),
        titleMedium: text.copyWith(fontSize: 16, letterSpacing: -.25),
      ),
      splashFactory: InkSparkle.splashFactory,
      dividerColor: AppColors.divider,
      dividerTheme:
          const DividerThemeData(color: AppColors.divider, thickness: 1),
      cardTheme: const CardThemeData(
          color: AppColors.surface, elevation: 0, shape: panel),
      dialogTheme: const DialogThemeData(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.all(Radius.circular(AppRadii.featured))),
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(
              fontFamily: 'Geist',
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -.4),
          contentTextStyle: TextStyle(
              fontFamily: 'Geist',
              color: AppColors.textSecondary,
              fontSize: 15,
              height: 1.4)),
      bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: AppColors.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.vertical(top: Radius.circular(AppRadii.sheet)))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: AppColors.accent,
              minimumSize: const Size(48, 44),
              shape: control,
              textStyle: buttonText)),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              minimumSize: const Size(48, 48),
              side: const BorderSide(color: AppColors.divider),
              shape: control,
              textStyle: buttonText)),
      listTileTheme: const ListTileThemeData(
          iconColor: AppColors.accent,
          textColor: AppColors.textPrimary,
          shape: control),
      switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith((s) =>
              s.contains(WidgetState.selected)
                  ? AppColors.ink
                  : AppColors.muted),
          trackColor: WidgetStateProperty.resolveWith((s) =>
              s.contains(WidgetState.selected)
                  ? AppColors.accent
                  : AppColors.divider)),
      snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape: panel,
          backgroundColor: AppColors.divider,
          contentTextStyle: TextStyle(color: AppColors.textPrimary),
          actionTextColor: AppColors.highlight),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        border: input,
        enabledBorder: input,
        focusedBorder: input.copyWith(
            borderSide: const BorderSide(color: AppColors.accent, width: 1.5)),
        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 15),
        prefixIconColor: AppColors.accent,
      ),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.ink,
              disabledBackgroundColor: AppColors.divider,
              disabledForegroundColor: AppColors.textSecondary,
              minimumSize: const Size(48, 50),
              shape: control,
              textStyle:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: AppColors.accent, linearTrackColor: AppColors.divider),
      chipTheme: const ChipThemeData(
          backgroundColor: AppColors.surface,
          selectedColor: AppColors.selected,
          side: BorderSide(color: AppColors.divider),
          shape: StadiumBorder()),
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.accent,
        onPrimary: AppColors.ink,
        secondary: AppColors.highlight,
        onSecondary: AppColors.ink,
        error: AppColors.failure,
        onError: AppColors.ink,
        outline: AppColors.divider,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            letterSpacing: -.5),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surface,
        selectedItemColor: AppColors.accent,
        unselectedItemColor: AppColors.textSecondary,
      ),
    );
  }
}
