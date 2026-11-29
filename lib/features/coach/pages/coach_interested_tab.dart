import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/dependencies.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/auth/app_user.dart';
import '../../../domain/models/coach_dashboard.dart';
import '../../../ui/ui.dart';
import '../../messages/pages/chat_page.dart';
import '../../messages/utils/adaptive_route.dart';
import '../../messages/widgets/moderation_sheet.dart';
import '../controllers/coach_interested_controller.dart';
import '../widgets/coach_catalog_constants.dart';
import '../widgets/interested_student_sheet.dart';

/// Pestaña de Interesados del coach (§8.2).
class CoachInterestedTab extends StatefulWidget {
  const CoachInterestedTab({
    super.key,
    this.coachId,
    this.coachProfileId,
    this.displayName,
    this.preferences,
  });

  final String? coachId;
  final String? coachProfileId;
  final String? displayName;
  final AppPreferences? preferences;

  @override
  State<CoachInterestedTab> createState() => _CoachInterestedTabState();
}

class _CoachInterestedTabState extends State<CoachInterestedTab> {
  late CoachInterestedController _controller;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  void _initController() {
    final deps = context.read<AppDependencies>();
    final hasExplicitIdentity =
        widget.coachId != null || widget.coachProfileId != null;
    _controller = CoachInterestedController(
      coachId: hasExplicitIdentity ? widget.coachId : deps.currentCoachId,
      coachProfileId: widget.coachProfileId ?? deps.currentCoachProfileId,
      displayName: widget.displayName,
      ensureCoachProfile: deps.ensureCoachProfile,
      getInterestedStudents: deps.getInterestedStudents,
      getAllCoachPlans: deps.getAllCoachPlans,
      resolveContactRequest: deps.resolveContactRequest,
      findConversation: deps.findConversationBetween,
      reportContent: deps.reportContent,
      blockUser: deps.blockUser,
      analytics: deps.analyticsService,
    );
    _controller.load();
  }

