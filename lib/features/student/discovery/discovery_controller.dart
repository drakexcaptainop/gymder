import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../../core/dependencies.dart';
import '../../../domain/models/ad.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/student_profile.dart';
import '../../../domain/models/swipe.dart';
import '../../../domain/services/ad_feed_inserter.dart';
import '../student_support.dart';

typedef DiscoveryFeedLoader =
    Future<List<FeedItem<RankedCoach>>> Function({
      required String studentId,
      required String sessionId,
      DiscoveryFilter filter,
      int previouslySeenCoaches,
    });

SwipeType? swipeDecision(Offset drag, double width) {
  if (width <= 0) return null;
  final threshold = width * .35;
  if (drag.dx.abs() >= drag.dy.abs() && drag.dx.abs() >= threshold) {
    return drag.dx > 0 ? SwipeType.like : SwipeType.pass;
  }
  return -drag.dy >= threshold ? SwipeType.superInterest : null;
}

bool dismissAdGesture(Offset drag, double width) =>
    width > 0 && (drag.dx.abs() >= width * .35 || drag.dy.abs() >= width * .35);

class DiscoveryController extends ChangeNotifier {
  DiscoveryController({
    required this.dependencies,
    required this.studentId,
    required this.sessionId,
    this.adFree = false,
    DiscoveryFeedLoader? loadFeed,
  }) : _loadFeed = loadFeed;

  final AppDependencies dependencies;
  final String studentId;
  final String sessionId;
  final bool adFree;
  final DiscoveryFeedLoader? _loadFeed;
  List<FeedItem<RankedCoach>> _feed = [];
  int _index = 0;
  int _seenCoaches = 0;
  final Set<String> _countedSwipes = {};
  final Set<int> _dismissedSlots = {};
  Stopwatch? _adTime;
  bool _active = true;
  bool _disposed = false;
  bool _reloadRequested = false;
  int _loadRevision = 0;
  bool loading = true;
  bool busy = false;
  Object? error;
  Object? actionError;
  Future<void> Function()? retryAction;
  DiscoveryFilter filter = const DiscoveryFilter();
  double? preferredRadiusKm;
  SwipeLimits limits = const SwipeLimits(
    superInterestsUsedToday: 0,
    undosUsedInSession: 0,
    hasUndoableSwipe: false,
  );

  FeedItem<RankedCoach>? get current => itemAt(0);
  FeedItem<RankedCoach>? get next => itemAt(1);

  FeedItem<RankedCoach>? itemAt(int offset) {
    final index = _index + offset;
    return index < _feed.length ? _feed[index] : null;
  }

  Iterable<FeedItem<RankedCoach>> get upcoming => _feed.skip(_index + 1);

  AdFeedItem<RankedCoach>? get currentAd => switch (current) {
    final AdFeedItem<RankedCoach> ad => ad,
    _ => null,
  };

  String? get superUnavailable =>
      limits.canSuperInterest ? null : 'Ya usaste tu Super interés de hoy.';
  String? get undoUnavailable => limits.undosRemainingInSession == 0
      ? 'Ya usaste Deshacer en esta sesión.'
      : !limits.hasUndoableSwipe
      ? 'Todavía no hay un deslizamiento para deshacer.'
      : null;

  Duration get adViewed => _adTime?.elapsed ?? Duration.zero;

  Future<void> load() async {
    if (busy) {
      _reloadRequested = true;
      return;
    }
    final revision = ++_loadRevision;
    loading = true;
    error = null;
    actionError = null;
    retryAction = null;
    _adTime?.stop();
    _notify();
    try {
      final results = await (
        (_loadFeed ?? _buildFeed)(
          studentId: studentId,
          sessionId: sessionId,
          filter: filter,
          previouslySeenCoaches: _seenCoaches,
        ),
        dependencies.getSwipeLimits(studentId: studentId, sessionId: sessionId),
      ).wait;
      if (_disposed || revision != _loadRevision) return;
      final pendingAd = currentAd;
      limits = results.$2;
      _feed = [
        ?pendingAd,
        for (final item in results.$1)
          if (item is! AdFeedItem<RankedCoach> ||
              !_dismissedSlots.contains(item.feedPosition))
            item,
      ];
      _index = 0;
    } catch (failure) {
      if (revision == _loadRevision) error = failure;
    } finally {
      if (revision == _loadRevision) {
        loading = false;
        _notify();
        _beginAdIfVisible();
      }
    }
  }

  Future<int> count(DiscoveryFilter draft) async {
    final profile = await dependencies.getStudentProfile(studentId);
    final coaches = await _eligible(draft, profile);
    return coaches.length;
  }

  Future<List<RankedCoach>> _eligible(
    DiscoveryFilter filter,
    StudentProfile? profile,
  ) async {
    final useRadius =
        filter.maxDistanceKm == null &&
        profile != null &&
        profile.modality != CoachModality.online &&
        filter.modality != CoachModality.online;
    final effective = !useRadius
        ? filter
        : DiscoveryFilter(
            modality: filter.modality,
            maxDistanceKm: profile.radiusKm.toDouble().clamp(1.0, 100.0),
            specialties: filter.specialties,
            minPrice: filter.minPrice,
            maxPrice: filter.maxPrice,
            minRating: filter.minRating,
            gender: filter.gender,
            language: filter.language,
          );
    final results = await (
      dependencies.getDiscoveryFeed(
        studentId: studentId,
        sessionId: sessionId,
        filter: effective,
      ),
      dependencies.getPassedCoaches(studentId),
    ).wait;
    final passed = results.$2.map((coach) => coach.id).toSet();
    return results.$1
        .where((entry) => !passed.contains(entry.coach.id))
        .toList();
  }

