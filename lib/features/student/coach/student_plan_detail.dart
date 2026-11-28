import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/session_controller.dart';
import '../../../core/dependencies.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/plan.dart';
import '../../../domain/models/swipe.dart';
import '../../../domain/services/analytics_service.dart';
import '../../../ui/ui.dart';
import '../student_actions.dart';
import '../student_resource.dart';
import '../student_support.dart';

const _paymentCopy = 'El pago se acuerda directamente con el coach.';

class StudentPlanDetailPage extends StatelessWidget {
  const StudentPlanDetailPage({super.key, required this.planId});
  final String planId;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => StudentPlanController(
      context.read<AppDependencies>(),
      context.read<SessionController>().user!.id,
      context.read<StudentActivity>(),
      planId,
    )..load(),
    child: const _PlanDetailView(),
  );
}

typedef StudentPlanData = ({Plan plan, Coach coach});

class StudentPlanController extends StudentResource<StudentPlanData> {
  StudentPlanController(
    this.dependencies,
    this.studentId,
    this.activity,
    String planId,
  ) : super(() async {
        final plan = await dependencies.getPlanDetail(planId);
        if (plan == null || !plan.isActive) return null;
        final coach = await dependencies.getCoachDetail(plan.coachId);
        if (coach == null || !coach.isAvailable || coach.isPaused) return null;
        final blocked = await dependencies.getBlockedUsers(studentId);
        if (blocked.contains(coach.id) || blocked.contains(coach.profileId)) {
          return null;
        }
        return (plan: plan, coach: coach);
      });

  final AppDependencies dependencies;
  final String studentId;
  final StudentActivity activity;
  bool _viewRecorded = false;
  SwipeResult? _request;

  @override
  Future<void> load() async {
    await super.load();
    final data = value;
    if (_viewRecorded || data == null || error != null) return;
    _viewRecorded = true;
    unawaited(
      trackStudentEvent(
        () => dependencies.analyticsService.track(
          name: AnalyticsEventName.planViewed,
          userId: studentId,
          properties: {'planId': data.plan.id, 'coachId': data.coach.id},
        ),
      ),
    );
  }

  Future<void> inquire(void Function(StudentChatIntent) open) async {
    final data = value!;
    final message =
        'Hola, me interesa el plan «${data.plan.title}». ¿Podrías contarme más?';
    final intent = await act(() async {
      if (_request == null) {
        _request = await dependencies.recordSwipe(
          studentId: studentId,
          coachId: data.coach.id,
          type: SwipeType.like,
          sessionId: activity.sessionId,
          message: message,
          inquiredPlanId: data.plan.id,
          inquiredPlanTitle: data.plan.title,
        );
        activity.changed(catalog: true);
        unawaited(
          trackStudentEvent(
            () => dependencies.analyticsService.track(
              name: AnalyticsEventName.planInquired,
              userId: studentId,
              properties: {'planId': data.plan.id, 'coachId': data.coach.id},
            ),
          ),
        );
      }
      final chat = await studentChatIntent(
        dependencies: dependencies,
        studentId: studentId,
        coach: data.coach,
        request: _request!.contactRequest,
        draft: message,
        planId: data.plan.id,
      );
      if (chat == null) {
        throw StateError('La consulta no tiene una solicitud asociada.');
      }
      return chat;
    }, retry: () => inquire(open));
    if (intent != null) open(intent);
  }
}

class _PlanDetailView extends StatelessWidget {
  const _PlanDetailView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<StudentPlanController>();
    final data = controller.value;
    return Scaffold(
      appBar: AppBar(title: const Text('Detalle del plan')),
      body: StudentResourceBody(
        resource: controller,
        emptyTitle: 'Este plan ya no está disponible',
        builder: (data) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            AppCard(child: PlanSummary(plan: data.plan, detail: true)),
            _PlanSection('Descripción', data.plan.description),
            _PlanSection('A quién va dirigido', data.plan.targetAudience),
            _PlanSection('Requisitos', data.plan.requirements),
            _PlanSection(
              'Política de cancelación',
              data.plan.cancellationPolicy,
            ),
            const SizedBox(height: 20),
            const Text(_paymentCopy, style: AppTypography.secondary),
          ],
        ),
      ),
      bottomNavigationBar:
          data == null || controller.loading || controller.error != null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (controller.actionError case final error?)
                    StudentActionError(error, retry: controller.retryAction),
                  PrimaryButton(
                    label: 'Consultar este plan',
                    isLoading: controller.busy,
                    onPressed: () => controller.inquire((intent) {
                      if (context.mounted) intent.open(context);
                    }),
                  ),
                ],
              ),
            ),
    );
  }
}

class PlanSummary extends StatelessWidget {
  const PlanSummary({super.key, required this.plan, this.detail = false});
  final Plan plan;
  final bool detail;

  @override
  Widget build(BuildContext context) {
    final cost = priceLabel(plan.price, plan.currencyCode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.isPopular) ...[
          const AppBadge(label: 'Más popular'),
          const SizedBox(height: 6),
        ],
        Text(
          plan.title,
          style: detail ? AppTypography.title : AppTypography.section,
        ),
        const SizedBox(height: 5),
        Text(
          '$cost ${plan.billingPeriod == PlanBillingPeriod.monthly ? '/ mes' : 'total'}',
          style: AppTypography.section,
        ),
        Text(
          [
            if (plan.durationWeeks case final weeks?)
              '$weeks ${weeks == 1 ? 'semana' : 'semanas'}',
            modalityLabel(plan.modality),
          ].join(' · '),
          style: AppTypography.secondary,
        ),
        const SizedBox(height: 10),
        if (detail) const Text('Qué incluye', style: AppTypography.label),
        if (plan.sessionsPerWeek case final sessions?)
          _Included(
            '$sessions ${sessions == 1 ? 'sesión' : 'sesiones'} por semana',
          ),
        for (final item
            in detail
                ? plan.includes
                : plan.includes.take(plan.sessionsPerWeek == null ? 6 : 5))
          _Included(item),
        if (plan.includes.isEmpty && plan.sessionsPerWeek == null)
          const Text(
            'Consulta los detalles con el coach.',
            style: AppTypography.secondary,
          ),
      ],
    );
  }
}

class _Included extends StatelessWidget {
  const _Included(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(LucideIcons.check, size: 16),
        const SizedBox(width: 7),
        Expanded(child: Text(label, style: AppTypography.secondary)),
      ],
    ),
  );
}

class _PlanSection extends StatelessWidget {
  const _PlanSection(this.title, this.text);
  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTypography.section),
        const SizedBox(height: 5),
        Text(text ?? 'Consulta con el coach.'),
      ],
    ),
  );
}
