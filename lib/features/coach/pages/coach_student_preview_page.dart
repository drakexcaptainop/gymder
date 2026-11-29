import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/coach_profile.dart';
import '../../../domain/models/plan.dart';
import '../../../domain/models/review.dart';
import '../../../ui/ui.dart';
import '../../messages/utils/adaptive_route.dart';
import '../widgets/coach_catalog_constants.dart';
import '../widgets/coach_photo_box.dart';
import '../widgets/segmented_selector.dart';
import 'coach_plan_form_page.dart';

enum _PreviewMode { swipeCard, publicProfile }

/// Vista previa en vivo "Ver como estudiante" (tarjeta de swipe y perfil público, §8.4).
class CoachStudentPreviewPage extends StatefulWidget {
  const CoachStudentPreviewPage({
    super.key,
    required this.profile,
    required this.plans,
    required this.reviews,
    required this.rating,
    required this.reviewsCount,
  });

  final CoachProfile profile;
  final List<Plan> plans;
  final List<Review> reviews;
  final double rating;
  final int reviewsCount;

  @override
  State<CoachStudentPreviewPage> createState() =>
      _CoachStudentPreviewPageState();
}

class _CoachStudentPreviewPageState extends State<CoachStudentPreviewPage> {
  _PreviewMode _mode = _PreviewMode.swipeCard;
  int _photoIndex = 0;
  int _publicSlideIndex = 0;

