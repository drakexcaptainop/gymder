import 'package:flutter/foundation.dart';

import '../../../application/chat/chat_use_cases.dart';
import '../../../application/coach_dashboard/coach_dashboard_use_cases.dart';
import '../../../application/coach_profile/coach_profile_use_cases.dart';
import '../../../application/contact/contact_use_cases.dart';
import '../../../domain/models/coach_dashboard.dart';
import '../../../domain/models/coach_profile.dart';
import '../../../domain/models/contact_request.dart';
import '../../../domain/services/analytics_service.dart';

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
  final AnalyticsService _analytics;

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
    required AnalyticsService analytics,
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
       _analytics = analytics;

  String get coachId => _coachId;
  String? get effectiveProfileId => _profile?.profileId ?? coachProfileId;

  DashboardRange _range = DashboardRange.days7;
  CoachProfile? _profile;
  CoachDashboardMetrics? _metrics;
  List<InterestedStudent> _recentInterested = const [];
  bool _isLoading = true;
  bool _isLoadingMetrics = false;
  bool _isTogglingVisibility = false;
  String? _errorMessage;
  bool _disposed = false;

  DashboardRange get range => _range;
  CoachProfile? get profile => _profile;
  CoachProfileCompletion? get completion => _profile?.computeCompletion();
  CoachDashboardMetrics? get metrics => _metrics;
  List<InterestedStudent> get recentInterested => _recentInterested;
  bool get isLoading => _isLoading;
  bool get isLoadingMetrics => _isLoadingMetrics;
  bool get isTogglingVisibility => _isTogglingVisibility;
  String? get errorMessage => _errorMessage;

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
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      final resolvedCoachId = await _resolveCoachId();
      final results = await Future.wait([
        _getCoachProfile(resolvedCoachId),
        _getMetrics(coachId: resolvedCoachId, range: _range),
        _getInterestedStudents(coachId: resolvedCoachId),
      ]);
      _profile = results[0] as CoachProfile?;
      _metrics = results[1] as CoachDashboardMetrics;
      final allInterested = results[2] as List<InterestedStudent>;
      _recentInterested = allInterested.take(3).toList(growable: false);
    } catch (_) {
      _errorMessage = 'No pudimos cargar tu panel. Intenta nuevamente.';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  Future<void> setRange(DashboardRange nextRange) async {
    if (_range == nextRange) return;
    _range = nextRange;
    _isLoadingMetrics = true;
    _safeNotify();
    try {
      _metrics = await _getMetrics(coachId: coachId, range: _range);
    } catch (_) {
      _errorMessage = 'No pudimos actualizar las métricas.';
    } finally {
      _isLoadingMetrics = false;
      _safeNotify();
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
    await _resolveContactRequest(
      requestId: student.requestId,
      coachId: coachId,
      status: ContactRequestStatus.accepted,
    );
    await _analytics.track(
      name: AnalyticsEventName.matchCreated,
      userId: _profile?.profileId,
      properties: {'coachId': coachId, 'studentId': student.studentId},
    );
    final conv = await _findConversation(
      studentId: student.studentId,
      coachId: coachId,
    );
    await load();
    return conv?.id;
  }

  Future<void> declineStudent(InterestedStudent student) async {
    await _resolveContactRequest(
      requestId: student.requestId,
      coachId: coachId,
      status: ContactRequestStatus.declined,
    );
    await load();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
