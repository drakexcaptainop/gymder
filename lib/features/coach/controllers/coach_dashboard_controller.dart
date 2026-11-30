import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../application/chat/chat_use_cases.dart';
import '../../../application/coach_dashboard/coach_dashboard_use_cases.dart';
import '../../../application/coach_profile/coach_profile_use_cases.dart';
import '../../../application/contact/contact_use_cases.dart';
import '../../../application/moderation/moderation_use_cases.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../domain/models/coach_dashboard.dart';
import '../../../domain/models/coach_profile.dart';
import '../../../domain/models/contact_request.dart';
import '../../../domain/services/analytics_service.dart';
import '../../../domain/services/moderation_service.dart';

/// Controlador del Panel del coach (§8.1).
class CoachDashboardController extends ChangeNotifier {
  String _coachId;
  final String? coachProfileId;
  final String? _displayName;
  final EnsureCoachProfile? _ensureCoachProfile;
  final GetCoachProfile _getCoachProfile;
  final SetCoachVisibility _setCoachVisibility;
  final SetCoachPaused _setCoachPaused;
  final GetCoachDashboardMetrics _getMetrics;
  final GetInterestedStudents _getInterestedStudents;
  final ResolveContactRequest _resolveContactRequest;
  final FindConversationBetween _findConversation;
  final ReportContent? _reportContent;
  final BlockUser? _blockUser;
  final AnalyticsService _analytics;
  final AppPreferences? _preferences;
  StreamSubscription<String>? _profileChangeSub;

  CoachDashboardController({
    String? coachId,
    this.coachProfileId,
    String? displayName,
    EnsureCoachProfile? ensureCoachProfile,
    required GetCoachProfile getCoachProfile,
    required SetCoachVisibility setCoachVisibility,
    required SetCoachPaused setCoachPaused,
    required GetCoachDashboardMetrics getMetrics,
    required GetInterestedStudents getInterestedStudents,
    required ResolveContactRequest resolveContactRequest,
    required FindConversationBetween findConversation,
    ReportContent? reportContent,
    BlockUser? blockUser,
    required AnalyticsService analytics,
    AppPreferences? preferences,
    Stream<String>? onProfileChanged,
  }) : _coachId = coachId ?? '',
       _displayName = displayName,
       _ensureCoachProfile = ensureCoachProfile,
       _getCoachProfile = getCoachProfile,
       _setCoachVisibility = setCoachVisibility,
       _setCoachPaused = setCoachPaused,
       _getMetrics = getMetrics,
       _getInterestedStudents = getInterestedStudents,
       _resolveContactRequest = resolveContactRequest,
       _findConversation = findConversation,
       _reportContent = reportContent,
       _blockUser = blockUser,
       _analytics = analytics,
       _preferences = preferences {
    if (onProfileChanged != null) {
      _profileChangeSub = onProfileChanged.listen(
        (changedCoachId) {
          if (!_disposed &&
              !_isTogglingVisibility &&
              _coachId.isNotEmpty &&
              changedCoachId == _coachId) {
            unawaited(_refreshProfileSilently());
          }
        },
        onError: (Object error, StackTrace stack) {
          if (_disposed) return;
          _errorMessage =
              'No pudimos actualizar el perfil. Intenta nuevamente.';
          _safeNotify();
        },
      );
    }
  }

  String get coachId => _coachId;
  String? get effectiveProfileId => _profile?.profileId ?? coachProfileId;

  DashboardRange _range = DashboardRange.days7;
  CoachProfile? _profile;
  CoachDashboardMetrics? _metrics;
  List<InterestedStudent> _recentInterested = const [];
  bool _isLoading = true;
  bool _isLoadingMetrics = false;
  bool _isTogglingVisibility = false;
  int? _pendingDraftStep;
  String? _errorMessage;
  String? _metricsError;
  int _loadGeneration = 0;
  int _metricsGeneration = 0;
  bool _disposed = false;

  DashboardRange get range => _range;
  CoachProfile? get profile => _profile;
  CoachProfileCompletion? get completion => _profile?.computeCompletion();
  CoachDashboardMetrics? get metrics => _metrics;
  List<InterestedStudent> get recentInterested => _recentInterested;
  bool get isLoading => _isLoading;
  bool get isLoadingMetrics => _isLoadingMetrics;
  bool get isTogglingVisibility => _isTogglingVisibility;
  bool get hasPendingOnboardingDraft => _pendingDraftStep != null;
  int? get pendingDraftStep => _pendingDraftStep;
  String? get errorMessage => _errorMessage;
  String? get metricsError => _metricsError;

  String get firstName {
    final full = _profile?.publicName.trim() ?? '';
    if (full.isEmpty) return 'Coach';
    return full.split(RegExp(r'\s+')).first;
  }

  Future<String> _resolveCoachId() async {
    if (_coachId.isNotEmpty) return _coachId;
    if (coachProfileId != null && _ensureCoachProfile != null) {
      _coachId = await _ensureCoachProfile(
        profileId: coachProfileId!,
        displayName: _displayName ?? 'Coach',
      );
    }
    return _coachId;
  }

