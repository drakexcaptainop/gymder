import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/ui/ui.dart';

Future<void> _show(
  WidgetTester tester,
  Widget child, {
  bool disableAnimations = false,
}) => tester.pumpWidget(
  MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: MaterialApp(
      home: Scaffold(body: Center(child: child)),
    ),
  ),
);

double _scaleOf(WidgetTester tester, Finder finder) => tester
    .widget<ScaleTransition>(
      find.ancestor(of: finder, matching: find.byType(ScaleTransition)).first,
    )
    .scale
    .value;

void main() {
  testWidgets('AppLogo traza la «G» una vez y termina completo', (
    tester,
  ) async {
    await _show(tester, const AppLogo(size: 72, animated: true));
    AppLogoPainter painter() =>
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(AppLogo),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as AppLogoPainter;
    expect(painter().progress, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(painter().progress, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(painter().progress, 1);
  });

  testWidgets('AppLogo se dibuja completo si se reduce el movimiento', (
    tester,
  ) async {
    await _show(
      tester,
      const AppLogo(size: 72, animated: true),
      disableAnimations: true,
    );
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(AppLogo),
        matching: find.byType(CustomPaint),
      ),
    );
    expect((paint.painter! as AppLogoPainter).progress, 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('PopOnChange rebota al cambiar el disparador y vuelve a 1', (
    tester,
  ) async {
    Widget build(int count) =>
        PopOnChange(trigger: count, child: Text('$count'));
    await _show(tester, build(1));
    expect(_scaleOf(tester, find.text('1')), 1);
    await _show(tester, build(2));
    await tester.pump(const Duration(milliseconds: 120));
    expect(_scaleOf(tester, find.text('2')), greaterThan(1));
    await tester.pumpAndSettle();
    expect(_scaleOf(tester, find.text('2')), 1);
  });

  testWidgets('PopOnChange no anima con movimiento reducido ni deshabilitado', (
    tester,
  ) async {
    await _show(
      tester,
      const PopOnChange(trigger: 1, child: Text('a')),
      disableAnimations: true,
    );
    await _show(
      tester,
      const PopOnChange(trigger: 2, child: Text('a')),
      disableAnimations: true,
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(_scaleOf(tester, find.text('a')), 1);

    await _show(tester, const PopOnChange(trigger: 3, child: Text('b')));
    await tester.pumpAndSettle();
    await _show(
      tester,
      const PopOnChange(trigger: 4, enabled: false, child: Text('b')),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(_scaleOf(tester, find.text('b')), 1);
  });

  testWidgets('PressScale encoge al pulsar sin bloquear el toque', (
    tester,
  ) async {
    var taps = 0;
    await _show(
      tester,
      PressScale(
        child: TextButton(onPressed: () => taps++, child: const Text('Ir')),
      ),
    );
    double scale() =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Ir')),
    );
    await tester.pump();
    expect(scale(), lessThan(1));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(scale(), 1);
    expect(taps, 1);
  });

  testWidgets('EntranceIcon y AnimatedIconSwap terminan en reposo', (
    tester,
  ) async {
    await _show(
      tester,
      const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          EntranceIcon(child: Icon(Icons.star)),
          AnimatedIconSwap(child: Icon(Icons.favorite, key: ValueKey(1))),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
