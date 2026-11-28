import 'package:flutter/material.dart';

import '../../ui/ui.dart';
import 'student_actions.dart';

// TODO(integracion): reemplazar por el chat de Mensajes.
class StudentChatPlaceholderPage extends StatelessWidget {
  const StudentChatPlaceholderPage({
    super.key,
    required this.conversationId,
    this.intent,
  });
  final String conversationId;
  final StudentChatIntent? intent;

  @override
  Widget build(BuildContext context) {
    final pending =
        intent?.pendingRequestId != null ||
        conversationId.startsWith('solicitud-');
    return Scaffold(
      appBar: AppBar(title: const Text('Conversación')),
      body: Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: LucideIcons.messageCircle,
            title: pending ? 'Solicitud enviada' : 'Conversación disponible',
            message: pending
                ? 'Cuando el coach acepte, podrás escribirle desde Mensajes.'
                : 'Abre la conversación desde Mensajes cuando la bandeja esté disponible.',
          ),
        ),
      ),
    );
  }
}
