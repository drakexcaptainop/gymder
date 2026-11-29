import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/ad.dart';
import '../../../domain/models/swipe.dart';
import '../../../domain/services/ad_feed_inserter.dart';
import '../../../ui/ui.dart';
import '../student_support.dart';
import '../student_video.dart';

String? cardImage(FeedItem<RankedCoach> item) => switch (item) {
  CoachFeedItem(:final coach) => coach.coach.coverPhoto,
  AdFeedItem(:final ad) when ad.mediaType == AdMediaType.image => ad.imageUrl,
  _ => null,
};

class SwipeCard extends StatelessWidget {
  const SwipeCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.swipe);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: .12),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: ColoredBox(
          color: AppColors.navy,
          child: Stack(fit: StackFit.expand, children: [child]),
        ),
      ),
    );
  }
}

const _legibility = IgnorePointer(
  child: DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          AppColors.navy,
          AppColors.photoScrim,
          AppColors.transparentNavy,
        ],
        stops: [0, .29, .69],
      ),
    ),
  ),
);

class DiscoveryCoachCard extends StatefulWidget {
  const DiscoveryCoachCard({
    super.key,
    required this.ranked,
    required this.imageWidth,
    required this.onOpen,
  });
  final RankedCoach ranked;
  final int imageWidth;
  final VoidCallback onOpen;

  @override
  State<DiscoveryCoachCard> createState() => _DiscoveryCoachCardState();
}

class _DiscoveryCoachCardState extends State<DiscoveryCoachCard> {
  int _photo = 0;

