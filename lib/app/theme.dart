import 'package:flutter/material.dart';

/// ألوان الهوية، نفس متغيرات `:root` في المتجر الإلكتروني (live-store.css)، مع سطوح عصرية دافئة.
abstract final class AppColors {
  /// الأصفر الذهبي الأساسي: الأزرار والعناصر المختارة.
  static const accent = Color(0xFFF0B81C);
  static const accentLight = Color(0xFFF8D548);

  /// لون الضغط/التمرير على الأصفر.
  static const accentDark = Color(0xFFDCA312);

  /// خلفية ناعمة للعناصر المختارة والشارات.
  static const accentSoft = Color(0xFFFFF3CC);

  /// الكلام فوق الأصفر (تباين 7.6:1).
  static const onAccent = Color(0xFF3B2A05);

  /// اسم المتجر/التطبيق (ذهبي أفتح ينقرأ على الأبيض بخط كبير).
  static const brandName = Color(0xFFB8860B);

  /// الذهبي الغامق للكلام الملوّن الصغير على الأبيض (أسعار، روابط).
  static const brand = Color(0xFF94702F);

  /// البني الغامق: شريط السلة، الترويسات الداكنة.
  static const deep = Color(0xFF231A0B);

  static const background = Color(0xFFF7F4EE);
  static const surface = Colors.white;
  static const ink = Color(0xFF1F1A12);
  static const muted = Color(0xFF8A8172);
  static const line = Color(0xFFECE6DA);

  static const success = Color(0xFF1E9E6A);
  static const warning = Color(0xFFE08A00);
  static const danger = Color(0xFFD9483B);
}

/// مقاسات موحدة.
abstract final class AppRadius {
  static const card = 20.0;
  static const field = 16.0;
  static const pill = 999.0;
}

/// ظل ناعم للبطاقات (بدل الإطار).
const appShadow = [BoxShadow(color: Color(0x0F1F1A12), blurRadius: 24, offset: Offset(0, 8))];

abstract final class AppTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      primary: AppColors.accent,
      onPrimary: AppColors.onAccent,
      primaryContainer: AppColors.accentSoft,
      onPrimaryContainer: AppColors.onAccent,
      secondary: AppColors.brand,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.accentSoft,
      onSecondaryContainer: AppColors.onAccent,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.muted,
      outline: AppColors.line,
      outlineVariant: AppColors.line,
      error: AppColors.danger,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: 'Cairo');
    final text = base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: BorderSide.none,
    );
    const buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.field)));
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.background,
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: 22, color: AppColors.ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: fieldBorder,
        enabledBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.line)),
        focusedBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.accent, width: 1.6)),
        errorBorder: fieldBorder.copyWith(borderSide: const BorderSide(color: AppColors.danger)),
        prefixIconColor: AppColors.muted,
        hintStyle: const TextStyle(color: AppColors.muted),
      ),
      cardTheme: const CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.card))),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          minimumSize: const Size(64, 52),
          shape: buttonShape,
          textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      // الأزرار المحددة بالذهبي الغامق: الأصفر لا ينقرأ ككلام على الأبيض.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brand,
          textStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          side: const BorderSide(color: AppColors.line),
          minimumSize: const Size(64, 48),
          shape: buttonShape,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: AppColors.accentSoft,
          selectedForegroundColor: AppColors.onAccent,
          side: const BorderSide(color: AppColors.line),
          shape: buttonShape,
        ),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.deep,
        secondarySelectedColor: AppColors.deep,
        labelStyle: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600, color: AppColors.ink),
        secondaryLabelStyle: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600, color: Colors.white),
        checkmarkColor: Colors.white,
        side: BorderSide(color: AppColors.line),
        shape: StadiumBorder(),
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.accentSoft,
        height: 70,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w400,
            color: s.contains(WidgetState.selected) ? AppColors.ink : AppColors.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? AppColors.onAccent : AppColors.muted),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.deep,
        contentTextStyle: const TextStyle(fontFamily: 'Cairo', color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.brand),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.deep,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: StadiumBorder(),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.line, space: 1),
      listTileTheme: const ListTileThemeData(iconColor: AppColors.muted),
    );
  }
}
