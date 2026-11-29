import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/app_routes.dart';
import '../../../app/auth/auth_design.dart';
import '../../../app/session_controller.dart';
import '../../../core/dependencies.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/swipe.dart';
import '../../../domain/services/ad_feed_inserter.dart';
import '../../../domain/services/consent_service.dart';
import '../../../domain/services/moderation_service.dart';
import '../../../ui/ui.dart';
import '../student_actions.dart';
import '../student_support.dart';
import 'discovery_cards.dart';
import 'discovery_controller.dart';
import 'discovery_filters.dart';

class DiscoveryTabVisibility {
  const DiscoveryTabVisibility(this.visible);
  final bool visible;
}

class DiscoveryPage extends StatelessWidget {
  const DiscoveryPage({super.key, this.loadFeed});
  final DiscoveryFeedLoader? loadFeed;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey(user.id),
      create: (context) => DiscoveryController(
        dependencies: context.read<AppDependencies>(),
        studentId: user.id,
        sessionId: context.read<StudentActivity>().sessionId,
        adFree: user.adFree,
        tracking: context.read<TrackingTransparencyService?>(),
        visible: context.read<DiscoveryTabVisibility?>()?.visible ?? true,
        loadFeed: loadFeed,
      )..load(),
      child: const _DiscoveryView(),
    );
  }
}

class _DiscoveryView extends StatefulWidget {
  const _DiscoveryView();

  @override
  State<_DiscoveryView> createState() => _DiscoveryViewState();
}

