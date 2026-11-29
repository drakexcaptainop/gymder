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
import '../controllers/coach_dashboard_controller.dart';
import '../widgets/coach_catalog_constants.dart';
import '../widgets/coach_toggle_row.dart';
import '../widgets/daily_interest_bar_chart.dart';
import '../widgets/interested_student_sheet.dart';
import '../widgets/segmented_selector.dart';
import 'coach_interested_tab.dart';
import 'coach_onboarding_page.dart';
import 'coach_profile_review_page.dart';

/// Pestaña Panel del coach (§8.1).
class CoachDashboardTab extends StatefulWidget {
  const CoachDashboardTab({
    super.key,
    this.coachId,
    this.coachProfileId,
    this.displayName,
    this.preferences,
    this.onViewAllInterested,
    this.onOpenProfileEditor,
  });

  final String? coachId;
  final String? coachProfileId;
  final String? displayName;
  final AppPreferences? preferences;
  final VoidCallback? onViewAllInterested;
  final VoidCallback? onOpenProfileEditor;

  @override
  State<CoachDashboardTab> createState() => _CoachDashboardTabState();
}

class _CoachDashboardTabState extends State<CoachDashboardTab> {
  late CoachDashboardController _controller;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  void _initController() {
    final deps = context.read<AppDependencies>();
    final hasExplicitIdentity =
        widget.coachId != null || widget.coachProfileId != null;
    _controller = CoachDashboardController(
      coachId: hasExplicitIdentity ? widget.coachId : deps.currentCoachId,
      coachProfileId: hasExplicitIdentity
          ? widget.coachProfileId
          : deps.currentCoachProfileId,
      displayName: widget.displayName,
      ensureCoachProfile: deps.ensureCoachProfile,
      getCoachProfile: deps.getCoachProfile,
      setCoachVisibility: deps.setCoachVisibility,
      setCoachPaused: deps.setCoachPaused,
      getMetrics: deps.getCoachDashboardMetrics,
      getInterestedStudents: deps.getInterestedStudents,
      resolveContactRequest: deps.resolveContactRequest,
      findConversation: deps.findConversationBetween,
      reportContent: deps.reportContent,
      blockUser: deps.blockUser,
      analytics: deps.analyticsService,
      preferences: widget.preferences ?? deps.preferences,
      onProfileChanged: deps.coachProfileRepository.onProfileChanged,
    );
    _controller.load();
  }