  @override
  Widget build(BuildContext context) {
    final coach = widget.ranked.coach;
    final position = _photo.clamp(
      0,
      coach.photos.isEmpty ? 0 : coach.photos.length - 1,
    );
    final photo = coach.photos.isEmpty ? null : coach.photos[position];
    final location = coachLocation(coach);
    final enlarged = MediaQuery.textScalerOf(context).scale(16) > 22;
    final details = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CompatPill(percentage: widget.ranked.compatibility.score),
        const SizedBox(height: 5),
        Text(
          coach.name,
          style: AppTypography.title.copyWith(color: AppColors.white),
        ),
        if (location.isNotEmpty || coach.experienceYears > 0)
          Text(
            [
              if (location.isNotEmpty) location,
              if (coach.experienceYears > 0)
                '${coach.experienceYears} años de experiencia',
            ].join(' · '),
            style: AppTypography.secondary.copyWith(color: AppColors.white),
          ),
        if (coach.effectiveSpecialties.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final specialty in coach.effectiveSpecialties.take(3))
                AppBadge(label: specialty, background: AppColors.white),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (coach.reviewsCount > 0)
              Text.rich(
                TextSpan(
                  children: [
                    const WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Icon(
                        LucideIcons.star,
                        size: 16,
                        color: AppColors.lime,
                      ),
                    ),
                    TextSpan(
                      text: ' ${amount(coach.rating)} (${coach.reviewsCount})',
                    ),
                  ],
                ),
                style: AppTypography.secondary.copyWith(color: AppColors.white),
                semanticsLabel:
                    '${amount(coach.rating)} de 5, ${coach.reviewsCount} reseñas',
              ),
            Text(
              coachPrice(coach),
              style: AppTypography.label.copyWith(color: AppColors.white),
            ),
          ],
        ),
      ],
    );
    return SwipeCard(
      child: Stack(
        fit: StackFit.expand,
        children: [
          StudentPhoto(source: coachImage(photo, widget.imageWidth)),
          _legibility,
          Semantics(
            button: true,
            label: 'Ver el perfil de ${coach.name}',
            onTap: widget.onOpen,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                excludeFromSemantics: true,
                focusColor: AppColors.cyan.withValues(alpha: .22),
                onTap: widget.onOpen,
              ),
            ),
          ),
          if (coach.photos.length > 1) ...[
            Positioned(
              top: 12,
              left: 14,
              right: 14,
              child: Semantics(
                label: 'Foto ${position + 1} de ${coach.photos.length}',
                child: Row(
                  children: [
                    for (var index = 0; index < coach.photos.length; index++)
                      Expanded(
                        child: Container(
                          height: 3,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: AppColors.white.withValues(
                              alpha: index == position ? 1 : .45,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Align(
              alignment: const Alignment(-1, -.35),
              child: _PhotoButton(
                previous: true,
                onPressed: () => setState(() {
                  _photo = (position - 1) % coach.photos.length;
                }),
              ),
            ),
            Align(
              alignment: const Alignment(1, -.35),
              child: _PhotoButton(
                onPressed: () => setState(() {
                  _photo = (position + 1) % coach.photos.length;
                }),
              ),
            ),
          ],
          Positioned(
            left: 16,
            right: 62,
            bottom: 16,
            top: 26,
            child: LayoutBuilder(
              builder: (context, constraints) => Align(
                alignment: Alignment.bottomLeft,
                child: enlarged || constraints.maxHeight < 245
                    ? SingleChildScrollView(reverse: true, child: details)
                    : IgnorePointer(child: details),
              ),
            ),
          ),
          Positioned(
            bottom: 12,
            right: 12,
            child: IconButton.filled(
              tooltip: 'Información de ${coach.name}',
              onPressed: widget.onOpen,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.white,
                foregroundColor: AppColors.navy,
              ),
              icon: const Icon(LucideIcons.info, size: 22),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoButton extends StatelessWidget {
  const _PhotoButton({required this.onPressed, this.previous = false});
  final VoidCallback onPressed;
  final bool previous;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: previous ? 'Foto anterior' : 'Foto siguiente',
    onPressed: onPressed,
    style: IconButton.styleFrom(
      foregroundColor: AppColors.white,
      backgroundColor: AppColors.navy.withValues(alpha: .55),
      minimumSize: const Size.square(48),
    ),
    icon: Icon(
      previous ? LucideIcons.chevronLeft : LucideIcons.chevronRight,
      size: 18,
    ),
  );
}

class DiscoveryAdCard extends StatelessWidget {
  const DiscoveryAdCard({
    super.key,
    required this.item,
    required this.imageWidth,
    required this.visible,
    required this.onOpen,
    required this.onSkip,
    required this.onReport,
    required this.viewed,
    required this.skipUnlocked,
    this.enabled = true,
  });
  final AdFeedItem<RankedCoach> item;
  final int imageWidth;
  final bool visible;
  final VoidCallback onOpen;
  final VoidCallback onSkip;
  final VoidCallback onReport;
  final Duration Function() viewed;
  final bool skipUnlocked;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ad = item.ad;
    final uri = mediaUri(ad.imageUrl);
    return SwipeCard(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (ad.mediaType == AdMediaType.video && uri != null)
            StudentVideo(
              uri: uri,
              maxSeconds: (ad.videoDurationSeconds ?? 15).clamp(1, 15),
              autoplay: true,
              active: visible,
              cover: true,
            )
          else
            StudentPhoto(source: coachImage(ad.imageUrl, imageWidth)),
          _legibility,
          Positioned(
            top: 10,
            left: 14,
            right: 10,
            child: Row(
              children: [
                const AppBadge(
                  label: 'Publicidad',
                  background: AppColors.white,
                ),
                const Spacer(),
                IconButton.filled(
                  tooltip: 'Reportar anuncio',
                  onPressed: enabled ? onReport : null,
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: AppColors.white,
                  ),
                  icon: const Icon(LucideIcons.flag, size: 18),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            top: 66,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: SingleChildScrollView(
                reverse: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ad.advertiserName,
                      style: AppTypography.label.copyWith(
                        color: AppColors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ad.title,
                      style: AppTypography.title.copyWith(
                        color: AppColors.white,
                      ),
                    ),
                    if (ad.body case final body?)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          body,
                          style: AppTypography.body.copyWith(
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: ad.ctaLabel,
                      onPressed: onOpen,
                      enabled: enabled && mediaUri(ad.destinationUrl) != null,
                    ),
                    _AdCountdown(
                      viewed: viewed,
                      onSkip: onSkip,
                      enabled: enabled,
                      unlocked: skipUnlocked,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdCountdown extends StatefulWidget {
  const _AdCountdown({
    required this.viewed,
    required this.onSkip,
    required this.enabled,
    required this.unlocked,
  });
  final Duration Function() viewed;
  final VoidCallback onSkip;
  final bool enabled;
  final bool unlocked;

  @override
  State<_AdCountdown> createState() => _AdCountdownState();
}

class _AdCountdownState extends State<_AdCountdown> {
  Timer? _ticker;
  int _remaining = 3000;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      final remaining = (3000 - widget.viewed().inMilliseconds).clamp(1, 3000);
      if (remaining != _remaining) setState(() => _remaining = remaining);
      if (widget.unlocked) timer.cancel();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.unlocked
      ? TextButton(
          onPressed: widget.enabled ? widget.onSkip : null,
          style: TextButton.styleFrom(foregroundColor: AppColors.white),
          child: const Text('Omitir'),
        )
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  value: _remaining / 3000,
                  semanticsLabel: 'Tiempo para omitir el anuncio',
                  color: AppColors.lime,
                  strokeWidth: 2,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Omitir en ${(_remaining / 1000).ceil()} s',
                style: AppTypography.secondary.copyWith(color: AppColors.white),
              ),
            ],
          ),
        );
}
