import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/quick_reply_template.dart';
import '../../../ui/ui.dart';
import '../controllers/chat_controller.dart';

/// Hoja inferior para gestionar plantillas de respuesta rápida del coach (§8.3).
Future<void> showQuickRepliesManagerSheet(
  BuildContext context, {
  required ChatController controller,
}) {
  return showAppBottomSheet<void>(
    context,
    builder: (_) => _QuickRepliesSheetBody(controller: controller),
  );
}

class _QuickRepliesSheetBody extends StatefulWidget {
  const _QuickRepliesSheetBody({required this.controller});

  final ChatController controller;

  @override
  State<_QuickRepliesSheetBody> createState() => _QuickRepliesSheetBodyState();
}

class _QuickRepliesSheetBodyState extends State<_QuickRepliesSheetBody> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  QuickReplyTemplate? _editing;
  bool _showForm = false;
  bool _isSaving = false;
  String? _titleError;
  String? _bodyError;
  String? _formError;

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  void _startCreate() {
    setState(() {
      _editing = null;
      _titleController.clear();
      _bodyController.clear();
      _titleError = null;
      _bodyError = null;
      _formError = null;
      _showForm = true;
    });
  }

  void _startEdit(QuickReplyTemplate template) {
    setState(() {
      _editing = template;
      _titleController.text = template.title;
      _bodyController.text = template.body;
      _titleError = null;
      _bodyError = null;
      _formError = null;
      _showForm = true;
    });
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    setState(() {
      _titleError = title.isEmpty ? 'Escribe un título corto' : null;
      _bodyError = body.isEmpty ? 'Escribe el texto de la respuesta' : null;
      _formError = null;
    });
    if (_titleError != null || _bodyError != null) return;

    setState(() => _isSaving = true);
    try {
      if (_editing == null) {
        await widget.controller.createQuickReply(title: title, body: body);
      } else {
        await widget.controller.updateQuickReply(
          templateId: _editing!.id,
          title: title,
          body: body,
        );
      }
      if (!mounted) return;
      setState(() {
        _showForm = false;
        _editing = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _formError = 'No pudimos guardar la plantilla. Intenta de nuevo.';
      });
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _delete(QuickReplyTemplate template) async {
    setState(() => _isSaving = true);
    try {
      await widget.controller.deleteQuickReply(template.id);
    } catch (_) {
      if (mounted) {
        AppSnack.show(
          context,
          'No pudimos eliminar la plantilla',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final templates = widget.controller.quickReplies;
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
                        _showForm
                            ? (_editing == null
                                  ? 'Nueva respuesta rápida'
                                  : 'Editar respuesta rápida')
                            : 'Respuestas rápidas',
                        style: AppTypography.section,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(LucideIcons.x, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (_showForm) ...[
                  AppTextField(
                    label: 'Título',
                    hint: 'Ej. Horarios disponibles',
                    controller: _titleController,
                    maxLength: QuickReplyTemplate.maxTitleLength,
                    errorText: _titleError,
                    enabled: !_isSaving,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppTextField(
                    label: 'Mensaje',
                    hint: 'Texto que se insertará en el chat',
                    controller: _bodyController,
                    maxLength: QuickReplyTemplate.maxBodyLength,
                    maxLines: 3,
                    errorText: _bodyError,
                    enabled: !_isSaving,
                  ),
                  if (_formError != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      _formError!,
                      style: AppTypography.secondary.copyWith(
                        color: AppColors.errorText,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: SecondaryButton(
                          label: 'Cancelar',
                          onPressed: _isSaving
                              ? null
                              : () => setState(() => _showForm = false),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: PrimaryButton(
                          label: 'Guardar',
                          onPressed: _save,
                          isLoading: _isSaving,
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  if (templates.isEmpty)
                    EmptyState(
                      icon: LucideIcons.messageSquareText,
                      title: 'Sin plantillas guardadas',
                      message:
                          'Crea respuestas rápidas para responder más ágilmente a tus estudiantes.',
                      actionLabel: 'Crear plantilla',
                      onAction: _startCreate,
                    )
                  else ...[
                    for (final template in templates) ...[
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    template.title,
                                    style: AppTypography.body.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    template.body,
                                    style: AppTypography.secondary,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Editar plantilla ${template.title}',
                              onPressed: _isSaving
                                  ? null
                                  : () => _startEdit(template),
                              icon: const Icon(LucideIcons.pencil, size: 18),
                            ),
                            IconButton(
                              tooltip: 'Eliminar plantilla ${template.title}',
                              onPressed: _isSaving
                                  ? null
                                  : () => _delete(template),
                              icon: const Icon(
                                LucideIcons.trash2,
                                size: 18,
                                color: AppColors.errorText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    PrimaryButton(
                      label: 'Nueva plantilla',
                      icon: LucideIcons.plus,
                      onPressed: _isSaving ? null : _startCreate,
                    ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
