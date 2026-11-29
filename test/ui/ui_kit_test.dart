import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/ui/ui.dart';

Future<void> _show(
  WidgetTester tester,
  Widget child, {
  double scale = 1,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(scale),
        ),
        child: app!,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  testWidgets('PrimaryButton muestra los colores, foco y bloqueo de carga', (
    tester,
  ) async {
    var taps = 0;
    await _show(
      tester,
      PrimaryButton(label: 'Entrar', onPressed: () => taps++),
    );
    final finder = find.widgetWithText(TextButton, 'Entrar');
    final style = tester.widget<TextButton>(finder).style!;
    expect(style.backgroundColor?.resolve({}), AppColors.lime);
    expect(style.foregroundColor?.resolve({}), AppColors.navy);
    expect(
      style.backgroundColor?.resolve({WidgetState.pressed}),
      isNot(AppColors.lime),
    );
    expect(style.side?.resolve({WidgetState.focused})?.color, AppColors.cyan);
    expect(tester.getSize(finder).height, greaterThanOrEqualTo(44));
    await tester.tap(finder);
    await tester.pump();
    expect(taps, 1);

    await _show(
      tester,
      PrimaryButton(label: 'Entrar', onPressed: () => taps++, isLoading: true),
    );
    expect(tester.widget<TextButton>(finder).onPressed, isNull);
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value,
      .75,
    );
    await _show(
      tester,
      PrimaryButton(label: 'Entrar', onPressed: () => taps++, enabled: false),
    );
    expect(tester.widget<TextButton>(finder).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('AppTextField presenta error, foco y visibilidad de contraseña', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await _show(
      tester,
      AppTextField(
        label: 'Contraseña',
        isPassword: true,
        errorText: 'Escribe una contraseña',
        focusNode: focus,
      ),
    );
    final field = find.byType(TextField);
    expect(find.text('Contraseña'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Escribe una contraseña')).dy,
      greaterThan(tester.getTopLeft(find.byType(EditableText)).dy),
    );
    await tester.tap(field);
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    expect(
      Theme.of(
        tester.element(field),
      ).inputDecorationTheme.focusedErrorBorder?.borderSide.color,
      AppColors.cyan,
    );
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(tester.widget<TextField>(field).obscureText, isFalse);
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);

    await _show(
      tester,
      const AppTextField(
        label: 'Contraseña',
        isPassword: true,
        isLoading: true,
      ),
    );
    expect(tester.widget<TextField>(field).enabled, isFalse);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('AppBottomNav indica la pestaña activa y soporta texto grande', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    int? selected;
    const destinations = [
      AppNavDestination(label: 'Descubrir', icon: LucideIcons.compass),
      AppNavDestination(
        label: 'Favoritos',
        icon: LucideIcons.heart,
        enabled: false,
      ),
      AppNavDestination(
        label: 'Mensajes',
        icon: LucideIcons.messageCircle,
        badgeCount: 7,
      ),
      AppNavDestination(label: 'Perfil', icon: LucideIcons.user),
    ];
    await _show(
      tester,
      AppBottomNav(
        destinations: destinations,
        currentIndex: 2,
        onSelected: (index) => selected = index,
      ),
      scale: 2.5,
    );
    expect(tester.takeException(), isNull);
    final active = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Mensajes'),
    );
    final inactive = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Perfil'),
    );
    expect(active.style?.foregroundColor?.resolve({}), AppColors.navy);
    expect(inactive.style?.foregroundColor?.resolve({}), AppColors.blueGray);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color == AppColors.lime,
      ),
      findsAtLeastNWidgets(1),
    );
    expect(find.text('7'), findsOneWidget);
    await tester.tap(find.text('Favoritos'));
    expect(selected, isNull);
    await tester.tap(find.text('Perfil'));
    expect(selected, 3);

    await _show(
      tester,
      AppBottomNav(
        destinations: destinations,
        currentIndex: 2,
        onSelected: (index) => selected = index,
        isLoading: true,
      ),
    );
    expect(find.byType(SkeletonBox), findsNWidgets(4));
  });

  testWidgets(
    'SegmentedCodeField acepta pegado, conserva ceros y limita a seis',
    (tester) async {
      String? code;
      await _show(
        tester,
        SegmentedCodeField(onCompleted: (value) => code = value),
      );
      await tester.enterText(find.byType(TextField), '0a12345 678');
      await tester.pump();
      expect(code, '012345');
      expect(find.text('0'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
    },
  );
}
