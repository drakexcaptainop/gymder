import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/coach_dashboard.dart';
import '../../../ui/ui.dart';
import 'coach_catalog_constants.dart';

/// Hoja inferior con el perfil completo del estudiante interesado (§8.2).
Future<void> showInterestedStudentSheet(
  BuildContext context, {
  required InterestedStudent student,
  required Future<void> Function() onAccept,
  required Future<void> Function() onDecline,
  VoidCallback? onReport,
  VoidCallback? onBlock,
}) {
  return showAppBottomSheet<void>(
    context,
    builder: (sheetContext) => _StudentSheetContent(
      student: student,
      onAccept: onAccept,
      onDecline: onDecline,
      onReport: onReport,
      onBlock: onBlock,
    ),
  );
}

class _StudentSheetContent extends StatefulWidget {
  const _StudentSheetContent({
    required this.student,
    required this.onAccept,
    required this.onDecline,
    this.onReport,
    this.onBlock,
  });

  final InterestedStudent student;
  final Future<void> Function() onAccept;
  final Future<void> Function() onDecline;
  final VoidCallback? onReport;
  final VoidCallback? onBlock;

  @override
  State<_StudentSheetContent> createState() => _StudentSheetContentState();
}

class _StudentSheetContentState extends State<_StudentSheetContent> {
  bool _isBusy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No pudimos completar la acción. Intenta nuevamente.';
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.student;
    final budget =
        '${CoachCatalog.formatPrice(s.budgetMin, s.currencyCode)} – ${CoachCatalog.formatPrice(s.budgetMax, s.currencyCode)} / mes';
    final distance = s.distanceKm == null
        ? 'Online'
        : 'A ${s.distanceKm!.toStringAsFixed(0)} km';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (widget.onReport != null || widget.onBlock != null)
                PopupMenuButton<String>(
                  tooltip: 'Más opciones',
                  icon: const Icon(LucideIcons.ellipsis, size: 20),
                  onSelected: (v) {
                    Navigator.of(context).pop();
                    if (v == 'report') widget.onReport?.call();
                    if (v == 'block') widget.onBlock?.call();
                  },
                  itemBuilder: (_) => [
                    if (widget.onReport != null)
                      const PopupMenuItem(
                        value: 'report',
                        child: Text('Reportar perfil'),
                      ),
                    if (widget.onBlock != null)
                      const PopupMenuItem(
                        value: 'block',
                        child: Text(
                          'Bloquear usuario',
                          style: TextStyle(color: AppColors.errorText),
                        ),
                      ),
                  ],
                ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(LucideIcons.x, size: 20),
              ),
            ],
          ),
          AppAvatar(
            name: s.studentName,
            imageUrl: s.studentAvatarPath,
            size: 84,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            s.age != null ? '${s.studentName}, ${s.age}' : s.studentName,
            style: AppTypography.section,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.center,
            children: [
              CompatPill(percentage: s.compatibilityScore),
              if (s.isSuperInterest)
                const AppBadge(
                  label: 'Super interés',
                  background: AppColors.cyan,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          AppCard(
            child: Column(
              children: [
                _InfoRow(label: 'Objetivo', value: s.goal),
                const Divider(height: 18, color: AppColors.lightGray),
                _InfoRow(
                  label: 'Nivel',
                  value: CoachCatalog.studentLevelLabel(s.level),
                ),
                const Divider(height: 18, color: AppColors.lightGray),
                _InfoRow(
                  label: 'Modalidad',
                  value: CoachCatalog.modalityFullLabel(s.modality),
                ),
                const Divider(height: 18, color: AppColors.lightGray),
                _InfoRow(label: 'Presupuesto', value: budget),
                const Divider(height: 18, color: AppColors.lightGray),
                _InfoRow(label: 'Distancia', value: distance),
                if (s.inquiredPlanTitle != null) ...[
                  const Divider(height: 18, color: AppColors.lightGray),
                  _InfoRow(
                    label: 'Plan consultado',
                    value: s.inquiredPlanTitle!,
                  ),
                ],
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.md),
            AppCard(errorText: _error),
          ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: 'Ahora no',
                  enabled: !_isBusy,
                  onPressed: () => _run(widget.onDecline),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: PrimaryButton(
                  label: 'Aceptar',
                  isLoading: _isBusy,
                  onPressed: () => _run(widget.onAccept),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: AppTypography.secondary),
        const SizedBox(width: AppSpacing.md),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: AppTypography.body.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
