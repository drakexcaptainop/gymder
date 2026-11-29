import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../app/app_routes.dart';
import '../../../app/session_controller.dart';
import '../../../core/dependencies.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/contact_request.dart';
import '../../../domain/models/swipe.dart';
import '../../../ui/ui.dart';
import '../student_actions.dart';
import '../student_resource.dart';
import '../student_support.dart';

enum StudentFavoriteTab {
  interested('Me interesa', 'Todavía no guardas coaches'),
  matches('Match', 'Aún no tienes matches'),
  passed('Pasados', 'No has pasado a nadie');

  const StudentFavoriteTab(this.label, this.empty);
  final String label;
  final String empty;
}

class StudentFavoritesPage extends StatelessWidget {
  const StudentFavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey(user.id),
      create: (context) => StudentFavoritesController(
        context.read<AppDependencies>(),
        user.id,
        context.read<StudentActivity>(),
      )..load(),
      child: const _FavoritesView(),
    );
  }
}

typedef StudentFavoritesData = ({
  Map<StudentFavoriteTab, List<Coach>> coaches,
  Set<String> superIds,
});

class StudentFavoritesController extends StudentResource<StudentFavoritesData> {
  StudentFavoritesController(this.dependencies, this.studentId, this.activity)
    : super(() async {
        final data = await (
          dependencies.getFavoriteCoaches(studentId),
          dependencies.getMyContactRequests(studentId),
          dependencies.getPassedCoaches(studentId),
          dependencies.getBlockedUsers(studentId),
        ).wait;
        final matches = <Coach>[];
        final matchedIds = <String>{};
        final requests = data.$2;
        for (final request in requests) {
          if (request.status != ContactRequestStatus.accepted ||
              !matchedIds.add(request.coachId)) {
            continue;
          }
          final match = await dependencies.getCoachDetail(request.coachId);
          if (match != null) matches.add(match);
        }
        final hidden = data.$4;
        bool visible(Coach coach) =>
            coach.isAvailable &&
            !coach.isPaused &&
            !hidden.contains(coach.id) &&
            !hidden.contains(coach.profileId);
        final superIds = requests
            .where(
              (request) =>
                  request.isSuperInterest &&
                  (request.status == ContactRequestStatus.pending ||
                      request.status == ContactRequestStatus.accepted),
            )
            .map((request) => request.coachId)
            .toSet();
        final favorites = data.$1.where(visible).toList();
        return (
          coaches: {
            StudentFavoriteTab.interested: [
              ...favorites.where((coach) => superIds.contains(coach.id)),
              ...favorites.where((coach) => !superIds.contains(coach.id)),
            ],
            StudentFavoriteTab.matches: matches.where(visible).toList(),
            StudentFavoriteTab.passed: data.$3.where(visible).toList(),
          },
          superIds: superIds,
        );
      });

  final AppDependencies dependencies;
  final String studentId;
  final StudentActivity activity;

  Future<void> remove(Coach coach) async {
    await act(() async {
      await dependencies.removeFavorite(
        studentId: studentId,
        coachId: coach.id,
      );
      activity.changed(catalog: true);
    }, retry: () => remove(coach));
  }

  Future<void> reconsider(Coach coach, void Function(String) onMatch) async {
    final result = await act(() async {
      final recorded = await dependencies.recordSwipe(
        studentId: studentId,
        coachId: coach.id,
        sessionId: activity.sessionId,
        type: SwipeType.like,
      );
      activity.changed(catalog: true);
      return recorded;
    }, retry: () => reconsider(coach, onMatch));
    final request = result?.contactRequest;
    if (result?.isMatch == true && request != null) onMatch(request.id);
  }

  Future<void> contact(
    Coach coach,
    void Function(StudentChatIntent) open,
  ) async {
    final chat = await act(() async {
      final intent = await studentChatIntent(
        dependencies: dependencies,
        studentId: studentId,
        coach: coach,
      );
      if (intent == null) {
        throw StateError('No se encontró la conversación del match.');
      }
      return intent;
    }, retry: () => contact(coach, open));
    if (chat != null) open(chat);
  }
}

class _FavoritesView extends StatefulWidget {
  const _FavoritesView();
  @override
  State<_FavoritesView> createState() => _FavoritesViewState();
}

