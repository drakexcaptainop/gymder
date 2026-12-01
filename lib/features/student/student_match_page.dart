import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app/app_routes.dart';
import '../../app/session_controller.dart';
import '../../core/dependencies.dart';
import '../../core/preferences/app_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/auth/auth_repository.dart';
import '../../domain/models/app_notification.dart';
import '../../domain/models/coach.dart';
import '../../domain/models/contact_request.dart';
import '../../domain/models/student_profile.dart';
import '../../domain/services/analytics_service.dart';
import '../../ui/ui.dart';
import 'student_actions.dart';
import 'student_resource.dart';
import 'student_support.dart';

class StudentMatchPage extends StatelessWidget {
  const StudentMatchPage({super.key, required this.coachId, this.requestId});
  final String coachId;
  final String? requestId;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<SessionController>().user;
    if (user == null) return const SizedBox.shrink();
    return ChangeNotifierProvider(
      key: ValueKey((user.id, coachId)),
      create: (context) => _MatchController(
        context.read<AppDependencies>(),
        user,
        coachId,
        requestId: requestId,
      )..load(),
      child: const _MatchView(),
    );
  }
}

typedef _MatchData = ({
  Coach coach,
  StudentProfile? profile,
  ContactRequest request,
});

class _MatchController extends StudentResource<_MatchData> {
  _MatchController(
    this.dependencies,
    this.student,
    String coachId, {
    String? requestId,
  }) : super(() async {
         final data = await (
           dependencies.getCoachDetail(coachId),
           dependencies.getStudentProfile(student.id),
           dependencies.getMyContactRequests(student.id),
           dependencies.getBlockedUsers(student.id),
         ).wait;
         final coach = data.$1;
         if (coach == null ||
             data.$4.contains(coach.id) ||
             data.$4.contains(coach.profileId)) {
           return null;
         }
         for (final request in data.$3) {
           if (request.coachId == coachId &&
               request.status == ContactRequestStatus.accepted &&
               (requestId == null || request.id == requestId)) {
             return (coach: coach, profile: data.$2, request: request);
           }
         }
         return null;
       });

  final AppDependencies dependencies;
  final AppUser student;

  Future<void> sendMessage(void Function(StudentChatIntent) open) async {
    final data = value!;
    final chat = await act(() async {
      final saved = await readPendingPlanDraft(dependencies, data.request.id);
      final intent = await studentChatIntent(
        dependencies: dependencies,
        studentId: student.id,
        coach: data.coach,
        draft: saved?.draft,
        planTitle: saved?.title,
      );
      if (intent == null) {
        throw StateError('La conversación aún no está disponible.');
      }
      return intent;
    }, retry: () => sendMessage(open));
    if (chat != null) open(chat);
  }
}

class _MatchView extends StatelessWidget {
  const _MatchView();

