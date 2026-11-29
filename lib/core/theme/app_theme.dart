import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'app_colors.dart';
import 'app_radii.dart';
import 'app_typography.dart';

export 'app_colors.dart';
export 'app_radii.dart';
export 'app_spacing.dart';
export 'app_typography.dart';

/// Tema claro Material 3 de Its Gymtastic.
ThemeData buildAppTheme() {
  const colors = ColorScheme.light(
    primary: AppColors.navy,
    onPrimary: AppColors.white,
    primaryContainer: AppColors.lime,
    onPrimaryContainer: AppColors.navy,
    secondary: AppColors.cyan,
    onSecondary: AppColors.navy,
    tertiary: AppColors.lime,
    onTertiary: AppColors.navy,
    surface: AppColors.white,
    onSurface: AppColors.navy,
    onSurfaceVariant: AppColors.blueGray,
    surfaceContainerHighest: AppColors.lightGray,
    outline: AppColors.blueGray,
    outlineVariant: AppColors.lightGray,
    error: AppColors.error,
    onError: AppColors.white,
  );
  const controlRadius = BorderRadius.all(Radius.circular(AppRadii.control));
  const border = OutlineInputBorder(
    borderRadius: controlRadius,
    borderSide: BorderSide(color: AppColors.lightGray),
  );
  const errorBorder = OutlineInputBorder(
    borderRadius: controlRadius,
    borderSide: BorderSide(color: AppColors.error),
  );
  const focusBorder = OutlineInputBorder(
    borderRadius: controlRadius,
    borderSide: BorderSide(color: AppColors.cyan, width: 2),
  );
  const cyanRing = BorderSide(color: AppColors.cyan, width: 2);
  const shape = RoundedRectangleBorder(borderRadius: controlRadius);
  final focusSide = WidgetStateProperty.resolveWith<BorderSide?>(
    (states) => states.contains(WidgetState.focused) ? cyanRing : null,
  );
  final standardButton = ButtonStyle(
    shape: const WidgetStatePropertyAll(shape),
    side: focusSide,
    minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
  );
  final cyanFocus = WidgetStateProperty.resolveWith<Color?>(
    (states) => states.contains(WidgetState.focused)
        ? AppColors.cyan.withValues(alpha: .36)
        : null,
  );
  final theme = ThemeData(
    useMaterial3: true,
    visualDensity: VisualDensity.standard,
    colorScheme: colors,
    fontFamily: AppTypography.family,
    scaffoldBackgroundColor: AppColors.white,
    splashFactory: NoSplash.splashFactory,
    dividerColor: AppColors.lightGray,
    focusColor: AppColors.cyan.withValues(alpha: .36),
    iconButtonTheme: IconButtonThemeData(style: standardButton),
    textButtonTheme: TextButtonThemeData(style: standardButton),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: standardButton.copyWith(
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? cyanRing
              : const BorderSide(color: AppColors.lightGray),
        ),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: standardButton.copyWith(
        overlayColor: cyanFocus,
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? cyanRing
              : const BorderSide(color: AppColors.lightGray),
        ),
      ),
    ),
    listTileTheme: const ListTileThemeData(shape: shape),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(LucideIcons.chevronLeft),
      closeButtonIconBuilder: (_) => const Icon(LucideIcons.x),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.white,
      foregroundColor: AppColors.navy,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: AppTypography.section,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: AppColors.white,
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: focusBorder,
      focusedErrorBorder: focusBorder,
      errorBorder: errorBorder,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: AppTypography.body.copyWith(color: AppColors.blueGray),
      errorStyle: AppTypography.secondary.copyWith(color: AppColors.errorText),
      errorMaxLines: 4,
    ),
    cardTheme: const CardThemeData(
      color: AppColors.white,
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadii.card)),
        side: BorderSide(color: AppColors.lightGray),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.navy,
      contentTextStyle: TextStyle(
        fontFamily: AppTypography.family,
        fontSize: 14,
        color: AppColors.white,
      ),
      actionTextColor: AppColors.lime,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: controlRadius),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.navy,
      selectionColor: AppColors.cyan.withValues(alpha: .35),
      selectionHandleColor: AppColors.navy,
    ),
  );
  return theme.copyWith(
    textTheme: theme.textTheme.copyWith(
      headlineSmall: AppTypography.title,
      titleLarge: AppTypography.section,
      titleMedium: AppTypography.body.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: AppTypography.body.copyWith(fontSize: 16),
      bodyMedium: AppTypography.body,
      bodySmall: AppTypography.secondary,
      labelLarge: AppTypography.button.copyWith(color: AppColors.navy),
      labelMedium: AppTypography.label,
      labelSmall: AppTypography.label.copyWith(fontSize: 11),
    ),
  );
}
