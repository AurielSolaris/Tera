import 'package:flutter/material.dart';

import '../models/user_profile.dart';

// Shared tokens (both palettes).
const Color _sharedError = Color(0xFFE8A0A0);
const Color _sharedSuccess = Color(0xFFA8D8C0);
const Color _sharedGlass = Color(0xB8FFFFFF); // rgba(255,255,255,0.72)

/// Design tokens for a Tera palette, exposed as a [ThemeExtension] so widgets
/// can read `Theme.of(context).extension<TeraColors>()`.
@immutable
class TeraColors extends ThemeExtension<TeraColors> {
  const TeraColors({
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.primary,
    required this.primaryContainer,
    required this.secondary,
    required this.secondaryContainer,
    required this.accent,
    required this.text,
    required this.textMuted,
    required this.border,
    required this.shadow,
    required this.error,
    required this.success,
    required this.glass,
  });

  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color primary;
  final Color primaryContainer;
  final Color secondary;
  final Color secondaryContainer;
  final Color accent;
  final Color text;
  final Color textMuted;
  final Color border;
  final Color shadow;
  final Color error;
  final Color success;
  final Color glass;

  /// Palette A — warm, gentle pink.
  static const TeraColors roseQuartz = TeraColors(
    background: Color(0xFFFDF6F0),
    surface: Color(0xFFFFF0F3),
    surfaceVariant: Color(0xFFFAD4E0),
    primary: Color(0xFFE8A0B0),
    primaryContainer: Color(0xFFF4C2D0),
    secondary: Color(0xFFC9B1FF),
    secondaryContainer: Color(0xFFE0D4FF),
    accent: Color(0xFFFFD6A5),
    text: Color(0xFF4A3F4D),
    textMuted: Color(0xFF9A8B99),
    border: Color(0xFFE8D5E0),
    shadow: Color(0x1A4A3F4D),
    error: _sharedError,
    success: _sharedSuccess,
    glass: _sharedGlass,
  );

  /// Palette B — cool, airy blue.
  static const TeraColors sapphireMist = TeraColors(
    background: Color(0xFFF0F4F8),
    surface: Color(0xFFE8F0F8),
    surfaceVariant: Color(0xFFD4E0F0),
    primary: Color(0xFFA0B8D8),
    primaryContainer: Color(0xFFC2D4E8),
    secondary: Color(0xFFB4D4C8),
    secondaryContainer: Color(0xFFD4E8E0),
    accent: Color(0xFFF4E4BC),
    text: Color(0xFF3A3F4D),
    textMuted: Color(0xFF8B95A8),
    border: Color(0xFFD0D8E8),
    shadow: Color(0x1A3A3F4D),
    error: _sharedError,
    success: _sharedSuccess,
    glass: _sharedGlass,
  );

  static TeraColors of(AppTheme theme) =>
      theme == AppTheme.roseQuartz ? roseQuartz : sapphireMist;

  @override
  TeraColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? primary,
    Color? primaryContainer,
    Color? secondary,
    Color? secondaryContainer,
    Color? accent,
    Color? text,
    Color? textMuted,
    Color? border,
    Color? shadow,
    Color? error,
    Color? success,
    Color? glass,
  }) {
    return TeraColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      primary: primary ?? this.primary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      secondary: secondary ?? this.secondary,
      secondaryContainer: secondaryContainer ?? this.secondaryContainer,
      accent: accent ?? this.accent,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      border: border ?? this.border,
      shadow: shadow ?? this.shadow,
      error: error ?? this.error,
      success: success ?? this.success,
      glass: glass ?? this.glass,
    );
  }

  @override
  TeraColors lerp(TeraColors? other, double t) {
    if (other == null) return this;
    return TeraColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryContainer: Color.lerp(
        primaryContainer,
        other.primaryContainer,
        t,
      )!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      secondaryContainer: Color.lerp(
        secondaryContainer,
        other.secondaryContainer,
        t,
      )!,
      accent: Color.lerp(accent, other.accent, t)!,
      text: Color.lerp(text, other.text, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      error: Color.lerp(error, other.error, t)!,
      success: Color.lerp(success, other.success, t)!,
      glass: Color.lerp(glass, other.glass, t)!,
    );
  }
}

ThemeData buildTeraTheme(AppTheme theme) {
  final colors = TeraColors.of(theme);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.light(
      primary: colors.primary,
      onPrimary: colors.text,
      primaryContainer: colors.primaryContainer,
      onPrimaryContainer: colors.text,
      secondary: colors.secondary,
      onSecondary: colors.text,
      secondaryContainer: colors.secondaryContainer,
      onSecondaryContainer: colors.text,
      surface: colors.surface,
      onSurface: colors.text,
      surfaceContainerHighest: colors.surfaceVariant,
      onSurfaceVariant: colors.textMuted,
      error: colors.error,
      onError: colors.text,
      outline: colors.border,
      outlineVariant: colors.border,
      shadow: colors.shadow,
    ),
    scaffoldBackgroundColor: colors.background,
    extensions: [colors],
    appBarTheme: AppBarTheme(
      backgroundColor: colors.background,
      foregroundColor: colors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        color: colors.text,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.border, width: 1),
      ),
      color: colors.surface,
      shadowColor: colors.shadow,
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surface,
      hintStyle: TextStyle(color: colors.textMuted),
      helperStyle: TextStyle(color: colors.textMuted, fontSize: 12),
      labelStyle: TextStyle(color: colors.textMuted),
      errorStyle: TextStyle(color: Color.lerp(colors.error, colors.text, 0.4)),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.error, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.text,
        disabledBackgroundColor: colors.surfaceVariant.withValues(alpha: 0.5),
        disabledForegroundColor: colors.textMuted,
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.text,
        side: BorderSide(color: colors.border),
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: colors.text),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primaryContainer
              : colors.surface,
        ),
        foregroundColor: WidgetStateProperty.all(colors.text),
        side: WidgetStateProperty.all(BorderSide(color: colors.border)),
        minimumSize: WidgetStateProperty.all(const Size(48, 48)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surface,
      indicatorColor: colors.primaryContainer,
      iconTheme: WidgetStateProperty.all(IconThemeData(color: colors.text)),
      labelTextStyle: WidgetStateProperty.all(
        TextStyle(color: colors.text, fontSize: 12),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: colors.accent,
      contentTextStyle: TextStyle(color: colors.text, fontSize: 14),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: DividerThemeData(color: colors.border, thickness: 1),
    iconTheme: IconThemeData(color: colors.text),
  );
}