class _FavoritesViewState extends State<_FavoritesView> {
  int? _revision;
  StudentFavoriteTab _tab = StudentFavoriteTab.interested;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<StudentFavoritesController>();
    final revision = context.select(
      (StudentActivity value) => value.favoritesRevision,
    );
    if (_revision != null && _revision != revision) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(controller.load());
      });
    }
    _revision = revision;
    return Scaffold(
      appBar: AppBar(title: const Text('Favoritos')),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<StudentFavoriteTab>(
                  segments: [
                    for (final tab in StudentFavoriteTab.values)
                      ButtonSegment(
                        value: tab,
                        label: Text(tab.label, textAlign: TextAlign.center),
                      ),
                  ],
                  showSelectedIcon: false,
                  selected: {_tab},
                  onSelectionChanged: controller.busy
                      ? null
                      : (value) => setState(() => _tab = value.single),
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? AppColors.white
                          : AppColors.lightGray,
                    ),
                    foregroundColor: const WidgetStatePropertyAll(
                      AppColors.navy,
                    ),
                  ),
                ),
              ),
            ),
            if (controller.actionError case final error?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: StudentActionError(error, retry: controller.retryAction),
              ),
            Expanded(
              child: StudentResourceBody(
                resource: controller,
                emptyTitle: _tab.empty,
                builder: (data) {
                  final coaches = data.coaches[_tab] ?? const <Coach>[];
                  if (coaches.isEmpty) {
                    return Center(
                      child: SingleChildScrollView(
                        child: EmptyState(
                          title: _tab.empty,
                          icon: LucideIcons.heart,
                          actionLabel: 'Ir a Descubrir',
                          onAction: () =>
                              context.goNamed(AppRoutes.studentDiscover),
                        ),
                      ),
                    );
                  }
                  return LayoutBuilder(
                    builder: (context, constraints) => GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        mainAxisExtent:
                            ((constraints.maxWidth - 42) / 2) * .86 +
                            MediaQuery.textScalerOf(context).scale(14) * 6 +
                            22,
                      ),
                      itemCount: coaches.length,
                      itemBuilder: (context, index) => _FavoriteCard(
                        coach: coaches[index],
                        tab: _tab,
                        superInterest: data.superIds.contains(
                          coaches[index].id,
                        ),
                        controller: controller,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteCard extends StatelessWidget {
  const _FavoriteCard({
    required this.coach,
    required this.tab,
    required this.superInterest,
    required this.controller,
  });
  final Coach coach;
  final StudentFavoriteTab tab;
  final bool superInterest;
  final StudentFavoritesController controller;

  @override
  Widget build(BuildContext context) {
    final (icon, label, callback) = switch (tab) {
      StudentFavoriteTab.interested => (
        LucideIcons.x,
        'Quitar de Favoritos',
        () => controller.remove(coach),
      ),
      StudentFavoriteTab.matches => (
        LucideIcons.messageCircle,
        'Contactar',
        () => controller.contact(coach, (chat) {
          if (context.mounted) chat.open(context);
        }),
      ),
      StudentFavoriteTab.passed => (
        LucideIcons.heart,
        'Me interesa',
        () => controller.reconsider(coach, (requestId) {
          controller.activity.celebratedRequests.add(requestId);
          if (context.mounted) {
            context.pushNamed(
              AppRoutes.studentMatch,
              pathParameters: {'coachId': coach.id},
              extra: requestId,
            );
          }
        }),
      ),
    };
    return LayoutBuilder(
      builder: (context, constraints) => AppCard(
        padding: EdgeInsets.zero,
        onTap: () => context.pushNamed(
          AppRoutes.studentCoachDetail,
          pathParameters: {'coachId': coach.id},
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: constraints.maxWidth * .86,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  StudentPhoto(
                    source: coachImage(
                      coach.coverPhoto,
                      studentImageWidth(context, constraints.maxWidth),
                    ),
                  ),
                  if (superInterest)
                    const Positioned(
                      top: 8,
                      left: 8,
                      child: AppBadge(
                        label: 'Super',
                        background: AppColors.cyan,
                      ),
                    ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IconButton.filled(
                      tooltip: '$label · ${coach.name}',
                      onPressed: controller.busy ? null : callback,
                      style: IconButton.styleFrom(
                        backgroundColor: tab == StudentFavoriteTab.interested
                            ? AppColors.white
                            : AppColors.lime,
                        foregroundColor: AppColors.navy,
                        minimumSize: const Size.square(44),
                      ),
                      icon: Icon(icon, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(coach.name, style: AppTypography.label),
                      if (coach.effectiveSpecialties.isNotEmpty)
                        Text(
                          coach.effectiveSpecialties.first,
                          style: AppTypography.secondary,
                        ),
                      const SizedBox(height: 4),
                      Text(coachPrice(coach), style: AppTypography.label),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
