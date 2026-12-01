import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/app_routes.dart';
import '../../core/theme/app_theme.dart';
import 'legal_content.dart';

class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  @override
  Widget build(BuildContext context) => const _LegalPage(
    title: 'Política de privacidad',
    sections: privacySections,
  );
}

class TermsPage extends StatelessWidget {
  const TermsPage({super.key});

  @override
  Widget build(BuildContext context) => const _LegalPage(
    title: 'Términos y condiciones',
    sections: termsSections,
  );
}

class _LegalPage extends StatelessWidget {
  const _LegalPage({required this.title, required this.sections});

  final String title;
  final List<LegalSection> sections;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Its Gymtastic')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.page),
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppTypography.title),
          ),
          const SizedBox(height: AppSpacing.sm),
          const Text('Vigente desde el $legalEffectiveDate'),
          const SizedBox(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: const Text('Índice', style: AppTypography.section),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final section in sections)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: AppSpacing.md),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Semantics(header: true, child: Text(section.title)),
              children: [
                for (final paragraph in section.paragraphs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Text(paragraph, style: AppTypography.body),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

/// Enlaces legales discretos. Solo se muestran en la bienvenida: el resto de
/// la app los ofrece en Ajustes.
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    children: [
      for (final (name, label) in [
        (AppRoutes.terms, 'Términos y condiciones'),
        (AppRoutes.privacy, 'Política de privacidad'),
      ])
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            tapTargetSize: MaterialTapTargetSize.padded,
            textStyle: AppTypography.secondary.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              decoration: TextDecoration.underline,
            ),
          ),
          onPressed: () => context.pushNamed(name),
          child: Text(label),
        ),
    ],
  );
}