class _DiscoveryViewState extends State<_DiscoveryView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _drag = ValueNotifier(Offset.zero);
  late final AnimationController _animation;
  Offset _from = Offset.zero;
  Offset _to = Offset.zero;
  bool _moving = false;
  bool _foreground = true;
  bool _tabVisible = true;
  bool _covered = false;
  bool _tutorialChecked = false;
  SwipeType? _failedSwipe;
  int? _catalogRevision;
  double _width = 0;
  double _height = 0;
  DiscoveryController? _controller;
  List<String?> _preloaded = const [];

  bool get _visible => _foreground && _tabVisible && !_covered;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController.unbounded(vsync: this);
    _animation.addListener(() {
      _drag.value = Offset.lerp(_from, _to, _animation.value)!;
    });
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _controller?.setVisible(_visible);
    if (_foreground) {
      if (_controller?.tracking != null) {
        unawaited(_controller?.load());
      } else {
        _controller?.refreshLimits();
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = context.read<DiscoveryController>();
    _controller = controller;
    _tabVisible = context.watch<DiscoveryTabVisibility?>()?.visible ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controller.setVisible(_visible);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _animation.dispose();
    _drag.dispose();
    super.dispose();
  }

  Future<T?> _cover<T>(Future<T> Function() action) async {
    setState(() => _covered = true);
    _controller?.setVisible(false);
    try {
      return await action();
    } finally {
      if (mounted) {
        setState(() => _covered = false);
        _controller?.setVisible(_visible);
      }
    }
  }

  Future<void> _tutorial(DiscoveryController controller) async {
    if (_tutorialChecked || !_visible || controller.current == null) return;
    _tutorialChecked = true;
    final preferences = context.read<AppPreferences>();
    try {
      if (await preferences.getBool(PrefKeys.swipeTutorialSeen) || !mounted) {
        return;
      }
      if (!_visible) {
        _tutorialChecked = false;
        return;
      }
      await _cover(
        () => showDialog<void>(
          context: context,
          builder: (_) => const _SwipeTutorial(),
          animationStyle: MediaQuery.disableAnimationsOf(context)
              ? AnimationStyle.noAnimation
              : null,
        ),
      );
      await preferences.setBool(PrefKeys.swipeTutorialSeen, true);
    } catch (_) {
      // Un fallo de preferencias no impide explorar.
    }
  }

  Future<void> _filters(DiscoveryController controller) async {
    final draft = await _cover(() => showDiscoveryFilters(context, controller));
    if (mounted && draft != null) await controller.applyFilter(draft);
  }

  Future<void> _openCoach(String id) async {
    await _cover(
      () => context.pushNamed<void>(
        AppRoutes.studentCoachDetail,
        pathParameters: {'coachId': id},
      ),
    );
  }

  Future<void> _openAd(DiscoveryController controller) async {
    final uri = mediaUri(controller.currentAd?.ad.destinationUrl);
    if (uri == null || _moving || _covered) return;
    try {
      controller.clickAd();
      final opened = await _cover(
        () => launchUrl(uri, mode: LaunchMode.inAppWebView),
      );
      if (opened != true) throw StateError('No se pudo abrir el enlace');
    } catch (_) {
      if (mounted) {
        AppSnack.show(
          context,
          'No se pudo abrir el enlace. Inténtalo de nuevo.',
          isError: true,
        );
      }
    }
  }

  Future<void> _reportAd(DiscoveryController controller) async {
    final ad = controller.currentAd?.ad;
    if (ad == null) return;
    await _cover(
      () => showStudentReport(
        context,
        dependencies: controller.dependencies,
        userId: controller.studentId,
        targetId: ad.id,
        targetType: ReportTargetType.ad,
      ),
    );
  }

  void _preload(DiscoveryController controller, int width) {
    final images = controller.upcoming
        .map(cardImage)
        .whereType<String>()
        .take(3)
        .toList();
    if (_preloaded.length == images.length &&
        _preloaded.asMap().entries.every(
          (entry) => entry.value == images[entry.key],
        )) {
      return;
    }
    _preloaded = images;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final url in images) {
        final image = coachImage(url, width);
        if (image != null) {
          unawaited(precacheImage(image, context, onError: (_, _) {}));
        }
      }
    });
  }

  Future<void> _animateTo(Offset target, {bool spring = false}) async {
    if (MediaQuery.disableAnimationsOf(context)) {
      _drag.value = target;
      return;
    }
    _from = _drag.value;
    _to = target;
    _animation.value = 0;
    try {
      if (spring) {
        await _animation
            .animateWith(
              SpringSimulation(
                const SpringDescription(mass: 1, stiffness: 340, damping: 24),
                0,
                1,
                0,
              ),
            )
            .orCancel;
      } else {
        await _animation
            .animateTo(
              1,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeIn,
            )
            .orCancel;
      }
    } on TickerCanceled {
      return;
    }
  }

  void _resetDrag() {
    _animation.stop();
    _drag.value = Offset.zero;
  }

  Future<void> _release(DiscoveryController controller) async {
    if (_moving || controller.busy || _width <= 0) return;
    final drag = _drag.value;
    if (controller.currentAd != null && dismissAdGesture(drag, _width)) {
      final horizontal = drag.dx.abs() >= drag.dy.abs();
      await _dismissAd(
        controller,
        horizontal
            ? Offset(drag.dx.sign * _width * 1.4, drag.dy)
            : Offset(drag.dx, drag.dy.sign * _height * 1.4),
      );
      return;
    }
    final intent = swipeDecision(drag, _width);
    if (intent != null && controller.canSwipe(intent)) {
      await _swipe(controller, intent);
    } else {
      final message = controller.superUnavailable;
      if (intent == SwipeType.superInterest &&
          controller.currentAd == null &&
          message != null) {
        AppSnack.show(context, message);
      }
      await _springBack();
    }
  }

  Future<void> _springBack() async {
    if (_moving) return;
    setState(() => _moving = true);
    await _animateTo(Offset.zero, spring: true);
    if (!mounted) return;
    _resetDrag();
    setState(() => _moving = false);
  }

  Future<void> _dismissAd(
    DiscoveryController controller, [
    Offset? offset,
  ]) async {
    if (_moving ||
        controller.currentAd == null ||
        controller.loading ||
        (offset == null && !controller.canSkipAd)) {
      return;
    }
    controller.setAnimatingDecision(true);
    setState(() => _moving = true);
    try {
      await _animateTo(offset ?? Offset(-_width * 1.4, 0));
      if (!mounted) return;
      controller.dismissAd(gesture: offset != null);
    } finally {
      controller.setAnimatingDecision(false);
    }
    _resetDrag();
    setState(() => _moving = false);
  }

  Future<void> _swipe(DiscoveryController controller, SwipeType type) async {
    if (_moving || !controller.canSwipe(type)) return;
    final item = controller.current as CoachFeedItem<RankedCoach>;
    final activity = context.read<StudentActivity>();
    setState(() {
      _moving = true;
      _failedSwipe = null;
    });
    final offset = switch (type) {
      SwipeType.like => Offset(_width * 1.4, _drag.value.dy),
      SwipeType.pass => Offset(-_width * 1.4, _drag.value.dy),
      SwipeType.superInterest => Offset(_drag.value.dx, -_height * 1.4),
    };
    controller.setAnimatingDecision(true);
    final SwipeResult? result;
    try {
      await _animateTo(offset);
      if (!mounted) return;
      result = await controller.swipe(type);
    } finally {
      controller.setAnimatingDecision(false);
    }
    if (!mounted) return;
    _resetDrag();
    setState(() {
      _moving = false;
      if (result == null && controller.actionError != null) _failedSwipe = type;
    });
    if (result == null) return;
    activity.changed();
    final request = result.contactRequest;
    if (result.isMatch &&
        request != null &&
        activity.celebratedRequests.add(request.id)) {
      await _cover(
        () => context.pushNamed<void>(
          AppRoutes.studentMatch,
          pathParameters: {'coachId': item.coach.coach.id},
          extra: request.id,
        ),
      );
    } else if (type != SwipeType.pass) {
      AppSnack.show(
        context,
        type == SwipeType.like
            ? 'Guardado en Favoritos'
            : 'Super interés enviado',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DiscoveryController>();
    final revision = context.select(
      (StudentActivity value) => value.catalogRevision,
    );
    _catalogRevision ??= revision;
    if (_visible && _catalogRevision != revision) {
      _catalogRevision = revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(controller.load());
      });
    }
    final current = controller.current;
    if (!_tutorialChecked &&
        current != null &&
        _visible &&
        !controller.loading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_tutorial(controller));
      });
    }
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 16, 4),
              child: Row(
                children: [
                  const BrandMark(size: 28),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Its Gymtastic',
                      style: AppTypography.section.copyWith(fontSize: 19),
                    ),
                  ),
                  Stack(
                    children: [
                      IconButton.outlined(
                        tooltip: controller.filter.hasActiveFilters
                            ? 'Filtros activos'
                            : 'Filtros',
                        onPressed: _moving ? null : () => _filters(controller),
                        icon: const Icon(LucideIcons.filter, size: 20),
                      ),
                      if (controller.filter.hasActiveFilters)
                        const Positioned(
                          top: 12,
                          right: 10,
                          child: IgnorePointer(
                            child: CircleAvatar(
                              radius: 4,
                              backgroundColor: AppColors.lime,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(child: _body(controller, current)),
            if (controller.actionError case final error?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isOffline(error)
                          ? 'Sin conexión'
                          : 'No se pudo completar la acción.',
                      style: AppTypography.secondary.copyWith(
                        color: AppColors.errorText,
                      ),
                    ),
                    TextButton(
                      onPressed:
                          controller.retryAction ??
                          () {
                            final failed = _failedSwipe;
                            if (failed == null) {
                              controller.clearActionError();
                            } else {
                              unawaited(_swipe(controller, failed));
                            }
                          },
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            if (current != null &&
                !controller.loading &&
                controller.error == null)
              _actions(controller)
            else if (!controller.loading &&
                controller.error == null &&
                controller.limits.canUndo)
              _actions(controller),
          ],
        ),
      ),
    );
  }

  Widget _body(DiscoveryController controller, FeedItem<RankedCoach>? current) {
    if (controller.loading) return const StudentSkeleton();
    if (controller.error case final error?) {
      return StudentProblem(error, retry: controller.load);
    }
    if (current == null) {
      return Center(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const EmptyState(
                  title: 'Ya viste todos los coaches de tu zona',
                  icon: LucideIcons.layers,
                  message:
                      'Ajusta tus filtros o vuelve a explorar los perfiles que pasaste.',
                ),
                PrimaryButton(
                  label: 'Ampliar distancia',
                  onPressed: controller.widenDistance,
                ),
                const SizedBox(height: 8),
                SecondaryButton(
                  label: 'Revisar los que pasaste',
                  onPressed: () async {
                    await controller.reviewPassed();
                    if (mounted &&
                        controller.actionError == null &&
                        controller.error == null) {
                      context.read<StudentActivity>().changed();
                      if (controller.current == null) {
                        AppSnack.show(
                          context,
                          'No hay perfiles pasados con estos filtros. Prueba ajustarlos.',
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          _width = constraints.maxWidth;
          _height = constraints.maxHeight;
          final imageWidth = studentImageWidth(context, _width);
          final next = controller.next;
          _preload(controller, imageWidth);
          final front = switch (current) {
            CoachFeedItem(:final coach) => DiscoveryCoachCard(
              key: ValueKey(coach.coach.id),
              ranked: coach,
              imageWidth: imageWidth,
              onOpen: () {
                if (!_moving) unawaited(_openCoach(coach.coach.id));
              },
            ),
            final AdFeedItem<RankedCoach> ad => DiscoveryAdCard(
              key: ValueKey((ad.feedPosition, ad.ad.id)),
              item: ad,
              imageWidth: imageWidth,
              visible: _visible,
              onOpen: () => _openAd(controller),
              viewed: () => controller.adViewed,
              skipUnlocked: controller.canSkipAd,
              onSkip: () => _dismissAd(controller),
              onReport: () => _reportAd(controller),
              enabled: !_moving,
            ),
          };
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              if (next != null)
                ExcludeSemantics(
                  child: Transform.translate(
                    offset: const Offset(0, 12),
                    child: Transform.scale(
                      scale: .95,
                      child: SwipeCard(
                        child: StudentPhoto(
                          source: coachImage(cardImage(next), imageWidth),
                        ),
                      ),
                    ),
                  ),
                ),
              RepaintBoundary(
                child: ValueListenableBuilder(
                  valueListenable: _drag,
                  child: front,
                  builder: (context, drag, child) => Transform.translate(
                    offset: drag,
                    child: Transform.rotate(
                      angle:
                          _width <= 0 || MediaQuery.disableAnimationsOf(context)
                          ? 0
                          : (drag.dx / _width * .26).clamp(-.3, .3),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          GestureDetector(
                            onPanUpdate: _moving || controller.busy
                                ? null
                                : (details) => _drag.value += details.delta,
                            onPanEnd: _moving || controller.busy
                                ? null
                                : (_) => _release(controller),
                            onPanCancel: () {
                              if (_drag.value != Offset.zero) {
                                unawaited(_springBack());
                              }
                            },
                            child: child,
                          ),
                          if (current is CoachFeedItem<RankedCoach> &&
                              drag.distance > _width * .13)
                            IgnorePointer(child: _SwipeStamp(drag: drag)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _actions(DiscoveryController controller) {
    final showingAd = controller.currentAd != null;
    final disabled = _moving || controller.busy || showingAd;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              _SwipeButton(
                icon: LucideIcons.undo2,
                label: 'Deshacer',
                color: AppColors.lightGray,
                size: 48,
                explanation: controller.limits.undosRemainingInSession > 0
                    ? ['1 por sesión', ?controller.undoUnavailable].join('. ')
                    : controller.undoUnavailable,
                onPressed: disabled || !controller.limits.canUndo
                    ? null
                    : () async {
                        final activity = context.read<StudentActivity>();
                        if (await controller.undo()) activity.changed();
                      },
              ),
              _SwipeButton(
                icon: LucideIcons.x,
                label: 'Pasar',
                color: AppColors.white,
                size: 62,
                onPressed: disabled || !controller.canSwipe(SwipeType.pass)
                    ? null
                    : () => _swipe(controller, SwipeType.pass),
              ),
              _SwipeButton(
                icon: LucideIcons.star,
                label: 'Super interés',
                color: AppColors.cyan,
                size: 52,
                explanation: controller.superUnavailable ?? '1 por día',
                onPressed:
                    disabled || !controller.canSwipe(SwipeType.superInterest)
                    ? null
                    : () => _swipe(controller, SwipeType.superInterest),
              ),
              _SwipeButton(
                icon: LucideIcons.heart,
                label: 'Me interesa',
                color: AppColors.lime,
                size: 62,
                onPressed: disabled || !controller.canSwipe(SwipeType.like)
                    ? null
                    : () => _swipe(controller, SwipeType.like),
              ),
            ],
          ),
          if (showingAd)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: DarkButton(
                label: 'Continuar',
                onPressed: () => _dismissAd(controller),
                enabled: controller.canSkipAd && !_moving,
              ),
            )
          else if (controller.superUnavailable != null ||
              controller.limits.undosRemainingInSession == 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  if (controller.limits.undosRemainingInSession == 0)
                    controller.undoUnavailable!,
                  ?controller.superUnavailable,
                ].join(' '),
                textAlign: TextAlign.center,
                style: AppTypography.secondary,
              ),
            ),
        ],
      ),
    );
  }
}

class _SwipeButton extends StatelessWidget {
  const _SwipeButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.size,
    this.onPressed,
    this.explanation,
  });
  final IconData icon;
  final String label;
  final Color color;
  final double size;
  final VoidCallback? onPressed;
  final String? explanation;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: explanation == null ? label : '$label. $explanation',
    child: Semantics(
      button: true,
      label: label,
      hint: explanation,
      enabled: onPressed != null,
      onTap: onPressed,
      excludeSemantics: true,
      child: PressScale(
        enabled: onPressed != null,
        pressedScale: .85,
        child: SizedBox.square(
          dimension: size,
          child: IconButton(
            onPressed: onPressed,
            icon: Icon(icon, size: size >= 60 ? 27 : 21),
            style: ButtonStyle(
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.disabled)
                    ? AppColors.blueGray
                    : AppColors.navy,
              ),
              backgroundColor: WidgetStatePropertyAll(
                onPressed == null ? AppColors.lightGray : color,
              ),
              side: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? const BorderSide(color: AppColors.cyan, width: 2)
                    : const BorderSide(color: AppColors.lightGray),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SwipeStamp extends StatelessWidget {
  const _SwipeStamp({required this.drag});
  final Offset drag;

  @override
  Widget build(BuildContext context) {
    final up = -drag.dy > drag.dx.abs();
    final right = drag.dx >= 0;
    if (!up && drag.dy > drag.dx.abs()) return const SizedBox.shrink();
    final (label, color, alignment, rotation) = up
        ? ('SUPER INTERÉS', AppColors.cyan, Alignment.topCenter, 0.0)
        : right
        ? ('ME INTERESA', AppColors.lime, Alignment.topLeft, -.20944)
        : ('PASAR', AppColors.lightGray, Alignment.topRight, .20944);
    return Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 72),
        child: Transform.rotate(
          angle: MediaQuery.disableAnimationsOf(context) ? 0 : rotation,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            decoration: BoxDecoration(
              border: Border.all(color: color, width: 3),
              color: AppColors.navy.withValues(alpha: .8),
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
            child: Text(
              label,
              style: AppTypography.section.copyWith(color: color),
            ),
          ),
        ),
      ),
    );
  }
}

class _SwipeTutorial extends StatefulWidget {
  const _SwipeTutorial();

  @override
  State<_SwipeTutorial> createState() => _SwipeTutorialState();
}

class _SwipeTutorialState extends State<_SwipeTutorial> {
  int _step = 0;
  static const _steps = [
    (
      'Desliza a la derecha',
      'Si te interesa un coach, lo guardamos en Favoritos y le avisamos.',
      LucideIcons.heart,
      AppColors.lime,
    ),
    (
      'Desliza a la izquierda',
      'Pasa al siguiente coach. Podrás revisar los perfiles que pasaste.',
      LucideIcons.x,
      AppColors.lightGray,
    ),
    (
      'Desliza hacia arriba',
      'Envía un Super interés. Tienes uno por día.',
      LucideIcons.star,
      AppColors.cyan,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final (title, body, icon, color) = _steps[_step];
    return AlertDialog(
      title: Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: color,
            foregroundColor: AppColors.navy,
            child: AnimatedIconSwap(child: Icon(icon, key: ValueKey(_step))),
          ),
          const SizedBox(height: 8),
          Text('${_step + 1} de 3', style: AppTypography.secondary),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.section,
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Text(body, textAlign: TextAlign.center),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Saltar'),
        ),
        PrimaryButton(
          label: _step == 2 ? 'Entendido' : 'Siguiente',
          expand: false,
          onPressed: () => _step == 2
              ? Navigator.of(context).pop()
              : setState(() => _step++),
        ),
      ],
    );
  }
}