  @override
  void didUpdateWidget(covariant CoachInterestedTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coachId != widget.coachId ||
        oldWidget.coachProfileId != widget.coachProfileId) {
      _controller.dispose();
      _initController();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _acceptAndOpenChat(InterestedStudent student) async {
    try {
      final conversationId = await _controller.accept(student);
      if (!mounted) return;
      AppSnack.show(context, 'Match creado con ${student.studentName}');
      if (conversationId != null) {
        await Navigator.of(context).push(
          adaptivePageRoute<void>(
            context,
            (_) => ChatPage(
              conversationId: conversationId,
              role: UserRole.coach,
              inquiredPlanTitle: student.inquiredPlanTitle,
              otherDisplayName: student.studentName,
              otherAvatarPath: student.studentAvatarPath,
              otherProfileId: student.studentId,
              profileId: _controller.coachProfileId,
              coachId: _controller.coachId,
              preferences: widget.preferences,
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnack.show(
          context,
          'No pudimos aceptar esta solicitud. Intenta de nuevo.',
          isError: true,
        );
      }
    }
  }

  Future<void> _decline(InterestedStudent student) async {
    try {
      await _controller.decline(student);
      if (mounted) {
        AppSnack.show(context, 'Lo ocultamos de tu lista');
      }
    } catch (_) {
      if (mounted) {
        AppSnack.show(
          context,
          'No pudimos actualizar la solicitud.',
          isError: true,
        );
      }
    }
  }

  Future<void> _openStudentSheet(InterestedStudent student) async {
    String? openedConvId;
    var accepted = false;
    var declined = false;
    await showInterestedStudentSheet(
      context,
      student: student,
      onAccept: () async {
        openedConvId = await _controller.accept(student);
        accepted = true;
      },
      onDecline: () async {
        await _controller.decline(student);
        declined = true;
      },
      onReport: () async {
        final ok = await showReportSheet(
          context,
          targetName: student.studentName,
          onSubmit: (reason, details) => _controller.reportStudent(
            student: student,
            reason: reason,
            details: details,
          ),
        );
        if (ok == true && mounted) {
          AppSnack.show(context, 'Reporte enviado.');
        }
      },
      onBlock: () async {
        try {
          await _controller.blockStudent(student);
          if (mounted) {
            AppSnack.show(context, 'Usuario bloqueado.');
          }
        } catch (_) {
          if (mounted) {
            AppSnack.show(
              context,
              'No pudimos bloquear a este usuario. Intenta de nuevo.',
              isError: true,
            );
          }
        }
      },
    );
    if (!mounted) return;
    if (accepted) {
      AppSnack.show(context, 'Match creado con ${student.studentName}');
      if (openedConvId != null) {
        await Navigator.of(context).push(
          adaptivePageRoute<void>(
            context,
            (_) => ChatPage(
              conversationId: openedConvId!,
              role: UserRole.coach,
              inquiredPlanTitle: student.inquiredPlanTitle,
              otherDisplayName: student.studentName,
              otherAvatarPath: student.studentAvatarPath,
              otherProfileId: student.studentId,
              profileId: _controller.coachProfileId,
              coachId: _controller.coachId,
              preferences: widget.preferences,
            ),
          ),
        );
      }
    } else if (declined) {
      AppSnack.show(context, 'Lo ocultamos de tu lista');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<CoachInterestedController>.value(
      value: _controller,
      child: Scaffold(
        body: SafeArea(
          child: Consumer<CoachInterestedController>(
            builder: (context, controller, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.lg,
                      AppSpacing.page,
                      AppSpacing.xs,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Interesados', style: AppTypography.title),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          controller.isLoading
                              ? 'Cargando solicitudes…'
                              : '${controller.students.length} ${controller.students.length == 1 ? 'estudiante espera' : 'estudiantes esperan'} tu respuesta',
                          style: AppTypography.secondary,
                        ),
                      ],
                    ),
                  ),
                  _FiltersStrip(controller: controller),
                  Expanded(child: _buildContent(controller)),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildContent(CoachInterestedController controller) {
    if (controller.isLoading) {
      return const _InterestedLoadingSkeleton();
    }
    if (controller.errorMessage != null) {
      return Center(
        child: ErrorState(
          message: controller.errorMessage!,
          onRetry: controller.load,
        ),
      );
    }
    if (controller.students.isEmpty) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.page),
        child: Column(
          children: [
            EmptyState(
              icon: LucideIcons.users,
              title: controller.hasActiveFilters
                  ? 'Sin resultados con estos filtros'
                  : 'Sin interesados por ahora',
              message: controller.hasActiveFilters
                  ? 'Prueba limpiar los filtros para ver a todos tus interesados.'
                  : 'Cuando un estudiante muestre interés en entrenar contigo aparecerá aquí.',
              actionLabel: controller.hasActiveFilters
                  ? 'Limpiar filtros'
                  : null,
              onAction: controller.hasActiveFilters
                  ? controller.clearFilters
                  : null,
            ),
            if (!controller.hasActiveFilters) ...[
              const SizedBox(height: AppSpacing.sm),
              const AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Consejos para recibir más interés',
                      style: AppTypography.label,
                    ),
                    SizedBox(height: AppSpacing.md),
                    _TipRow(text: 'Sube al menos 5 fotos entrenando'),
                    SizedBox(height: AppSpacing.sm),
                    _TipRow(text: 'Agrega un plan "Más popular"'),
                    SizedBox(height: AppSpacing.sm),
                    _TipRow(text: 'Completa la verificación de tu perfil'),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.navy,
      onRefresh: controller.load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.xl,
        ),
        itemCount: controller.students.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (context, index) {
          final student = controller.students[index];
          final isBusy = controller.busyRequestId == student.requestId;
          return _InterestedStudentCard(
            student: student,
            isBusy: isBusy,
            disabled: controller.busyRequestId != null && !isBusy,
            onViewProfile: () => _openStudentSheet(student),
            onDecline: () => _decline(student),
            onAccept: () => _acceptAndOpenChat(student),
          );
        },
      ),
    );
  }
}

class _FiltersStrip extends StatelessWidget {
  const _FiltersStrip({required this.controller});

  final CoachInterestedController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 50,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.page,
              vertical: AppSpacing.xs,
            ),
            children: [
              AppChip(
                label: 'Todos',
                selected: !controller.hasActiveFilters,
                onSelected: (_) => controller.clearFilters(),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppChip(
                label: 'Consultaron un plan',
                selected:
                    controller.onlyWithInquiredPlan &&
                    controller.selectedPlanId == null,
                onSelected: (on) =>
                    controller.setPlanFilter(planId: null, onlyWithPlan: on),
              ),
              for (final plan in controller.coachPlans) ...[
                const SizedBox(width: AppSpacing.sm),
                AppChip(
                  label: 'Plan: ${plan.title}',
                  selected: controller.selectedPlanId == plan.id,
                  onSelected: (on) => controller.setPlanFilter(
                    planId: on ? plan.id : null,
                    onlyWithPlan: false,
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(
          height: 50,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.page,
              vertical: AppSpacing.xs,
            ),
            children: [
              for (final goal in CoachCatalog.studentGoals) ...[
                AppChip(
                  label: goal,
                  selected: controller.selectedGoal == goal,
                  onSelected: (on) =>
                      controller.setGoalFilter(on ? goal : null),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _InterestedStudentCard extends StatelessWidget {
  const _InterestedStudentCard({
    required this.student,
    required this.isBusy,
    required this.disabled,
    required this.onViewProfile,
    required this.onDecline,
    required this.onAccept,
  });

  final InterestedStudent student;
  final bool isBusy;
  final bool disabled;
  final VoidCallback onViewProfile;
  final VoidCallback onDecline;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final budget =
        '${CoachCatalog.formatPrice(student.budgetMin, student.currencyCode)}–${CoachCatalog.formatPrice(student.budgetMax, student.currencyCode)}/mes';
    final distance = student.distanceKm == null
        ? 'Online'
        : 'a ${student.distanceKm!.toStringAsFixed(0)} km';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: student.isSuperInterest ? AppColors.cyan : AppColors.lightGray,
          width: student.isSuperInterest ? 2 : 1,
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppAvatar(
                name: student.studentName,
                imageUrl: student.studentAvatarPath,
                size: 52,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          student.age != null
                              ? '${student.studentName}, ${student.age}'
                              : student.studentName,
                          style: AppTypography.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (student.isSuperInterest)
                          const AppBadge(
                            label: 'Super interés',
                            background: AppColors.cyan,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${student.goal} · ${CoachCatalog.studentLevelLabel(student.level)}',
                      style: AppTypography.secondary,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppBadge(label: '${student.compatibilityScore}%'),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              Text(
                CoachCatalog.modalityLabel(student.modality),
                style: AppTypography.secondary,
              ),
              Text(budget, style: AppTypography.secondary),
              Text(distance, style: AppTypography.secondary),
            ],
          ),
          if (student.inquiredPlanTitle != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.lightGray,
                borderRadius: BorderRadius.circular(AppRadii.control),
              ),
              child: Text(
                'Consultó: ${student.inquiredPlanTitle}',
                style: AppTypography.secondary.copyWith(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: 'Ver perfil',
                  enabled: !disabled && !isBusy,
                  onPressed: onViewProfile,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: SecondaryButton(
                  label: 'Ahora no',
                  enabled: !disabled && !isBusy,
                  onPressed: onDecline,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: PrimaryButton(
                  label: 'Aceptar',
                  enabled: !disabled,
                  isLoading: isBusy,
                  onPressed: onAccept,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TipRow extends StatelessWidget {
  const _TipRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(LucideIcons.check, size: 18, color: AppColors.navy),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: AppTypography.body)),
      ],
    );
  }
}

class _InterestedLoadingSkeleton extends StatelessWidget {
  const _InterestedLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.page),
      itemCount: 3,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (_, _) => const SkeletonBox(height: 164),
    );
  }
}
