import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

enum LegalDocument { terms, privacy }

class LegalPage extends StatelessWidget {
  const LegalPage(this.document, {super.key});
  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final terms = document == LegalDocument.terms;
    return Scaffold(
      appBar: AppBar(title: Text(terms ? 'Términos' : 'Privacidad')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            const Text('Its Gymtastic · Demo', style: AppTypography.section),
            const SizedBox(height: 16),
            Text(
              terms
                  ? 'Puedes explorar perfiles de coaches y consultar sus planes. El pago se acuerda directamente con el coach.'
                  : 'Los objetivos, las preferencias y la ciudad aproximada ayudan a ordenar los perfiles. Puedes editarlos desde Perfil.',
            ),
            const SizedBox(height: 12),
            Text(
              terms
                  ? 'Usa los reportes y el bloqueo si encuentras un perfil o un anuncio inapropiado.'
                  : 'Puedes cambiar tu consentimiento de datos y publicidad en Privacidad y eliminar tu cuenta desde Perfil.',
            ),
          ],
        ),
      ),
    );
  }
}
