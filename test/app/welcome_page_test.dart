import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/app/auth/welcome_deck.dart';

void main() {
  Future<void> pump(WidgetTester tester, {bool still = false}) =>
      tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: const Center(
              child: SizedBox(width: 360, height: 360, child: WelcomeDeck()),
            ),
          ),
        ),
      );

  // La tarjeta superior es la última que se pinta en la pila.
  String top(WidgetTester tester) =>
      tester.widgetList<Text>(find.textContaining('% compatible')).last.data!;

  testWidgets('ninguna tarjeta aparece ni desaparece de golpe', (tester) async {
    await pump(tester);
    var before = <String, double>{};
    var jump = 0.0;
    for (var frame = 0; frame < 600; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = <String, double>{
        for (final title in [
          'Fuerza',
          'Running',
          'Yoga y movilidad',
          'Funcional',
        ])
          title: tester
              .widget<Opacity>(
                find
                    .ancestor(
                      of: find.text(title),
                      matching: find.byType(Opacity),
                    )
                    .first,
              )
              .opacity,
      };
      for (final entry in now.entries) {
        final old = before[entry.key];
        if (old != null) jump = math.max(jump, (entry.value - old).abs());
      }
      before = now;
    }
    expect(jump, lessThan(.25));
  });

  testWidgets('sigue pasando tarjetas sin detenerse', (tester) async {
    await pump(tester);
    final seen = <String>[top(tester)];
    for (var frame = 0; frame < 900; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (top(tester) != seen.last) seen.add(top(tester));
    }
    // Da más de una vuelta completa al mazo.
    expect(seen.length, greaterThan(4));
  });

  testWidgets('mantener pulsado detiene el avance', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();
    final held = top(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(WelcomeDeck)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(top(tester), held);
    await finger.up();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(top(tester), isNot(held));
  });

  testWidgets('arrastrar la tarjeta muestra la siguiente', (tester) async {
    await pump(tester);
    await tester.pumpAndSettle();
    final first = top(tester);
    await tester.drag(find.byType(WelcomeDeck), const Offset(-250, 0));
    await tester.pumpAndSettle();
    expect(top(tester), isNot(first));
  });

  testWidgets('con movimiento reducido no avanza sola', (tester) async {
    await pump(tester, still: true);
    await tester.pump(const Duration(seconds: 10));
    expect(tester.hasRunningAnimations, isFalse);
    expect(top(tester), '92% compatible');
  });
}
