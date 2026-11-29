import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/coach_profile.dart';
import '../../../ui/ui.dart';

/// Pantalla de revisión cuando el perfil del coach está incompleto o pausado (§8.1, §8.4).
class CoachProfileReviewPage extends StatefulWidget {
  const CoachProfileReviewPage({
    super.key,
    required this.profile,
    this.onResumeOrShow,
    this.onEditProfile,
  });

  final CoachProfile profile;
  final Future<bool> Function()? onResumeOrShow;
  final VoidCallback? onEditProfile;

  @override
  State<CoachProfileReviewPage> createState() => _CoachProfileReviewPageState();
}

class _CoachProfileReviewPageState extends State<CoachProfileReviewPage> {
  bool _isBusy = false;
  String? _errorMessage;

  Future<void> _handleResumeOrShow() async {
    if (_isBusy || widget.onResumeOrShow == null) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final ok = await widget.onResumeOrShow!();
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _errorMessage =
              'No pudimos cambiar la visibilidad de tu perfil. Intenta nuevamente.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'No pudimos cambiar la visibilidad de tu perfil. Intenta nuevamente.';
        });
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final completion = profile.computeCompletion();
    final isEligible = completion.isEligibleForFeed;
    final missingPhotos =
        (CoachProfile.minGalleryPhotosForFeed - profile.gallery.length).clamp(
          0,
          CoachProfile.minGalleryPhotosForFeed,
        );

    String statusTitle;
    String statusDescription;
    if (!isEligible) {
      statusTitle = 'Tu perfil aún no es visible en el feed';
      statusDescription =
          'Para aparecer ante estudiantes debes completar los pasos 1–3 (identidad, especialidades, bio e idiomas) y subir al menos 3 fotos.';
    } else if (profile.isPaused) {
      statusTitle = 'Tu perfil está pausado';
      statusDescription =
          'Mientras esté pausado no recibirás nuevos interesados ni aparecerás en Descubrir. Tus chats activos siguen disponibles.';
    } else if (!profile.visible) {
      statusTitle = 'Tu perfil está oculto en el feed';
      statusDescription =
          'Tu ficha ya cumple todos los requisitos. Activa la visibilidad cuando quieras volver a aparecer en Descubrir.';
    } else {
      statusTitle = 'Tu perfil está visible en el feed';
      statusDescription =
          'Cumples todos los requisitos de publicación y los estudiantes pueden encontrarte.';
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(LucideIcons.chevronLeft, size: 24),
        ),
        title: const Text('Estado de tu perfil'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.lightGray),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            AppCard(
              selected: profile.isLiveInFeed,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        profile.isLiveInFeed
                            ? LucideIcons.circleCheck
                            : LucideIcons.eyeOff,
                        size: 24,
                        color: AppColors.navy,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(statusTitle, style: AppTypography.section),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(statusDescription, style: AppTypography.secondary),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Completitud: ${completion.percentage}%',
                        style: AppTypography.label,
                      ),
                      AppBadge(
                        label: isEligible
                            ? 'Listo para el feed'
                            : 'Incompleto',
                        background: isEligible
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
                      minHeight: 6,
                      backgroundColor: AppColors.lightGray,
                      color: AppColors.lime,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const SectionHeader(
              title: 'Requisitos de publicación',
              subtitle: 'Regla del feed de Its Gymtastic',
            ),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              child: Column(
                children: [
                  _CheckRequirementRow(
                    label: 'Identidad (nombre, ciudad y años de experiencia)',
                    done:
                        profile.publicName.trim().isNotEmpty &&
                        (profile.city?.trim().isNotEmpty ?? false) &&
                        profile.experienceYears > 0,
                  ),
                  const Divider(height: 20, color: AppColors.lightGray),
                  _CheckRequirementRow(
                    label: 'Especialidades (al menos 1, máx. 5)',
                    done: profile.specialties.isNotEmpty,
                  ),
                  const Divider(height: 20, color: AppColors.lightGray),
                  _CheckRequirementRow(
                    label: 'Bio (≤ 300 caracteres) e idiomas',
                    done:
                        (profile.bio?.trim().isNotEmpty ?? false) &&
                        profile.languages.isNotEmpty,
                  ),
                  const Divider(height: 20, color: AppColors.lightGray),
                  _CheckRequirementRow(
                    label: missingPhotos > 0
                        ? 'Galería: sube $missingPhotos foto${missingPhotos == 1 ? '' : 's'} más (mín. 3)'
                        : 'Galería con al menos 3 fotos (${profile.gallery.length}/6)',
                    done: missingPhotos == 0,
                  ),
                ],
              ),
            ),
            if (completion.pendingItems.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'Pendientes recomendados'),
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < completion.pendingItems.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            LucideIcons.plus,
                            size: 16,
                            color: AppColors.navy,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              completion.pendingItems[i],
                              style: AppTypography.body,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              AppCard(errorText: _errorMessage),
            ],
            const SizedBox(height: AppSpacing.xl),
            if (isEligible &&
                (profile.isPaused || !profile.visible) &&
                widget.onResumeOrShow != null) ...[
              PrimaryButton(
                label: profile.isPaused
                    ? 'Reanudar y mostrar en el feed'
                    : 'Mostrar perfil en el feed',
                icon: LucideIcons.eye,
                isLoading: _isBusy,
                onPressed: _handleResumeOrShow,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (widget.onEditProfile != null)
              SecondaryButton(
                label: 'Editar mi perfil',
                icon: LucideIcons.pencil,
                enabled: !_isBusy,
                onPressed: () {
                  Navigator.of(context).pop(false);
                  widget.onEditProfile!();
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _CheckRequirementRow extends StatelessWidget {
  const _CheckRequirementRow({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? AppColors.lime : AppColors.lightGray,
          ),
          child: Icon(
            done ? LucideIcons.check : LucideIcons.minus,
            size: 14,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            label,
            style: AppTypography.body.copyWith(
              color: done ? AppColors.navy : AppColors.blueGray,
            ),
          ),
        ),
      ],
    );
  }
}