  List<({String? url, bool isVideo})> _buildMediaItems(CoachProfile p) {
    final photos = p.gallery.isNotEmpty
        ? p.gallery
        : [if (p.avatarUrl != null) p.avatarUrl!];
    final items = <({String? url, bool isVideo})>[
      for (final photo in photos) (url: photo, isVideo: false),
    ];
    if (p.shortVideoUrl != null && p.shortVideoUrl!.trim().isNotEmpty) {
      items.add((url: p.shortVideoUrl, isVideo: true));
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final activePlans = widget.plans.where((p) => p.isActive).toList();
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(LucideIcons.chevronLeft, size: 24),
        ),
        title: const Text('Vista previa como estudiante'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.lightGray),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.page,
                AppSpacing.md,
                AppSpacing.page,
                AppSpacing.sm,
              ),
              child: CoachSegmentedSelector<_PreviewMode>(
                options: const [
                  (value: _PreviewMode.swipeCard, label: 'Tarjeta de swipe'),
                  (value: _PreviewMode.publicProfile, label: 'Perfil público'),
                ],
                selected: _mode,
                onSelected: (m) => setState(() => _mode = m),
              ),
            ),
            Expanded(
              child: _mode == _PreviewMode.swipeCard
                  ? _buildSwipeCardPreview()
                  : _buildPublicProfilePreview(activePlans),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwipeCardPreview() {
    final p = widget.profile;
    final mediaItems = _buildMediaItems(p);
    final slideCount = mediaItems.isEmpty ? 1 : mediaItems.length;
    final currentSlide = mediaItems.isEmpty
        ? (url: null, isVideo: false)
        : mediaItems[_photoIndex.clamp(0, mediaItems.length - 1)];
    final priceText = p.startingPrice != null
        ? 'desde ${CoachCatalog.formatPrice(p.startingPrice!, p.currencyCode)} / mes'
        : 'Consulta tarifas';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.xl,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.swipe),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (currentSlide.isVideo)
              _VideoPreviewSlide(
                coverUrl: p.coverPhotoUrl,
                fallbackLabel: p.publicName,
                borderRadius: AppRadii.swipe,
              )
            else
              CoachPhotoBox(
                url: currentSlide.url,
                fallbackLabel: p.publicName,
                borderRadius: AppRadii.swipe,
              ),
            // Barras de progreso de fotos/video arriba
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  for (var i = 0; i < slideCount; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: i == _photoIndex
                              ? AppColors.white
                              : AppColors.white.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // Zonas táctiles izquierda/derecha para cambiar foto o video
            Positioned.fill(
              bottom: 180,
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Foto anterior',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() {
                          _photoIndex = (_photoIndex - 1).clamp(
                            0,
                            slideCount - 1,
                          );
                        }),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Foto siguiente',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() {
                          _photoIndex = (_photoIndex + 1).clamp(
                            0,
                            slideCount - 1,
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Positioned(
              top: 26,
              left: 16,
              child: CompatPill(percentage: 94),
            ),
            if (p.shortVideoUrl != null && p.shortVideoUrl!.trim().isNotEmpty)
              const Positioned(
                top: 26,
                right: 16,
                child: AppBadge(
                  label: 'Video corto',
                  background: AppColors.navy,
                  foreground: AppColors.white,
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 64, 20, 22),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      AppColors.navy.withValues(alpha: 0.96),
                      AppColors.navy.withValues(alpha: 0.72),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (p.specialties.isNotEmpty) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (
                            var i = 0;
                            i < p.specialties.take(3).length;
                            i++
                          )
                            AppBadge(
                              label: p.specialties[i],
                              background: i == 0
                                  ? AppColors.lime
                                  : AppColors.navy.withValues(alpha: 0.7),
                              foreground: i == 0
                                  ? AppColors.navy
                                  : AppColors.white,
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            p.publicName,
                            style: AppTypography.title.copyWith(
                              color: AppColors.white,
                            ),
                          ),
                        ),
                        if (p.verificationStatus ==
                            VerificationStatus.verified) ...[
                          const SizedBox(width: 8),
                          Container(
                            width: 22,
                            height: 22,
                            decoration: const BoxDecoration(
                              color: AppColors.cyan,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              LucideIcons.check,
                              size: 14,
                              color: AppColors.navy,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${p.experienceYears} años de experiencia · ${p.city ?? 'Sin ciudad'} · ${CoachCatalog.modalityLabel(p.modality)}',
                      style: AppTypography.secondary.copyWith(
                        color: AppColors.white.withValues(alpha: 0.86),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        RatingStars(
                          rating: widget.reviewsCount > 0
                              ? widget.rating
                              : null,
                          reviewCount: widget.reviewsCount > 0
                              ? widget.reviewsCount
                              : null,
                          compact: true,
                          onDark: true,
                        ),
                        Text(
                          '· $priceText',
                          style: AppTypography.secondary.copyWith(
                            color: AppColors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPublicProfilePreview(List<Plan> activePlans) {
    final p = widget.profile;
    final mediaItems = _buildMediaItems(p);
    final slideCount = mediaItems.isEmpty ? 1 : mediaItems.length;
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      children: [
        AspectRatio(
          aspectRatio: 4 / 5,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                itemCount: slideCount,
                onPageChanged: (index) =>
                    setState(() => _publicSlideIndex = index),
                itemBuilder: (context, index) {
                  if (mediaItems.isEmpty) {
                    return CoachPhotoBox(
                      url: p.coverPhotoUrl,
                      fallbackLabel: p.publicName,
                      borderRadius: 0,
                    );
                  }
                  final item = mediaItems[index];
                  if (item.isVideo) {
                    return _VideoPreviewSlide(
                      coverUrl: p.coverPhotoUrl,
                      fallbackLabel: p.publicName,
                      borderRadius: 0,
                    );
                  }
                  return CoachPhotoBox(
                    url: item.url,
                    fallbackLabel: p.publicName,
                    borderRadius: 0,
                  );
                },
              ),
              if (slideCount > 1)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 12,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < slideCount; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Container(
                          width: i == _publicSlideIndex ? 18 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: i == _publicSlideIndex
                                ? AppColors.lime
                                : AppColors.white.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.page),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(p.publicName, style: AppTypography.title),
                  ),
                  if (p.verificationStatus == VerificationStatus.verified)
                    const AppBadge(
                      label: 'Verificado',
                      background: AppColors.cyan,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${p.city ?? 'Sin ciudad'} · ${p.experienceYears} años de experiencia',
                style: AppTypography.secondary,
              ),
              const SizedBox(height: AppSpacing.sm),
              RatingStars(
                rating: widget.reviewsCount > 0 ? widget.rating : null,
                reviewCount: widget.reviewsCount > 0
                    ? widget.reviewsCount
                    : null,
              ),
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'Sobre mí'),
              const SizedBox(height: AppSpacing.sm),
              Text(
                p.bio?.isNotEmpty == true ? p.bio! : 'Sin bio todavía.',
                style: AppTypography.body.copyWith(height: 1.5),
              ),
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'Especialidades'),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final s in p.specialties)
                    AppBadge(
                      label: s,
                      background: AppColors.lightGray,
                    ),
                ],
              ),
              if (p.certifications.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(title: 'Certificaciones'),
                const SizedBox(height: AppSpacing.sm),
                for (final c in p.certifications) ...[
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.award,
                        size: 20,
                        color: AppColors.navy,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.name,
                              style: AppTypography.body.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${c.institution} · ${c.year}',
                              style: AppTypography.secondary,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
              if (p.languages.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Idiomas: ${p.languages.join(', ')}',
                  style: AppTypography.secondary,
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'Modalidad y ubicación'),
              const SizedBox(height: AppSpacing.sm),
              AppBadge(
                label: CoachCatalog.modalityFullLabel(p.modality),
                background: AppColors.navy,
                foreground: AppColors.white,
              ),
              if (p.zone != null && p.zone!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    const Icon(
                      LucideIcons.mapPin,
                      size: 16,
                      color: AppColors.navy,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${p.zone!} · ubicación aproximada',
                        style: AppTypography.secondary.copyWith(
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (p.schedule != null && p.schedule!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(p.schedule!, style: AppTypography.secondary),
              ],
              const SizedBox(height: AppSpacing.xl),
              SectionHeader(
                title: 'Planes',
                subtitle: '${activePlans.length} disponibles',
              ),
              const SizedBox(height: AppSpacing.sm),
              if (activePlans.isEmpty)
                const Text(
                  'Aún no tienes planes activos.',
                  style: AppTypography.secondary,
                )
              else
                SizedBox(
                  height: 280,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: activePlans.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: AppSpacing.md),
                    itemBuilder: (context, index) {
                      final plan = activePlans[index];
                      return _StudentPlanPreviewCard(
                        plan: plan,
                        coachName: p.publicName,
                      );
                    },
                  ),
                ),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'El pago se acuerda directamente con el coach.',
                style: AppTypography.secondary,
              ),
              if (widget.reviews.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xl),
                const SectionHeader(title: 'Reseñas'),
                const SizedBox(height: AppSpacing.sm),
                for (final r in widget.reviews.take(3)) ...[
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.studentName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            RatingStars(
                              rating: r.rating.toDouble(),
                              compact: true,
                            ),
                          ],
                        ),
                        if (r.comment != null) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(r.comment!, style: AppTypography.body),
                        ],
                        if (r.coachReply != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Container(
                            padding: const EdgeInsets.only(left: 10),
                            decoration: const BoxDecoration(
                              border: Border(
                                left: BorderSide(
                                  color: AppColors.lightGray,
                                  width: 2,
                                ),
                              ),
                            ),
                            child: Text(
                              'Respuesta del coach: ${r.coachReply}',
                              style: AppTypography.secondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _VideoPreviewSlide extends StatelessWidget {
  const _VideoPreviewSlide({
    required this.coverUrl,
    required this.fallbackLabel,
    required this.borderRadius,
  });

  final String? coverUrl;
  final String fallbackLabel;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CoachPhotoBox(
          url: coverUrl,
          fallbackLabel: fallbackLabel,
          borderRadius: borderRadius,
        ),
        Container(color: AppColors.navy.withValues(alpha: 0.52)),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: AppColors.lime,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.play,
                  size: 26,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              const AppBadge(
                label: 'Video corto de presentación',
                background: AppColors.navy,
                foreground: AppColors.white,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StudentPlanPreviewCard extends StatelessWidget {
  const _StudentPlanPreviewCard({
    required this.plan,
    required this.coachName,
  });

  final Plan plan;
  final String coachName;

  @override
  Widget build(BuildContext context) {
    final isPopular = plan.isPopular;
    final foreground = isPopular ? AppColors.white : AppColors.navy;
    final period = plan.billingPeriod == PlanBillingPeriod.monthly
        ? '/ mes'
        : 'total';

    return Container(
      width: 268,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: isPopular ? AppColors.navy : AppColors.white,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: isPopular ? AppColors.navy : AppColors.lightGray,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: isPopular
                      ? const AppBadge(label: 'Más popular')
                      : AppBadge(
                          label: plan.modality != null
                              ? CoachCatalog.modalityLabel(plan.modality!)
                              : 'Plan',
                          background: AppColors.lightGray,
                        ),
                ),
              ),
              if (plan.durationWeeks != null) ...[
                const SizedBox(width: AppSpacing.xs),
                Text(
                  '${plan.durationWeeks} sem',
                  style: AppTypography.secondary.copyWith(
                    color: foreground.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            plan.title,
            style: AppTypography.body.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            '${CoachCatalog.formatPrice(plan.price, plan.currencyCode)} $period',
            style: AppTypography.section.copyWith(color: foreground),
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in plan.includes.take(3))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.check,
                            size: 14,
                            color: isPopular ? AppColors.lime : AppColors.navy,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.secondary.copyWith(
                                color: foreground.withValues(alpha: 0.9),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (isPopular)
            PrimaryButton(
              label: 'Ver detalle',
              onPressed: () => Navigator.of(context).push(
                adaptivePageRoute<void>(
                  context,
                  (_) =>
                      CoachPlanPreviewPage(plan: plan, coachName: coachName),
                ),
              ),
            )
          else
            SecondaryButton(
              label: 'Ver detalle',
              onPressed: () => Navigator.of(context).push(
                adaptivePageRoute<void>(
                  context,
                  (_) =>
                      CoachPlanPreviewPage(plan: plan, coachName: coachName),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
