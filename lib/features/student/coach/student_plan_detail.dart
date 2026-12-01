import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/session_controller.dart';
import '../../../core/dependencies.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/contact_request.dart';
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
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey((user.id, planId)),
      create: (context) => StudentPlanController(
        context.read<AppDependencies>(),
        user.id,
        context.read<StudentActivity>(),
        planId,
      )..load(),
      child: const _PlanDetailView(),
    );
  }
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

  Future<void> inquire({
    required void Function(StudentChatIntent) open,
    required void Function(String) showMessage,
  }) async {
    final data = value!;
    final message =
        'Hola, me interesa el plan «${data.plan.title}». ¿Podrías contarme más?';
    await act(() async {
      final chat = await studentChatIntent(
        dependencies: dependencies,
        studentId: studentId,
        coach: data.coach,
        draft: message,
        planId: data.plan.id,
        planTitle: data.plan.title,
      );
      final String? feedback;
      if (chat != null) {
        feedback = null;
      } else {
        final requests = await dependencies.getMyContactRequests(studentId);
        final pending = requests
            .where(
              (request) =>
                  request.coachId == data.coach.id &&
                  request.status == ContactRequestStatus.pending,
            )
            .firstOrNull;
        final request =
            pending ??
            (await dependencies.recordSwipe(
              studentId: studentId,
              coachId: data.coach.id,
              type: SwipeType.favorite,
              sessionId: activity.sessionId,
              message: message,
              inquiredPlanId: data.plan.id,
              inquiredPlanTitle: data.plan.title,
            )).contactRequest;
        if (request == null) {
          throw StateError('La consulta no tiene una solicitud asociada.');
        }
        if (pending == null) activity.changed(catalog: true);
        if (request.message == message &&
            request.inquiredPlanId == data.plan.id) {
          feedback =
              'Consulta enviada. Podrás escribir cuando el coach acepte.';
        } else {
          await savePendingPlanDraft(
            dependencies,
            request.id,
            draft: message,
            title: data.plan.title,
          );
          feedback =
              'Consulta guardada. Podrás enviarla cuando el coach acepte.';
        }
      }
      unawaited(
        trackStudentEvent(
          () => dependencies.analyticsService.track(
            name: AnalyticsEventName.planInquired,
            userId: studentId,
            properties: {'planId': data.plan.id, 'coachId': data.coach.id},
          ),
        ),
      );
      if (chat != null) open(chat);
      if (feedback != null) showMessage(feedback);
    }, retry: () => inquire(open: open, showMessage: showMessage));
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
            AppCard(
              backgroundColor: data.plan.isPopular
                  ? AppColors.navy
                  : AppColors.white,
              child: PlanSummary(plan: data.plan, detail: true),
            ),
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
                    onPressed: () => controller.inquire(
                      open: (intent) {
                        if (context.mounted) intent.open(context);
                      },
                      showMessage: (message) {
                        if (context.mounted) AppSnack.show(context, message);
                      },
                    ),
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
    final foreground = plan.isPopular ? AppColors.white : AppColors.navy;
    final secondary = plan.isPopular
        ? AppTypography.secondary.copyWith(color: AppColors.white)
        : AppTypography.secondary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.isPopular) ...[
          const AppBadge(label: 'Más popular'),
          const SizedBox(height: 6),
        ],
        Text(
          plan.title,
          style: (detail ? AppTypography.title : AppTypography.section)
              .copyWith(color: foreground),
        ),
        const SizedBox(height: 5),
        Text(
          '$cost ${plan.billingPeriod == PlanBillingPeriod.monthly ? '/ mes' : 'total'}',
          style: AppTypography.section.copyWith(color: foreground),
        ),
        Text(
          [
            if (plan.durationWeeks case final weeks?)
              '$weeks ${weeks == 1 ? 'semana' : 'semanas'}',
            modalityLabel(plan.modality),
          ].join(' · '),
          style: secondary,
        ),
        const SizedBox(height: 10),
        if (detail)
          Text(
            'Qué incluye',
            style: AppTypography.label.copyWith(color: foreground),
          ),
        if (plan.sessionsPerWeek case final sessions?)
          _Included(
            '$sessions ${sessions == 1 ? 'sesión' : 'sesiones'} por semana',
            style: secondary,
            iconColor: plan.isPopular ? AppColors.lime : AppColors.navy,
          ),
        for (final item
            in detail
                ? plan.includes
                : plan.includes.take(plan.sessionsPerWeek == null ? 6 : 5))
          _Included(
            item,
            style: secondary,
            iconColor: plan.isPopular ? AppColors.lime : AppColors.navy,
          ),
        if (plan.includes.isEmpty && plan.sessionsPerWeek == null)
          Text('Consulta los detalles con el coach.', style: secondary),
      ],
    );
  }
}

class _Included extends StatelessWidget {
  const _Included(this.label, {required this.style, required this.iconColor});
  final String label;
  final TextStyle style;
  final Color iconColor;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(LucideIcons.check, size: 16, color: iconColor),
        const SizedBox(width: 7),
        Expanded(child: Text(label, style: style)),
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
        Semantics(
          header: true,
          child: Text(title, style: AppTypography.section),
        ),
        const SizedBox(height: 5),
        Text(text ?? 'Consulta con el coach.'),
      ],
    ),
  );
}
