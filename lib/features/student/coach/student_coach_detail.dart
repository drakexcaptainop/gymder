import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/app_routes.dart';
import '../../../app/session_controller.dart';
import '../../../core/dependencies.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/auth/auth_repository.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/contact_request.dart';
import '../../../domain/models/plan.dart';
import '../../../domain/models/review.dart';
import '../../../domain/models/student_profile.dart';
import '../../../domain/models/swipe.dart';
import '../../../domain/services/analytics_service.dart';
import '../../../domain/services/compatibility_scorer.dart';
import '../../../domain/services/moderation_service.dart';
import '../../../ui/ui.dart';
import '../student_actions.dart';
import '../student_resource.dart';
import '../student_support.dart';
import '../student_video.dart';
import 'student_plan_detail.dart';

class StudentCoachDetailPage extends StatelessWidget {
  const StudentCoachDetailPage({super.key, required this.coachId});
  final String coachId;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey((user.id, coachId)),
      create: (context) => StudentCoachDetailController(
        context.read<AppDependencies>(),
        user,
        context.read<StudentActivity>(),
        coachId,
      )..load(),
      child: const _CoachDetailView(),
    );
  }
}

class StudentCoachDetailData {
  StudentCoachDetailData({
    required this.coach,
    required this.compatibility,
    required this.plans,
    required this.reviews,
    required this.saved,
    required this.requests,
  });
  final Coach coach;
  final CompatibilityScore compatibility;
  final List<Plan> plans;
  final List<Review> reviews;
  bool saved;
  List<ContactRequest> requests;

  bool get matched =>
      requests.any((value) => value.status == ContactRequestStatus.accepted);
  bool get interested =>
      requests.any((value) => value.status == ContactRequestStatus.pending);
}

class StudentCoachDetailController
    extends StudentResource<StudentCoachDetailData> {
  StudentCoachDetailController(
    this.dependencies,
    this.student,
    this.activity,
    String coachId,
  ) : super(() async {
        final coach = await dependencies.getCoachDetail(coachId);
        if (coach == null || !coach.isAvailable || coach.isPaused) return null;
        final blocked = await dependencies.getBlockedUsers(student.id);
        if (blocked.contains(coach.id) || blocked.contains(coach.profileId)) {
          return null;
        }
        final result = await (
          dependencies.getStudentProfile(student.id),
          dependencies.getCoachPlans(coachId),
          dependencies.getCoachReviews(coachId),
          dependencies.isFavorite(studentId: student.id, coachId: coachId),
          dependencies.getMyContactRequests(student.id),
        ).wait;
        return StudentCoachDetailData(
          coach: coach,
          compatibility: computeCompatibility(
            result.$1 ?? StudentProfile(userId: student.id),
            coach,
          ),
          plans: result.$2,
          reviews: result.$3,
          saved: result.$4,
          requests: result.$5
              .where((request) => request.coachId == coachId)
              .toList(),
        );
      });

  final AppDependencies dependencies;
  final AppUser student;
  final StudentActivity activity;
  bool _viewRecorded = false;

  @override
  Future<void> load() async {
    await super.load();
    final data = value;
    if (_viewRecorded || data == null || error != null) return;
    _viewRecorded = true;
    unawaited(
      trackStudentEvent(
        () => dependencies.recordCoachProfileView(
          coachId: data.coach.id,
          viewerId: student.id,
        ),
      ),
    );
    unawaited(
      trackStudentEvent(
        () => dependencies.analyticsService.track(
          name: AnalyticsEventName.profileViewed,
          userId: student.id,
          properties: {'coachId': data.coach.id},
        ),
      ),
    );
  }

  Future<bool?> toggleSaved() => act(() async {
    final data = value!;
    data.saved = await dependencies.toggleFavorite(
      studentId: student.id,
      coachId: data.coach.id,
    );
    if (!data.saved) {
      data.requests = (await dependencies.getMyContactRequests(
        student.id,
      )).where((request) => request.coachId == data.coach.id).toList();
    }
    activity.changed(catalog: true);
    return data.saved;
  }, retry: toggleSaved);

  Future<bool?> block(VoidCallback onBlocked) => act(() async {
    await dependencies.blockUser(
      blockerId: student.id,
      blockedUserId: value!.coach.profileId,
    );
    activity.changed(catalog: true);
    onBlocked();
    return true;
  }, retry: () => block(onBlocked));

  Future<void> primaryAction({
    required void Function(StudentChatIntent) openChat,
    required void Function(String) showMessage,
  }) async {
    final data = value!;
    await act(
      () async {
        if (data.matched || data.coach.openMessages) {
          final chat = await studentChatIntent(
            dependencies: dependencies,
            studentId: student.id,
            coach: data.coach,
          );
          if (chat != null) {
            openChat(chat);
          } else {
            showMessage(
              'Tu conversación estará disponible cuando se abra el chat.',
            );
          }
          return;
        }
        final result = await dependencies.recordSwipe(
          studentId: student.id,
          coachId: data.coach.id,
          type: SwipeType.like,
          sessionId: activity.sessionId,
        );
        final request = result.contactRequest;
        if (request != null) {
          data.requests = [
            request,
            ...data.requests.where((item) => item.id != request.id),
          ];
        }
        data.saved = true;
        activity.changed(catalog: true);
        showMessage('Guardado en Favoritos');
      },
      retry: () => primaryAction(openChat: openChat, showMessage: showMessage),
    );
  }
}

