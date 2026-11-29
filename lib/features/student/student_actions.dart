import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_routes.dart';
import '../../core/dependencies.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/coach.dart';
import '../../domain/services/moderation_service.dart';
import '../../ui/ui.dart';

/// Datos que la pantalla de chat de integración recibirá desde el estudiante.
class StudentChatIntent {
  const StudentChatIntent({
    required this.conversationId,
    this.draft,
    this.planTitle,
  });

  final String conversationId;
  final String? draft;
  final String? planTitle;

  void open(BuildContext context, {bool replace = false}) {
    final parameters = {'conversationId': conversationId};
    if (replace) {
      context.pushReplacementNamed(
        AppRoutes.chat,
        pathParameters: parameters,
        extra: this,
      );
    } else {
      context.pushNamed(
        AppRoutes.chat,
        pathParameters: parameters,
        extra: this,
      );
    }
  }
}

Future<StudentChatIntent?> studentChatIntent({
  required AppDependencies dependencies,
  required String studentId,
  required Coach coach,
  String? draft,
  String? planId,
  String? planTitle,
}) async {
  final existing = await dependencies.findConversationBetween(
    studentId: studentId,
    coachId: coach.id,
  );
  final conversation =
      existing ??
      (coach.openMessages
          ? await dependencies.openStudentConversation(
              studentId: studentId,
              coachId: coach.id,
              inquiredPlanId: planId,
              inquiredPlanTitle: planTitle,
            )
          : null);
  if (conversation == null) return null;
  return StudentChatIntent(
    conversationId: conversation.id,
    draft: draft,
    planTitle: planTitle,
  );
}

String pendingPlanDraftKey(String requestId) => 'student_plan_draft_$requestId';

/// Conserva la consulta cuando el puerto actual devuelve una solicitud que
/// ya estaba pendiente. El adaptador remoto podrá actualizarla en servidor.
Future<void> savePendingPlanDraft(
  AppDependencies dependencies,
  String requestId, {
  required String draft,
  required String title,
}) => dependencies.preferences.setString(
  pendingPlanDraftKey(requestId),
  jsonEncode({'draft': draft, 'title': title}),
);

Future<({String draft, String title})?> readPendingPlanDraft(
  AppDependencies dependencies,
  String requestId,
) async {
  final raw = await dependencies.preferences.getString(
    pendingPlanDraftKey(requestId),
  );
  if (raw == null) return null;
  try {
    final data = jsonDecode(raw);
    if (data case {'draft': final String draft, 'title': final String title}) {
      return (draft: draft, title: title);
    }
  } on FormatException {
    // Un borrador local ilegible no impide abrir la conversación.
  }
  return null;
}

Future<void> showStudentReport(
  BuildContext context, {
  required AppDependencies dependencies,
  required String userId,
  required String targetId,
  required ReportTargetType targetType,
}) async {
  final isAd = targetType == ReportTargetType.ad;
  final submitted = await showAppBottomSheet<bool>(
    context,
    builder: (context) {
      return _ReportSheet(
        isAd: isAd,
        onSend: (reason, details) async {
          await dependencies.reportContent(
            reporterId: userId,
            targetId: targetId,
            targetType: targetType,
            reason: reason,
            details: details,
          );
        },
      );
    },
  );
  if (submitted == true && context.mounted) {
    AppSnack.show(context, 'Reporte enviado');
  }
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({required this.isAd, required this.onSend});
  final bool isAd;
  final Future<void> Function(ReportReason, String?) onSend;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  ReportReason? _reason;
  final _details = TextEditingController();
  bool _sending = false;
  bool _error = false;

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() {
      _sending = true;
      _error = false;
    });
    try {
      final text = _details.text.trim();
      await widget.onSend(reason, text.isEmpty ? null : text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        widget.isAd ? 'Reportar anuncio' : 'Reportar perfil',
        style: AppTypography.section,
      ),
      const SizedBox(height: 14),
      DropdownButtonFormField<ReportReason>(
        icon: const Icon(LucideIcons.chevronDown),
        initialValue: _reason,
        decoration: const InputDecoration(labelText: 'Motivo'),
        isExpanded: true,
        onChanged: _sending ? null : (value) => setState(() => _reason = value),
        items: [
          for (final option in {
            ReportReason.spam: 'Spam',
            ReportReason.inappropriateContent: 'Contenido inapropiado',
            if (widget.isAd) ReportReason.misleadingAd: 'Publicidad engañosa',
            if (!widget.isAd) ReportReason.harassment: 'Acoso',
            if (!widget.isAd) ReportReason.fakeProfile: 'Perfil falso',
            ReportReason.other: 'Otro',
          }.entries)
            DropdownMenuItem(value: option.key, child: Text(option.value)),
        ],
      ),
      const SizedBox(height: 14),
      AppTextField(
        label: 'Detalles (opcional)',
        controller: _details,
        maxLines: 2,
        maxLength: 500,
        enabled: !_sending,
      ),
      if (_error)
        const Text(
          'No se pudo enviar el reporte.',
          style: AppTypography.secondary,
        ),
      const SizedBox(height: 12),
      PrimaryButton(
        label: _error ? 'Reintentar' : 'Enviar reporte',
        onPressed: _send,
        enabled: _reason != null,
        isLoading: _sending,
      ),
    ],
  );
}
