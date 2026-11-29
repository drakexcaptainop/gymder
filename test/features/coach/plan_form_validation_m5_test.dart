import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/models/plan.dart';
import 'package:gymder/features/coach/pages/coach_plan_form_page.dart';

void main() {
  group('M5: cupo de activación y validación de ítems en formulario de plan', () {
    testWidgets(
      'deshabilita el toggle Plan activo con motivo cuando ya hay 5 planes activos',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: CoachPlanFormPage(
              coachId: 'coach_carlos',
              coachName: 'Carlos',
              canActivateNewPlan: false,
              onSave: (plan, {required isNew}) async => null,
            ),
          ),
        );

        await tester.scrollUntilVisible(
          find.text('Plan activo'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Llegaste al máximo de 5 planes activos'),
          findsOneWidget,
        );

        final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
        final activeSwitch = switches.last;
        expect(activeSwitch.value, isFalse);
        expect(activeSwitch.onChanged, isNull);
      },
    );

    testWidgets(
      'impide guardar un plan nuevo sin al menos 3 ítems en Qué incluye',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var saveCalled = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: CoachPlanFormPage(
              coachId: 'coach_carlos',
              coachName: 'Carlos',
              onSave: (plan, {required isNew}) async {
                saveCalled = true;
                return null;
              },
            ),
          ),
        );

        // Nombre válido, pero sin ítems en "Qué incluye"
        await tester.enterText(find.byType(TextField).first, 'Plan Fuerza');
        await tester.scrollUntilVisible(
          find.text('Guardar plan'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guardar plan'));
        await tester.pumpAndSettle();

        expect(saveCalled, isFalse);
        await tester.scrollUntilVisible(
          find.text('Agrega al menos 3 ítems en "Qué incluye".'),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text('Agrega al menos 3 ítems en "Qué incluye".'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'permite guardar un plan legado que ya tenía menos de 3 ítems sin bloquear su edición',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        Plan? savedPlan;
        const legacyPlan = Plan(
          id: 'plan_legacy',
          coachId: 'coach_carlos',
          title: 'Plan Legado',
          price: 180,
          currencyCode: 'BOB',
          includes: ['Rutina mensual'],
          isActive: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(),
            home: CoachPlanFormPage(
              coachId: 'coach_carlos',
              coachName: 'Carlos',
              existingPlan: legacyPlan,
              onSave: (plan, {required isNew}) async {
                savedPlan = plan;
                return null;
              },
            ),
          ),
        );

        await tester.scrollUntilVisible(
          find.text('Guardar plan'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guardar plan'));
        await tester.pumpAndSettle();

        expect(savedPlan, isNotNull);
        expect(savedPlan!.includes, ['Rutina mensual']);
      },
    );
  });
}
