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

class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.sm,
    children: [
      for (final (name, label) in [
        (AppRoutes.terms, 'Términos y condiciones'),
        (AppRoutes.privacy, 'Política de privacidad'),
      ])
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size.square(AppSpacing.minTouch),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          onPressed: enabled ? () => context.pushNamed(name) : null,
          child: Text(label),
        ),
    ],
  );
}
