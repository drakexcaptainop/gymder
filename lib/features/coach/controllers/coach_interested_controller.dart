import 'package:flutter/foundation.dart';

import '../../../application/chat/chat_use_cases.dart';
import '../../../application/coach_dashboard/coach_dashboard_use_cases.dart';
import '../../../application/coach_profile/coach_profile_use_cases.dart';
import '../../../application/contact/contact_use_cases.dart';
import '../../../application/moderation/moderation_use_cases.dart';
import '../../../application/plans/plan_use_cases.dart';
import '../../../domain/models/coach_dashboard.dart';
import '../../../domain/models/contact_request.dart';
import '../../../domain/models/plan.dart';
import '../../../domain/services/analytics_service.dart';
import '../../../domain/services/moderation_service.dart';

/// Controlador de la bandeja de Favoritos recibidos del coach (§8.2).
class CoachInterestedController extends ChangeNotifier {
  String _coachId;
  final String coachProfileId;
  final String? _displayName;
  final EnsureCoachProfile? _ensureCoachProfile;
  final GetInterestedStudents _getInterestedStudents;
  final GetAllCoachPlans _getAllCoachPlans;
  final ResolveContactRequest _resolveContactRequest;
  final FindConversationBetween _findConversation;
  final ReportContent _reportContent;
  final BlockUser _blockUser;
  final AnalyticsService _analytics;

  CoachInterestedController({
    String? coachId,
    required this.coachProfileId,
    String? displayName,
    EnsureCoachProfile? ensureCoachProfile,
    required GetInterestedStudents getInterestedStudents,
    required GetAllCoachPlans getAllCoachPlans,
    required ResolveContactRequest resolveContactRequest,
    required FindConversationBetween findConversation,
    required ReportContent reportContent,
    required BlockUser blockUser,
    required AnalyticsService analytics,
  }) : _coachId = coachId ?? '',
       _displayName = displayName,
       _ensureCoachProfile = ensureCoachProfile,
       _getInterestedStudents = getInterestedStudents,
       _getAllCoachPlans = getAllCoachPlans,
       _resolveContactRequest = resolveContactRequest,
       _findConversation = findConversation,
       _reportContent = reportContent,
       _blockUser = blockUser,
       _analytics = analytics;

  String get coachId => _coachId;

  List<InterestedStudent> _students = const [];
  List<Plan> _coachPlans = const [];
  String? _selectedGoal;
  String? _selectedPlanId;
  bool _onlyWithInquiredPlan = false;
  bool _isLoading = true;
  String? _busyRequestId;
  String? _errorMessage;
  int _loadGeneration = 0;
  bool _disposed = false;

  List<InterestedStudent> get students => _students;
  List<Plan> get coachPlans => _coachPlans;
  String? get selectedGoal => _selectedGoal;
  String? get selectedPlanId => _selectedPlanId;
  bool get onlyWithInquiredPlan => _onlyWithInquiredPlan;
  bool get isLoading => _isLoading;
  String? get busyRequestId => _busyRequestId;
  String? get errorMessage => _errorMessage;
  bool get hasActiveFilters =>
      _selectedGoal != null || _selectedPlanId != null || _onlyWithInquiredPlan;

  Future<String> _resolveCoachId() async {
    if (_coachId.isNotEmpty) return _coachId;
    if (_ensureCoachProfile != null) {
      _coachId = await _ensureCoachProfile(
        profileId: coachProfileId,
        displayName: _displayName ?? 'Coach',
      );
    }
    return _coachId;
  }

  Future<void> load() async {
    final gen = ++_loadGeneration;
    final goalFilter = _selectedGoal;
    final planIdFilter = _selectedPlanId;
    final onlyWithPlan = _onlyWithInquiredPlan;
    _isLoading = true;
    _errorMessage = null;
    _safeNotify();
    try {
      final resolvedCoachId = await _resolveCoachId();
      if (_disposed || gen != _loadGeneration) return;
      final results = await Future.wait([
        _getInterestedStudents(
          coachId: resolvedCoachId,
          goalFilter: goalFilter,
          planIdFilter: planIdFilter,
        ),
        _getAllCoachPlans(resolvedCoachId),
      ]);
      if (_disposed || gen != _loadGeneration) return;
      var list = results[0] as List<InterestedStudent>;
      if (onlyWithPlan && planIdFilter == null) {
        list = list.where((s) => s.inquiredPlanId != null).toList();
      }
      _students = list;
      _coachPlans = results[1] as List<Plan>;
    } catch (_) {
      if (_disposed || gen != _loadGeneration) return;
      _errorMessage =
          'No pudimos cargar los favoritos recibidos. Intenta nuevamente.';
    } finally {
      if (!_disposed && gen == _loadGeneration) {
        _isLoading = false;
        _safeNotify();
      }
    }
  }

  Future<void> setGoalFilter(String? goal) async {
    if (_selectedGoal == goal) return;
    _selectedGoal = goal;
    await load();
  }

  Future<void> setPlanFilter({
    String? planId,
    bool onlyWithPlan = false,
  }) async {
    _selectedPlanId = planId;
    _onlyWithInquiredPlan = onlyWithPlan;
    await load();
  }

  Future<void> clearFilters() async {
    if (!hasActiveFilters) return;
    _selectedGoal = null;
    _selectedPlanId = null;
    _onlyWithInquiredPlan = false;
    await load();
  }

  /// Acepta al estudiante (crea match y devuelve el ID de conversación).
  /// Los efectos posteriores (analítica o búsqueda de respaldo) nunca
  /// convierten un match ya confirmado en un error.
  Future<String?> accept(InterestedStudent student) async {
    if (_busyRequestId != null) return null;
    _busyRequestId = student.requestId;
    _safeNotify();
    try {
      final resolved = await _resolveContactRequest(
        requestId: student.requestId,
        coachId: coachId,
        status: ContactRequestStatus.accepted,
      );
      _students = _students
          .where((s) => s.requestId != student.requestId)
          .toList(growable: false);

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
          userId: coachProfileId,
          properties: {'coachId': coachId, 'studentId': student.studentId},
        );
      } catch (_) {}
      return convId;
    } finally {
      _busyRequestId = null;
      _safeNotify();
    }
  }

  /// Oculta al estudiante ("Ahora no").
  Future<void> decline(InterestedStudent student) async {
    if (_busyRequestId != null) return;
    _busyRequestId = student.requestId;
    _safeNotify();
    try {
      await _resolveContactRequest(
        requestId: student.requestId,
        coachId: coachId,
        status: ContactRequestStatus.declined,
      );
      _students = _students
          .where((s) => s.requestId != student.requestId)
          .toList(growable: false);
    } finally {
      _busyRequestId = null;
      _safeNotify();
    }
  }

  Future<void> reportStudent({
    required InterestedStudent student,
    required ReportReason reason,
    String? details,
  }) {
    return _reportContent(
      reporterId: coachProfileId,
      targetId: student.studentId,
      targetType: ReportTargetType.studentProfile,
      reason: reason,
      details: details,
    );
  }

  Future<void> blockStudent(InterestedStudent student) async {
    await _blockUser(
      blockerId: coachProfileId,
      blockedUserId: student.studentId,
    );
    _students = _students
        .where((s) => s.studentId != student.studentId)
        .toList(growable: false);
    _safeNotify();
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