  void _leave(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRoutes.studentDiscover);
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = context.watch<_MatchController>();
    final showCelebration =
        !match.loading && match.error == null && match.value != null;
    return Scaffold(
      backgroundColor: showCelebration ? AppColors.navy : AppColors.white,
      appBar: showCelebration
          ? null
          : AppBar(
              title: const Text('Match'),
              leading: BackButton(onPressed: () => _leave(context)),
            ),
      body: SafeArea(
        child: StudentResourceBody(
          resource: match,
          emptyTitle: 'Este match no está disponible',
          builder: (data) => Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 390),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MatchPhotos(
                      studentName: data.profile?.name ?? match.student.name,
                      studentPhoto:
                          data.profile?.photoUrl ?? match.student.photoUrl,
                      coach: data.coach,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      '¡Es un match!',
                      textAlign: TextAlign.center,
                      style: AppTypography.title.copyWith(
                        fontSize: 34,
                        color: AppColors.lime,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${data.coach.name} aceptó tu solicitud de contacto. Ya pueden escribirse.',
                      textAlign: TextAlign.center,
                      style: AppTypography.body.copyWith(
                        color: AppColors.white,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (match.actionError case final error?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          isOffline(error)
                              ? 'Sin conexión'
                              : 'No se pudo abrir el chat.',
                          style: AppTypography.body.copyWith(
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    PrimaryButton(
                      label: match.actionError == null
                          ? 'Enviar mensaje'
                          : 'Reintentar',
                      isLoading: match.busy,
                      onPressed: () => match.sendMessage((intent) {
                        if (context.mounted) {
                          intent.open(context, replace: true);
                        }
                      }),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.white,
                        minimumSize: const Size(double.infinity, 48),
                      ),
                      onPressed: match.busy ? null : () => _leave(context),
                      child: const Text('Seguir explorando'),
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
}

class _MatchPhotos extends StatelessWidget {
  const _MatchPhotos({
    required this.studentName,
    required this.studentPhoto,
    required this.coach,
  });
  final String studentName;
  final String? studentPhoto;
  final Coach coach;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = (constraints.maxWidth / 2.6).clamp(54.0, 120.0);
      final reduced = MediaQuery.disableAnimationsOf(context);
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: reduced ? Duration.zero : const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.translate(
              offset: Offset((value - .5) * 28, 0),
              child: _ring(
                AppColors.navy,
                StudentAvatar(name: studentName, url: studentPhoto, size: size),
              ),
            ),
            Transform.translate(
              offset: Offset((.5 - value) * 28, 0),
              child: _ring(
                AppColors.lime,
                AppAvatar(
                  name: coach.name,
                  imageUrl: coach.coverPhoto,
                  size: size,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _ring(Color color, Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color, width: 3),
    ),
    child: Padding(padding: const EdgeInsets.all(3), child: child),
  );
}

/// Consulta el puerto de avisos del mock al volver a la app y mientras se
/// explora. El futuro adaptador push puede abrir la misma ruta por ID.
class StudentMatchWatcher extends StatefulWidget {
  const StudentMatchWatcher({super.key, required this.child});
  final Widget child;

  @override
  State<StudentMatchWatcher> createState() => _StudentMatchWatcherState();
}

class _StudentMatchWatcherState extends State<StudentMatchWatcher>
    with WidgetsBindingObserver {
  Timer? _refresh;
  bool _checking = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_check());
    });
    _refresh = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_check()),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) unawaited(_check());
  }

  Future<void> _check() async {
    if (_checking || !_foreground || ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final user = context.read<SessionController>().user;
    if (user == null) return;
    final dependencies = context.read<AppDependencies>();
    final activity = context.read<StudentActivity>();
    final preferences = context.read<AppPreferences>();
    _checking = true;
    try {
      final notifications = await dependencies.getNotifications(user.id);
      final pending = notifications
          .where(
            (notice) =>
                !notice.isRead &&
                notice.type == NotificationType.contactRequestResolved,
          )
          .toList();
      if (!mounted || pending.isEmpty) return;
      final data = await (
        dependencies.getMyContactRequests(user.id),
        dependencies.getBlockedUsers(user.id),
        preferences.getBool(
          '${PrefKeys.notificationsEnabled}_${user.id}',
          defaultValue: true,
        ),
      ).wait;
      final matches = {
        for (final request in data.$1)
          if (request.status == ContactRequestStatus.accepted)
            request.id: request,
      };
      for (final notice in pending) {
        final match = matches[notice.contactRequestId];
        if (match == null) {
          await dependencies.markNotificationRead(notice.id);
          continue;
        }
        if (!data.$3) {
          await dependencies.markNotificationRead(notice.id);
          if (mounted) activity.changed();
          continue;
        }
        if (activity.celebratedRequests.contains(match.id)) {
          await dependencies.markNotificationRead(notice.id);
          continue;
        }
        final coach = await dependencies.getCoachDetail(match.coachId);
        if (coach == null ||
            data.$2.contains(coach.id) ||
            data.$2.contains(coach.profileId)) {
          continue;
        }
        if (!mounted ||
            !_foreground ||
            ModalRoute.isCurrentOf(context) != true) {
          return;
        }
        activity.celebratedRequests.add(match.id);
        activity.changed();
        unawaited(
          trackStudentEvent(() => dependencies.markNotificationRead(notice.id)),
        );
        unawaited(
          trackStudentEvent(
            () => dependencies.analyticsService.track(
              name: AnalyticsEventName.matchCreated,
              userId: user.id,
              properties: {'coachId': match.coachId, 'requestId': match.id},
            ),
          ),
        );
        await context.pushNamed<void>(
          AppRoutes.studentMatch,
          pathParameters: {'coachId': match.coachId},
          extra: match.id,
        );
        return;
      }
    } catch (_) {
      // El siguiente ciclo vuelve a consultar los avisos.
    } finally {
      _checking = false;
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