enum _CoachMenu { share, report, block }

class _CoachDetailView extends StatelessWidget {
  const _CoachDetailView();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<StudentCoachDetailController>();
    final data = controller.value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil del coach'),
        actions: [
          if (data != null && controller.error == null)
            PopupMenuButton<_CoachMenu>(
              tooltip: 'Opciones del perfil',
              enabled: !controller.busy,
              icon: const Icon(LucideIcons.ellipsis),
              onSelected: (choice) =>
                  unawaited(_menu(context, controller, data.coach, choice)),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _CoachMenu.share,
                  child: Text('Compartir'),
                ),
                PopupMenuItem(
                  value: _CoachMenu.report,
                  child: Text('Reportar'),
                ),
                PopupMenuItem(value: _CoachMenu.block, child: Text('Bloquear')),
              ],
            ),
        ],
      ),
      body: StudentResourceBody(
        resource: controller,
        emptyTitle: 'Este perfil ya no está disponible',
        builder: (data) => _CoachDetailBody(
          data: data,
          onReview: () => _showReviews(context, data.reviews),
        ),
      ),
      bottomNavigationBar:
          data != null && !controller.loading && controller.error == null
          ? _CoachActions(controller: controller, data: data)
          : null,
    );
  }

  Future<void> _menu(
    BuildContext context,
    StudentCoachDetailController controller,
    Coach coach,
    _CoachMenu choice,
  ) async {
    switch (choice) {
      case _CoachMenu.share:
        final box = context.findRenderObject() as RenderBox?;
        final shareOrigin = box != null && box.hasSize
            ? box.localToGlobal(Offset.zero) & box.size
            : null;
        try {
          await SharePlus.instance.share(
            ShareParams(
              text: 'Conoce a ${coach.name} en Its Gymtastic.',
              sharePositionOrigin: shareOrigin,
            ),
          );
        } catch (_) {
          if (context.mounted) {
            AppSnack.show(
              context,
              'No se pudo compartir el perfil.',
              isError: true,
            );
          }
        }
      case _CoachMenu.report:
        await showStudentReport(
          context,
          dependencies: controller.dependencies,
          userId: controller.student.id,
          targetId: coach.profileId,
          targetType: ReportTargetType.coachProfile,
        );
      case _CoachMenu.block:
        final confirmed = await showDialog<bool>(
          context: context,
          animationStyle: MediaQuery.disableAnimationsOf(context)
              ? AnimationStyle.noAnimation
              : null,
          builder: (context) => AlertDialog(
            title: Text('¿Bloquear a ${coach.name}?'),
            content: const Text(
              'Su perfil dejará de aparecer en Descubrir y Favoritos.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancelar'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Bloquear'),
              ),
            ],
          ),
        );
        if (confirmed == true && context.mounted) {
          await controller.block(() {
            if (!context.mounted) return;
            if (context.canPop()) {
              context.pop();
            } else {
              context.goNamed(AppRoutes.studentDiscover);
            }
          });
        }
    }
  }

  Future<void> _showReviews(BuildContext context, List<Review> reviews) =>
      showAppBottomSheet<void>(
        context,
        builder: (_) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            const Text('Reseñas', style: AppTypography.section),
            for (final review in reviews) _ReviewTile(review),
          ],
        ),
      );
}

class _CoachActions extends StatelessWidget {
  const _CoachActions({required this.controller, required this.data});
  final StudentCoachDetailController controller;
  final StudentCoachDetailData data;