  Future<void> load() async {
    final loadGen = ++_loadGeneration;
    final metricsGen = ++_metricsGeneration;
    final requestedRange = _range;
    _isLoading = true;
    _errorMessage = null;
    _metricsError = null;
    _safeNotify();
    try {
      final resolvedCoachId = await _resolveCoachId();
      if (_disposed || loadGen != _loadGeneration) return;
      final results = await Future.wait([
        _getCoachProfile(resolvedCoachId),
        _getMetrics(coachId: resolvedCoachId, range: requestedRange),
        _getInterestedStudents(coachId: resolvedCoachId),
      ]);
      if (_disposed || loadGen != _loadGeneration) return;
      _profile = results[0] as CoachProfile?;
      if (metricsGen == _metricsGeneration) {
        _metrics = results[1] as CoachDashboardMetrics;
        _metricsError = null;
      }
      final allInterested = List<InterestedStudent>.of(
        results[2] as List<InterestedStudent>,
      )..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _recentInterested = allInterested.take(3).toList(growable: false);
      _pendingDraftStep = await _readPendingDraftStep();
    } catch (_) {
      if (_disposed || loadGen != _loadGeneration) return;
      _errorMessage = 'No pudimos cargar tu panel. Intenta nuevamente.';
    } finally {
      if (!_disposed && loadGen == _loadGeneration) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  Future<void> setRange(DashboardRange nextRange) async {
    if (_range == nextRange && _metricsError == null) return;
    _range = nextRange;
    await _loadMetricsForCurrentRange();
  }

  Future<void> retryMetrics() => _loadMetricsForCurrentRange();

  Future<void> _loadMetricsForCurrentRange() async {
    final metricsGen = ++_metricsGeneration;
    final requestedRange = _range;
    _isLoadingMetrics = true;
    _metricsError = null;
    _safeNotify();
    try {
      final resolvedCoachId = await _resolveCoachId();
      if (_disposed || metricsGen != _metricsGeneration) return;
      final nextMetrics = await _getMetrics(
        coachId: resolvedCoachId,
        range: requestedRange,
      );
      if (_disposed || metricsGen != _metricsGeneration) return;
      _metrics = nextMetrics;
      _metricsError = null;
    } catch (_) {
      if (_disposed || metricsGen != _metricsGeneration) return;
      _metricsError = 'No pudimos actualizar las métricas. Intenta nuevamente.';
    } finally {
      if (!_disposed && metricsGen == _metricsGeneration) {
        _isLoadingMetrics = false;
        _safeNotify();
      }
    }
  }

  Future<bool> toggleVisibility(bool visible) async {
    if (_isTogglingVisibility) return false;
    _isTogglingVisibility = true;
    _safeNotify();
    try {
      var updated = await _setCoachVisibility(
        coachId: coachId,
        visible: visible,
      );
      if (visible && updated.isPaused) {
        updated = await _setCoachPaused(coachId: coachId, isPaused: false);
      }
      _profile = updated;
      return true;
    } catch (_) {
      return false;
    } finally {
      _isTogglingVisibility = false;
      _safeNotify();
    }
  }

  Future<String?> acceptStudent(InterestedStudent student) async {
    final resolved = await _resolveContactRequest(
      requestId: student.requestId,
      coachId: coachId,
      status: ContactRequestStatus.accepted,
    );
    _recentInterested = _recentInterested
        .where((s) => s.requestId != student.requestId)
        .toList(growable: false);
    _safeNotify();

    var convId = resolved.conversationId;
    if (convId == null) {
      try {
        final conv = await _findConversation(
          studentId: student.studentId,
          coachId: coachId,
        );
        convId = conv?.id;
      } catch (_) {}
    }
    try {
      await _analytics.track(
        name: AnalyticsEventName.matchCreated,
        userId: effectiveProfileId,
        properties: {'coachId': coachId, 'studentId': student.studentId},
      );
    } catch (_) {}
    try {
      await load();
    } catch (_) {}
    return convId;
  }

  Future<void> declineStudent(InterestedStudent student) async {
    await _resolveContactRequest(
      requestId: student.requestId,
      coachId: coachId,
      status: ContactRequestStatus.declined,
    );
    _recentInterested = _recentInterested
        .where((s) => s.requestId != student.requestId)
        .toList(growable: false);
    _safeNotify();
    try {
      await load();
    } catch (_) {}
  }

  Future<void> reportStudent({
    required InterestedStudent student,
    required ReportReason reason,
    String? details,
  }) async {
    final reporterId = effectiveProfileId;
    if (reporterId == null || _reportContent == null) {
      throw StateError('No se puede reportar sin identidad de sesión.');
    }
    await _reportContent(
      reporterId: reporterId,
      targetId: student.studentId,
      targetType: ReportTargetType.studentProfile,
      reason: reason,
      details: details,
    );
  }

  Future<void> blockStudent(InterestedStudent student) async {
    final blockerId = effectiveProfileId;
    if (blockerId == null || _blockUser == null) {
      throw StateError('No se puede bloquear sin identidad de sesión.');
    }
    await _blockUser(blockerId: blockerId, blockedUserId: student.studentId);
    _recentInterested = _recentInterested
        .where((s) => s.studentId != student.studentId)
        .toList(growable: false);
    _safeNotify();
    try {
      await load();
    } catch (_) {}
  }

  Future<int?> _readPendingDraftStep() async {
    final prefs = _preferences;
    final pid = effectiveProfileId;
    if (prefs == null || pid == null || pid.isEmpty) return null;
    try {
      final raw = await prefs.getString(PrefKeys.coachOnboardingDraftFor(pid));
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return ((decoded['step'] as num?)?.toInt() ?? 1).clamp(1, 5);
    } catch (_) {
      return null;
    }
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _refreshProfileSilently() async {
    try {
      final latest = await _getCoachProfile(_coachId);
      if (_disposed || latest == null) return;
      _profile = latest;
      _safeNotify();
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_profileChangeSub?.cancel());
    super.dispose();
  }
}