  Future<List<FeedItem<RankedCoach>>> _buildFeed({
    required String studentId,
    required String sessionId,
    DiscoveryFilter filter = const DiscoveryFilter(),
    int previouslySeenCoaches = 0,
  }) async {
    final data = await (
      dependencies.getActiveAds(),
      dependencies.getStudentProfile(studentId),
    ).wait;
    final profile = data.$2;
    preferredRadiusKm =
        profile == null || profile.modality == CoachModality.online
        ? null
        : profile.radiusKm.toDouble().clamp(1.0, 100.0);
    return dependencies.adFeedInserter.buildFeed(
      coaches: await _eligible(filter, profile),
      activeAds: data.$1,
      previouslySeenCoaches: previouslySeenCoaches,
      adFree: adFree || profile?.adFree == true,
    );
  }

  Future<void> applyFilter(DiscoveryFilter draft) {
    filter = draft;
    return load();
  }

  Future<void> widenDistance() => applyFilter(
    DiscoveryFilter(
      modality: filter.modality,
      maxDistanceKm: 100,
      specialties: filter.specialties,
      minPrice: filter.minPrice,
      maxPrice: filter.maxPrice,
      minRating: filter.minRating,
      gender: filter.gender,
      language: filter.language,
    ),
  );

  Future<void> reviewPassed() async {
    await _perform(
      () => dependencies.resetPassedCoaches(
        studentId: studentId,
        sessionId: sessionId,
      ),
      retry: reviewPassed,
    );
    if (actionError == null) await load();
  }

  bool canSwipe(SwipeType type) =>
      !loading &&
      !busy &&
      current is CoachFeedItem<RankedCoach> &&
      (type != SwipeType.superInterest || limits.canSuperInterest);

  Future<SwipeResult?> swipe(SwipeType type) async {
    final item = current;
    if (!canSwipe(type) || item is! CoachFeedItem<RankedCoach>) return null;
    return _perform(() async {
      final result = await dependencies.recordSwipe(
        studentId: studentId,
        coachId: item.coach.coach.id,
        type: type,
        sessionId: sessionId,
      );
      _seenCoaches++;
      _countedSwipes.add(result.swipe.id);
      limits = result.limits;
      _index++;
      return result;
    });
  }

  Future<bool> undo() async {
    if (loading || busy || currentAd != null || !limits.canUndo) return false;
    final undone = await _perform(
      () => dependencies.undoLastSwipe(
        studentId: studentId,
        sessionId: sessionId,
      ),
      retry: () async {
        await undo();
      },
    );
    if (undone == null) return false;
    if (_countedSwipes.remove(undone.id)) _seenCoaches--;
    // La recarga puede devolver el coach anterior en otro orden por los filtros.
    await load();
    final position = _feed.indexWhere(
      (item) =>
          item is CoachFeedItem<RankedCoach> &&
          item.coach.coach.id == undone.coachId,
    );
    if (position > 0) {
      final first = _feed[0];
      _feed[0] = _feed[position];
      _feed[position] = first;
    }
    _notify();
    return true;
  }

  Future<T?> _perform<T>(
    Future<T> Function() action, {
    Future<void> Function()? retry,
  }) async {
    if (busy || loading || _disposed) return null;
    busy = true;
    actionError = null;
    retryAction = null;
    _notify();
    try {
      return await action();
    } catch (failure) {
      actionError = failure;
      retryAction = retry;
      return null;
    } finally {
      busy = false;
      _notify();
      _beginAdIfVisible();
      if (_reloadRequested) {
        _reloadRequested = false;
        unawaited(load());
      }
    }
  }

  void clearActionError() {
    actionError = null;
    retryAction = null;
    _notify();
  }

  void refreshLimits() async {
    try {
      final latest = await dependencies.getSwipeLimits(
        studentId: studentId,
        sessionId: sessionId,
      );
      if (!busy && !loading) {
        limits = latest;
        _notify();
      }
    } catch (_) {
      // Una carga completa volverá a consultar los límites.
    }
  }

  void setVisible(bool visible) {
    _active = visible;
    if (visible) {
      _beginAdIfVisible();
    } else {
      _adTime?.stop();
    }
  }

  void _beginAdIfVisible() {
    final item = currentAd;
    if (!_active || _disposed || loading || item == null) return;
    if (_adTime == null) {
      _adTime = Stopwatch()..start();
      _trackAd(item, AdEventType.impression);
    } else {
      _adTime!.start();
    }
  }

  void clickAd() {
    if (currentAd case final item?) _trackAd(item, AdEventType.click);
  }

  void dismissAd() {
    final item = currentAd;
    if (item == null || loading || _disposed) return;
    _adTime?.stop();
    _trackAd(item, AdEventType.skipped);
    _adTime = null;
    _dismissedSlots.add(item.feedPosition);
    _index++;
    _notify();
  }

  void _trackAd(AdFeedItem<RankedCoach> item, AdEventType type) {
    final viewed = type == AdEventType.impression ? 0 : adViewed.inSeconds;
    unawaited(
      trackStudentEvent(() async {
        String? profileId;
        try {
          final consent = await dependencies.consentService.getConsent(
            studentId,
          );
          if (consent.dataProcessingAccepted) profileId = studentId;
        } catch (_) {
          // Ante un fallo de lectura se registra una métrica anónima.
        }
        await dependencies.trackAdEvent(
          adId: item.ad.id,
          type: type,
          profileId: profileId,
          viewedSeconds: viewed,
          feedPosition: item.feedPosition,
        );
      }),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _adTime?.stop();
    _disposed = true;
    super.dispose();
  }
}