  @override
  void didUpdateWidget(covariant CoachDashboardTab oldWidget) {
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

  void _openAllInterested() {
    if (widget.onViewAllInterested != null) {
      widget.onViewAllInterested!();
      return;
    }
    Navigator.of(context).push(
      adaptivePageRoute<void>(
        context,
        (_) => Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Volver',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(LucideIcons.chevronLeft, size: 24),
            ),
            title: const Text('Interesados'),
          ),
          body: CoachInterestedTab(
            coachId: _controller.coachId,
            coachProfileId: _controller.effectiveProfileId,
            preferences: widget.preferences,
          ),
        ),
      ),
    );
  }

  Future<void> _resumeOnboardingDraft() async {
    await Navigator.of(context).push(
      adaptivePageRoute<void>(
        context,
        (routeContext) => CoachOnboardingPage(
          coachId: _controller.coachId,
          profileId: _controller.effectiveProfileId,
          displayName: _controller.profile?.publicName ?? widget.displayName,
          preferences: widget.preferences,
          onCompleted: () => Navigator.of(routeContext).maybePop(),
        ),
      ),
    );
    if (mounted) await _controller.load();
  }

  Future<void> _openReviewScreen() async {
    final profile = _controller.profile;
    if (profile == null) return;
    await Navigator.of(context).push(
      adaptivePageRoute<bool>(
        context,
        (_) => CoachProfileReviewPage(
          profile: profile,
          onResumeOrShow: () => _controller.toggleVisibility(true),
          onEditProfile: widget.onOpenProfileEditor,
        ),
      ),
    );
    if (mounted) await _controller.load();
  }

  Future<void> _openRecentStudent(InterestedStudent student) async {
    String? openedConvId;
    var accepted = false;
    var declined = false;
    await showInterestedStudentSheet(
      context,
      student: student,
      onAccept: () async {
        openedConvId = await _controller.acceptStudent(student);
        accepted = true;
      },
      onDecline: () async {
        await _controller.declineStudent(student);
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
              profileId: _controller.effectiveProfileId,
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
    return ChangeNotifierProvider<CoachDashboardController>.value(
      value: _controller,
      child: Scaffold(
        body: SafeArea(
          child: Consumer<CoachDashboardController>(
            builder: (context, controller, _) {
              if (controller.isLoading && controller.metrics == null) {
                return const _DashboardLoadingSkeleton();
              }
              if (controller.errorMessage != null &&
                  controller.metrics == null) {
                return Center(
                  child: ErrorState(
                    message: controller.errorMessage!,
                    onRetry: controller.load,
                  ),
                );
              }

              final profile = controller.profile;
              final completion = controller.completion;
              final metrics = controller.metrics;
              final isHidden = profile != null && !profile.isLiveInFeed;

              return RefreshIndicator(
                color: AppColors.navy,
                onRefresh: controller.load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.lg,
                    AppSpacing.page,
                    AppSpacing.xl,
                  ),
                  children: [
                    Text(
                      'Hola, ${controller.firstName}',
                      style: AppTypography.secondary,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    const Text('Panel', style: AppTypography.title),
                    const SizedBox(height: AppSpacing.lg),
                    if (controller.hasPendingOnboardingDraft) ...[
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Tienes un registro sin terminar (paso ${controller.pendingDraftStep} de 5)',
                              style: AppTypography.body.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            const Text(
                              'Retoma exactamente donde lo dejaste con todos tus datos guardados.',
                              style: AppTypography.secondary,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            PrimaryButton(
                              label: 'Continuar registro',
                              icon: LucideIcons.arrowRight,
                              onPressed: _resumeOnboardingDraft,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    if (isHidden) ...[
                      _HiddenProfileBanner(
                        profile: profile,
                        isEligible: completion?.isEligibleForFeed ?? false,
                        onTap: _openReviewScreen,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    if (profile != null && completion != null) ...[
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Perfil completo al ${completion.percentage}%',
                                    style: AppTypography.body.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                AppBadge(
                                  label: completion.percentage >= 100
                                      ? 'Completo'
                                      : 'Pendiente',
                                  background: completion.percentage >= 100
                                      ? AppColors.lime
                                      : AppColors.lightGray,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: completion.percentage / 100,
                                minHeight: 5,
                                backgroundColor: AppColors.lightGray,
                                color: AppColors.lime,
                              ),
                            ),
                            if (completion.pendingItems.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.md),
                              for (final item in completion.pendingItems)
                                InkWell(
                                  onTap:
                                      widget.onOpenProfileEditor ??
                                      _openReviewScreen,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          LucideIcons.plus,
                                          size: 16,
                                          color: AppColors.navy,
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Expanded(
                                          child: Text(
                                            item,
                                            style: AppTypography.secondary
                                                .copyWith(
                                                  color: AppColors.navy,
                                                ),
                                          ),
                                        ),
                                        const Icon(
                                          LucideIcons.chevronRight,
                                          size: 16,
                                          color: AppColors.blueGray,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                            const Divider(
                              height: 22,
                              color: AppColors.lightGray,
                            ),
                            CoachToggleRow(
                              title: 'Perfil visible en el feed',
                              subtitle: completion.isEligibleForFeed
                                  ? null
                                  : 'Completa pasos 1–3 y 3 fotos para aparecer',
                              value: profile.visible && !profile.isPaused,
                              enabled: !controller.isTogglingVisibility,
                              onChanged: (value) async {
                                final ok = await controller.toggleVisibility(
                                  value,
                                );
                                if (!context.mounted) return;
                                if (!ok) {
                                  AppSnack.show(
                                    context,
                                    'No pudimos cambiar la visibilidad.',
                                    isError: true,
                                  );
                                } else if (value &&
                                    !completion.isEligibleForFeed) {
                                  AppSnack.show(
                                    context,
                                    'Completa pasos 1–3 y sube 3 fotos para entrar al feed.',
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    CoachSegmentedSelector<DashboardRange>(
                      options: const [
                        (value: DashboardRange.days7, label: '7 días'),
                        (value: DashboardRange.days30, label: '30 días'),
                        (value: DashboardRange.days90, label: '90 días'),
                      ],
                      selected: controller.range,
                      enabled: !controller.isLoadingMetrics,
                      onSelected: controller.setRange,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (controller.isLoadingMetrics)
                      const Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: SkeletonBox(height: 100)),
                              SizedBox(width: AppSpacing.md),
                              Expanded(child: SkeletonBox(height: 100)),
                            ],
                          ),
                          SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Expanded(child: SkeletonBox(height: 100)),
                              SizedBox(width: AppSpacing.md),
                              Expanded(child: SkeletonBox(height: 100)),
                            ],
                          ),
                        ],
                      )
                    else if (controller.metricsError != null)
                      AppCard(
                        child: ErrorState(
                          title: 'Sin métricas actualizadas',
                          message: controller.metricsError!,
                          onRetry: controller.retryMetrics,
                        ),
                      )
                    else if (metrics != null) ...[
                      _MetricsGrid(metrics: metrics),
                      const SizedBox(height: AppSpacing.lg),
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Interés por día',
                              style: AppTypography.body.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            DailyInterestBarChart(
                              points: metrics.dailyInterest,
                              range: metrics.range,
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    SectionHeader(
                      title: 'Interés reciente',
                      actionLabel: 'Ver todos',
                      onAction: _openAllInterested,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (controller.recentInterested.isEmpty)
                      const AppCard(
                        child: Text(
                          'Todavía no tienes nuevos interesados pendientes.',
                          style: AppTypography.secondary,
                        ),
                      )
                    else
                      AppCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.xs,
                        ),
                        child: Column(
                          children: [
                            for (
                              var i = 0;
                              i < controller.recentInterested.length;
                              i++
                            ) ...[
                              if (i > 0)
                                const Divider(
                                  height: 1,
                                  color: AppColors.lightGray,
                                ),
                              _RecentInterestRow(
                                student: controller.recentInterested[i],
                                onTap: () => _openRecentStudent(
                                  controller.recentInterested[i],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HiddenProfileBanner extends StatelessWidget {
  const _HiddenProfileBanner({
    required this.profile,
    required this.isEligible,
    required this.onTap,
  });

  final dynamic profile;
  final bool isEligible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = !isEligible
        ? 'Tu perfil está oculto porque aún faltan requisitos para aparecer en el feed.'
        : (profile.isPaused as bool)
        ? 'Tu perfil está pausado y no aparece en el feed.'
        : 'Tu perfil está oculto y no aparece en el feed.';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            const Icon(
              LucideIcons.eyeOff,
              size: 20,
              color: AppColors.errorText,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                text,
                style: AppTypography.secondary.copyWith(color: AppColors.navy),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              'Revisar',
              style: AppTypography.label.copyWith(color: AppColors.navy),
            ),
            const Icon(
              LucideIcons.chevronRight,
              size: 16,
              color: AppColors.navy,
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({required this.metrics});

  final CoachDashboardMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _MetricCard(label: 'Visitas al perfil', metric: metrics.profileViews),
      _MetricCard(label: '"Me interesa"', metric: metrics.interestsReceived),
      _MetricCard(label: 'Matches', metric: metrics.matches),
      _MetricCard(label: 'Consultas de planes', metric: metrics.planInquiries),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final scaledFont = MediaQuery.textScalerOf(context).scale(14);
        final useSingleColumn =
            constraints.maxWidth < 330 || scaledFont >= 18.5;
        if (useSingleColumn) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.md),
                cards[i],
              ],
            ],
          );
        }
        return Column(
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: cards[1]),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[2]),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(child: cards[3]),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.metric});

  final String label;
  final MetricWithDelta metric;

  @override
  Widget build(BuildContext context) {
    final pct = metric.deltaPercentage.round();
    final isNegative = metric.delta < 0;
    final sign = pct > 0 ? '+' : '';
    final deltaText = '$sign$pct% vs. periodo anterior';

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTypography.secondary.copyWith(fontSize: 12),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${metric.currentValue}',
            style: AppTypography.title.copyWith(fontSize: 24),
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  isNegative ? LucideIcons.trendingDown : LucideIcons.trendingUp,
                  size: 13,
                  color: isNegative ? AppColors.errorText : AppColors.navy,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  deltaText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label.copyWith(
                    fontSize: 11,
                    color: isNegative ? AppColors.errorText : AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentInterestRow extends StatelessWidget {
  const _RecentInterestRow({required this.student, required this.onTap});

  final InterestedStudent student;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          children: [
            AppAvatar(
              name: student.studentName,
              imageUrl: student.studentAvatarPath,
              size: 44,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    student.studentName,
                    style: AppTypography.body.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${student.goal} · ${CoachCatalog.studentLevelLabel(student.level)}',
                    style: AppTypography.secondary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (student.isSuperInterest) ...[
              const SizedBox(width: AppSpacing.sm),
              const AppBadge(label: 'Super', background: AppColors.cyan),
            ],
          ],
        ),
      ),
    );
  }
}

class _DashboardLoadingSkeleton extends StatelessWidget {
  const _DashboardLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.page),
      children: const [
        SkeletonBox(width: 110, height: 14, radius: 6),
        SizedBox(height: AppSpacing.sm),
        SkeletonBox(width: 140, height: 28, radius: 8),
        SizedBox(height: AppSpacing.lg),
        SkeletonBox(height: 150),
        SizedBox(height: AppSpacing.lg),
        SkeletonBox(height: 48, radius: 12),
        SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(child: SkeletonBox(height: 100)),
            SizedBox(width: AppSpacing.md),
            Expanded(child: SkeletonBox(height: 100)),
          ],
        ),
        SizedBox(height: AppSpacing.md),
        SkeletonBox(height: 180),
      ],
    );
  }
}
