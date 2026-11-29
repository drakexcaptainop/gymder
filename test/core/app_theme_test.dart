import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('usa la paleta exacta y los radios del prototipo', () {
    final theme = buildAppTheme();
    final colors = theme.colorScheme;
    expect(theme.useMaterial3, isTrue);
    expect(theme.brightness, Brightness.light);
    expect(colors.primary, const Color(0xFF0B1F3A));
    expect(colors.primaryContainer, const Color(0xFFB6F23A));
    expect(colors.onPrimaryContainer, const Color(0xFF0B1F3A));
    expect(colors.secondary, const Color(0xFF22D3EE));
    expect(colors.outlineVariant, const Color(0xFFE5E9F0));
    expect(colors.onSurfaceVariant, const Color(0xFF5B6B82));
    expect(colors.surface, const Color(0xFFFFFFFF));
    expect(colors.error, const Color(0xFFD64545));
    expect(theme.scaffoldBackgroundColor, colors.surface);
    expect(theme.inputDecorationTheme.enabledBorder?.borderSide.width, 1);
    expect(
      theme.inputDecorationTheme.focusedBorder?.borderSide.color,
      colors.secondary,
    );
    expect(AppRadii.control, 12);
    expect(AppRadii.card, 16);
    expect(AppRadii.swipe, 28);
    expect(AppRadii.pill, 999);
  });

  test('empaqueta los cuatro pesos de Inter', () async {
    expect(buildAppTheme().textTheme.bodyMedium?.fontFamily, 'Inter');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      final asset = await rootBundle.load('assets/fonts/Inter-$weight.ttf');
      expect(asset.lengthInBytes, greaterThan(1000));
    }
  });

  test('los controles Material tienen foco cian', () {
    final theme = buildAppTheme();
    for (final style in [
      theme.iconButtonTheme.style,
      theme.textButtonTheme.style,
      theme.outlinedButtonTheme.style,
      theme.segmentedButtonTheme.style,
    ]) {
      expect(
        style?.side?.resolve({WidgetState.focused}),
        const BorderSide(color: AppColors.cyan, width: 2),
      );
      expect(style?.minimumSize?.resolve({}), const Size(44, 44));
    }
    expect(theme.focusColor, AppColors.cyan.withValues(alpha: .36));
  });
}