  @override
  Widget build(BuildContext context) {
    final contact = data.matched || data.coach.openMessages;
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (controller.actionError case final error?)
            StudentActionError(error, retry: controller.retryAction),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: data.saved ? 'Guardado' : 'Guardar',
                  icon: LucideIcons.heart,
                  enabled: !controller.busy,
                  onPressed: controller.toggleSaved,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PrimaryButton(
                  label: contact
                      ? 'Contactar'
                      : data.interested
                      ? 'Interés enviado'
                      : 'Me interesa',
                  isLoading: controller.busy,
                  enabled: contact || !data.interested,
                  onPressed: () => controller.primaryAction(
                    openChat: (chat) {
                      if (context.mounted) chat.open(context);
                    },
                    showMessage: (message) {
                      if (context.mounted) AppSnack.show(context, message);
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CoachDetailBody extends StatelessWidget {
  const _CoachDetailBody({required this.data, required this.onReview});
  final StudentCoachDetailData data;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final coach = data.coach;
    final location = coachLocation(coach);
    final reviews = [...data.reviews]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 4),
      children: [
        CoachGallery(coach: coach),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(coach.name, style: AppTypography.title),
                  if (coach.isVerified ||
                      coach.verificationStatus == VerificationStatus.verified)
                    const AppBadge(label: 'Verificado'),
                ],
              ),
              if (location.isNotEmpty || coach.experienceYears > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    [
                      if (location.isNotEmpty) location,
                      if (coach.experienceYears > 0)
                        '${coach.experienceYears} años de experiencia',
                    ].join(' · '),
                    style: AppTypography.secondary,
                  ),
                ),
              RatingStars(
                rating: coach.reviewsCount > 0 ? coach.rating : null,
                reviewCount: coach.reviewsCount,
                compact: true,
              ),
              const SizedBox(height: 18),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CompatPill(percentage: data.compatibility.score),
                    for (final reason in data.compatibility.reasons.take(3))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(LucideIcons.check, size: 18),
                            const SizedBox(width: 7),
                            Expanded(child: Text(reason)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              _CoachSection('Sobre mí', Text(coach.bio ?? 'Sin descripción.')),
              _CoachSection(
                'Especialidades',
                coach.effectiveSpecialties.isEmpty
                    ? const Text('Aún no indica especialidades.')
                    : Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final specialty in coach.effectiveSpecialties)
                            AppBadge(
                              label: specialty,
                              background: AppColors.lightGray,
                            ),
                        ],
                      ),
              ),
              _CoachSection(
                'Certificaciones',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (coach.certifications.isEmpty)
                      const Text('Aún no publica certificaciones.'),
                    for (final certification in coach.certifications)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(LucideIcons.award),
                        title: Text(certification.name),
                        subtitle: Text(
                          '${certification.institution} · ${certification.year}',
                        ),
                      ),
                    if (coach.languages.isNotEmpty)
                      Text(
                        'Idiomas · ${coach.languages.join(', ')}',
                        style: AppTypography.secondary,
                      ),
                  ],
                ),
              ),
              _CoachSection(
                'Modalidad y ubicación',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppBadge(
                      label: modalityLabel(coach.modality),
                      background: AppColors.navy,
                      foreground: AppColors.white,
                    ),
                    if (coach.zone case final zone?) ...[
                      const SizedBox(height: 12),
                      _ApproximateLocation(zone: zone),
                    ],
                    if (coach.schedule case final schedule?)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(schedule),
                      ),
                  ],
                ),
              ),
              _CoachSection('Planes', _PlansCarousel(plans: data.plans)),
              _CoachSection(
                'Reseñas',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (reviews.isEmpty)
                      const Text('Aún no hay reseñas.')
                    else ...[
                      _ReviewDistribution(reviews: reviews, coach: coach),
                      for (final review in reviews.take(3)) _ReviewTile(review),
                      if (reviews.length > 3)
                        TextButton(
                          onPressed: onReview,
                          child: const Text('Ver todas'),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CoachSection extends StatelessWidget {
  const _CoachSection(this.title, this.child);
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: AppTypography.section),
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

class CoachGallery extends StatefulWidget {
  const CoachGallery({super.key, required this.coach});
  final Coach coach;

  @override
  State<CoachGallery> createState() => _CoachGalleryState();
}

class _CoachGalleryState extends State<CoachGallery> {
  final _pages = PageController();
  int _index = 0;

  void _show(int index, int count) {
    final next = index % count;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(next);
    } else {
      unawaited(
        _pages.animateToPage(
          next,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.coach.photos;
    final video = mediaUri(widget.coach.shortVideoUrl);
    final photoCount = photos.length;
    final count = photoCount + (video == null ? 0 : 1);
    return LayoutBuilder(
      builder: (context, constraints) => AspectRatio(
        aspectRatio: 4 / 5,
        child: ColoredBox(
          color: AppColors.navy,
          child: count == 0
              ? const StudentPhoto()
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    PageView.builder(
                      controller: _pages,
                      itemCount: count,
                      onPageChanged: (value) => setState(() => _index = value),
                      itemBuilder: (context, index) => index < photoCount
                          ? StudentPhoto(
                              source: coachImage(
                                photos[index],
                                studentImageWidth(
                                  context,
                                  constraints.maxWidth,
                                ),
                              ),
                              label:
                                  'Foto ${index + 1} de ${widget.coach.name}',
                            )
                          : StudentVideo(
                              uri: video!,
                              maxSeconds: 30,
                              active: _index == index,
                            ),
                    ),
                    if (count > 1) ...[
                      Positioned(
                        top: 12,
                        right: 12,
                        child: AppBadge(
                          label: '${_index + 1} de $count',
                          background: AppColors.white,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton.filled(
                          tooltip: 'Elemento anterior',
                          onPressed: () => _show(_index - 1, count),
                          icon: const Icon(LucideIcons.chevronLeft),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton.filled(
                          tooltip: 'Elemento siguiente',
                          onPressed: () => _show(_index + 1, count),
                          icon: const Icon(LucideIcons.chevronRight),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _ApproximateLocation extends StatelessWidget {
  const _ApproximateLocation({required this.zone});
  final String zone;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Zona aproximada · $zone',
    image: true,
    child: ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: CustomPaint(
          painter: const _StreetPattern(),
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  const Icon(LucideIcons.mapPin, size: 26),
                  const SizedBox(height: 4),
                  Text(
                    zone,
                    textAlign: TextAlign.center,
                    style: AppTypography.label,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _StreetPattern extends CustomPainter {
  const _StreetPattern();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.lightGray);
    final line = Paint()
      ..color = AppColors.white
      ..strokeWidth = 5;
    for (var x = -30.0; x < size.width + 30; x += 38) {
      canvas.drawLine(Offset(x, 0), Offset(x + 30, size.height), line);
    }
    for (var y = 18.0; y < size.height + 30; y += 26) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 30), line);
    }
  }

  @override
  bool shouldRepaint(_StreetPattern oldDelegate) => false;
}

class _PlansCarousel extends StatefulWidget {
  const _PlansCarousel({required this.plans});
  final List<Plan> plans;

  @override
  State<_PlansCarousel> createState() => _PlansCarouselState();
}

class _PlansCarouselState extends State<_PlansCarousel> {
  final _scroll = ScrollController();

  void _shift(double distance) {
    final target = (_scroll.offset + distance).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      unawaited(
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 230),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.plans.isEmpty) {
      return const Text('Aún no hay planes disponibles.');
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth * .86).clamp(140.0, 360.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.plans.length > 1)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.plans.length} disponibles',
                      style: AppTypography.secondary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Plan anterior',
                    onPressed: () => _shift(-width - 10),
                    icon: const Icon(LucideIcons.chevronLeft),
                  ),
                  IconButton(
                    tooltip: 'Plan siguiente',
                    onPressed: () => _shift(width + 10),
                    icon: const Icon(LucideIcons.chevronRight),
                  ),
                ],
              ),
            SizedBox(
              height: 140 + MediaQuery.textScalerOf(context).scale(16) * 10,
              child: ListView.separated(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                itemCount: widget.plans.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final plan = widget.plans[index];
                  return SizedBox(
                    width: width,
                    child: AppCard(
                      backgroundColor: plan.isPopular
                          ? AppColors.navy
                          : AppColors.white,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              child: PlanSummary(plan: plan),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SecondaryButton(
                            key: ValueKey(plan.id),
                            label: 'Ver detalle',
                            onPressed: () => context.pushNamed(
                              AppRoutes.studentPlanDetail,
                              pathParameters: {'planId': plan.id},
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ReviewDistribution extends StatelessWidget {
  const _ReviewDistribution({required this.reviews, required this.coach});
  final List<Review> reviews;
  final Coach coach;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Column(
        children: [
          Text(
            coach.rating.toStringAsFixed(1).replaceAll('.', ','),
            style: AppTypography.title,
          ),
          Text('${coach.reviewsCount} reseñas', style: AppTypography.secondary),
        ],
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          children: [
            for (var stars = 5; stars > 0; stars--) ...[
              Semantics(
                label:
                    '$stars estrellas · ${reviews.where((value) => value.rating == stars).length} reseñas',
                child: ExcludeSemantics(
                  child: Row(
                    children: [
                      Text('$stars', style: AppTypography.secondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: LinearProgressIndicator(
                          value:
                              reviews
                                  .where((value) => value.rating == stars)
                                  .length /
                              reviews.length,
                          color: AppColors.navy,
                          backgroundColor: AppColors.lightGray,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile(this.review);
  final Review review;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(review.studentName, style: AppTypography.label),
          RatingStars(rating: review.rating.toDouble(), compact: true),
          if (review.comment case final comment?) Text(comment),
          if (review.coachReply case final reply?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Respuesta del coach · $reply',
                style: AppTypography.secondary,
              ),
            ),
        ],
      ),
    ),
  );
}
