import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/services/moderation_service.dart';
import '../../../ui/ui.dart';

/// Hoja inferior para reportar un mensaje o usuario con [ModerationService].
Future<bool?> showReportSheet(
  BuildContext context, {
  required String targetName,
  required Future<void> Function(ReportReason reason, String? details) onSubmit,
}) {
  return showAppBottomSheet<bool>(
    context,
    builder: (_) =>
        _ReportSheetBody(targetName: targetName, onSubmit: onSubmit),
  );
}

class _ReportSheetBody extends StatefulWidget {
  const _ReportSheetBody({required this.targetName, required this.onSubmit});

  final String targetName;
  final Future<void> Function(ReportReason reason, String? details) onSubmit;

  @override
  State<_ReportSheetBody> createState() => _ReportSheetBodyState();
}

class _ReportSheetBodyState extends State<_ReportSheetBody> {
  ReportReason _selected = ReportReason.inappropriateContent;
  final _detailsController = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  static const _reasons = <(ReportReason, String)>[
    (ReportReason.inappropriateContent, 'Contenido inapropiado'),
    (ReportReason.harassment, 'Acoso o falta de respeto'),
    (ReportReason.spam, 'Spam o publicidad no deseada'),
    (ReportReason.fakeProfile, 'Perfil falso'),
    (ReportReason.other, 'Otro motivo'),
  ];

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_selected, _detailsController.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No pudimos enviar tu reporte. Intenta nuevamente.';
        });
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Reportar a ${widget.targetName}',
                    style: AppTypography.section,
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(LucideIcons.x, size: 20),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'Cuéntanos qué ocurrió. Tu reporte es confidencial.',
              style: AppTypography.secondary,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final (reason, label) in _reasons)
                  AppChip(
                    label: label,
                    selected: _selected == reason,
                    enabled: !_isSubmitting,
                    onSelected: (_) => setState(() => _selected = reason),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Detalles (opcional)',
              hint: 'Describe brevemente lo sucedido',
              controller: _detailsController,
              maxLines: 3,
              enabled: !_isSubmitting,
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                style: AppTypography.secondary.copyWith(
                  color: AppColors.errorText,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            DarkButton(
              label: 'Enviar reporte',
              onPressed: _submit,
              isLoading: _isSubmitting,
            ),
          ],
        ),
      ),
    );
  }
}
