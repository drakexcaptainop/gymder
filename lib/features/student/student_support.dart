import 'dart:async';
import 'dart:io' show SocketException;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/session_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/auth/auth_repository.dart';
import '../../domain/models/coach.dart';
import '../../ui/ui.dart';

/// Cambios que deben reflejarse en las pestañas conservadas por el router.
class StudentActivity extends ChangeNotifier {
  static int _sequence = 0;
  String? _userId;
  String _sessionId = '';
  int catalogRevision = 0;
  int favoritesRevision = 0;
  final Map<String, ImageProvider<Object>> localAvatars = {};
  final Set<String> celebratedRequests = {};

  String get sessionId => _sessionId;

  void bind(SessionController session) {
    final id = session.role == UserRole.student ? session.user?.id : null;
    if (id == _userId) return;
    _userId = id;
    _sessionId = '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
    localAvatars.clear();
    celebratedRequests.clear();
    catalogRevision = 0;
    favoritesRevision = 0;
  }

  void changed({bool catalog = false}) {
    favoritesRevision++;
    if (catalog) catalogRevision++;
    notifyListeners();
  }
}

const studentGoals = [
  'Bajar de peso',
  'Ganar músculo',
  'Fuerza',
  'Resistencia',
  'Movilidad',
  'Rehabilitación',
  'Preparación para competencia',
  'Salud general',
];

String modalityLabel(CoachModality? modality) => switch (modality) {
  CoachModality.online => 'Online',
  CoachModality.inPerson => 'Presencial',
  CoachModality.hybrid => 'Presencial y online',
  null => 'Modalidad por confirmar',
};

String amount(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(2).replaceAll('.', ',');

String priceLabel(double value, String? currency) =>
    '${switch (currency) {
      'BOB' => 'Bs ',
      'USD' || null => r'$',
      _ => '$currency ',
    }}${amount(value)}';

String coachPrice(Coach coach) => coach.startingPrice == null
    ? 'Precio a consultar'
    : 'Desde ${priceLabel(coach.startingPrice!, coach.currencyCode)} / mes';

String coachLocation(Coach coach) => [
  ?coach.city,
  if (coach.modality == CoachModality.online)
    'Online'
  else if (coach.distanceKm case final distance?)
    'a ${amount(distance)} km',
].join(' · ');

Uri? mediaUri(String? value) {
  final uri = Uri.tryParse(value ?? '');
  return uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty
      ? uri
      : null;
}

ImageProvider<Object>? coachImage(String? url, int width) {
  final uri = mediaUri(url);
  return uri == null
      ? null
      : ResizeImage.resizeIfNeeded(width, null, NetworkImage(uri.toString()));
}

int studentImageWidth(BuildContext context, double logicalWidth) =>
    (logicalWidth * MediaQuery.devicePixelRatioOf(context)).round().clamp(
      160,
      1200,
    );

class StudentPhoto extends StatelessWidget {
  const StudentPhoto({super.key, this.source, this.label});
  final ImageProvider<Object>? source;
  final String? label;

  @override
  Widget build(BuildContext context) {
    const fallback = ColoredBox(
      color: AppColors.navy,
      child: Center(
        child: Icon(LucideIcons.image, color: AppColors.white, size: 32),
      ),
    );
    final image = source;
    if (image == null) return fallback;
    return Image(
      image: image,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      semanticLabel: label,
      excludeFromSemantics: label == null,
      frameBuilder: (context, child, frame, synchronous) =>
          synchronous || frame != null
          ? child
          : const SkeletonBox(height: double.infinity),
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }
}

class StudentAvatar extends StatelessWidget {
  const StudentAvatar({
    super.key,
    required this.name,
    this.url,
    this.size = 72,
  });
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) => AppAvatar(
    name: name,
    size: size,
    imageUrl: url,
    image: context.read<StudentActivity>().localAvatars[url],
  );
}

bool isOffline(Object error) => switch (error) {
  AuthFailure(:final code) => code == AuthFailureCode.sinConexion,
  SocketException() => true,
  AsyncError(:final error) => isOffline(error),
  ParallelWaitError(:final errors) => switch (errors) {
    (final a, final b) => [a, b].whereType<AsyncError>().any(isOffline),
    (final a, final b, final c) => [
      a,
      b,
      c,
    ].whereType<AsyncError>().any(isOffline),
    (final a, final b, final c, final d) => [
      a,
      b,
      c,
      d,
    ].whereType<AsyncError>().any(isOffline),
    (final a, final b, final c, final d, final e) => [
      a,
      b,
      c,
      d,
      e,
    ].whereType<AsyncError>().any(isOffline),
    _ => false,
  },
  _ => false,
};

class StudentProblem extends StatelessWidget {
  const StudentProblem(this.error, {super.key, required this.retry});
  final Object error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final offline = isOffline(error);
    return Center(
      child: SingleChildScrollView(
        child: ErrorState(
          title: offline ? 'Sin conexión' : 'Algo salió mal',
          message: offline
              ? 'Comprueba tu conexión e inténtalo de nuevo.'
              : 'Vuelve a intentarlo en un momento.',
          icon: offline ? LucideIcons.wifiOff : LucideIcons.circleAlert,
          onRetry: retry,
        ),
      ),
    );
  }
}

class StudentSkeleton extends StatelessWidget {
  const StudentSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Cargando',
    liveRegion: true,
    child: const Padding(
      padding: EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SkeletonBox(
              width: double.infinity,
              height: double.infinity,
              radius: 28,
            ),
          ),
          SizedBox(height: 16),
          SkeletonBox(width: 180, height: 20),
          SizedBox(height: 12),
          SkeletonBox(width: double.infinity, height: 48),
        ],
      ),
    ),
  );
}

/// Los fallos de telemetría no deben revertir una acción completada.
Future<void> trackStudentEvent(Future<void> Function() action) async {
  try {
    await action();
  } catch (_) {
    // La operación de negocio ya terminó.
  }
}
