import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../../core/dependencies.dart';
import '../../../domain/models/ad.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/swipe.dart';
import '../../../domain/services/ad_feed_inserter.dart';
import '../../../domain/services/analytics_service.dart';
import '../../../domain/services/consent_service.dart';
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
    this.tracking,
    bool visible = true,
    DiscoveryFeedLoader? loadFeed,
  }) : _loadFeed = loadFeed,
       _active = visible;

  final AppDependencies dependencies;
  final String studentId;
  final String sessionId;
  final bool adFree;
  final TrackingTransparencyService? tracking;
  final DiscoveryFeedLoader? _loadFeed;
  List<FeedItem<RankedCoach>> _feed = [];
  int _index = 0;
  final Set<String> _countedSwipes = {};
  final Set<int> _dismissedSlots = {};
  Stopwatch? _adTime;
  Timer? _skipTimer;
  bool _adUnlocked = false;
  bool _active;
  bool _disposed = false;
  bool _reloadRequested = false;
  bool _animatingDecision = false;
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

  static const skipDelay = Duration(seconds: 3);

  bool get canSkipAd => _adUnlocked && currentAd != null;

  Duration get adViewed {
    final elapsed = _adTime?.elapsed ?? Duration.zero;
    return _adUnlocked && elapsed < skipDelay ? skipDelay : elapsed;
  }

  Future<void> load() async {
    if (busy || _animatingDecision) {
      _reloadRequested = true;
      return;
    }
    final revision = ++_loadRevision;
    loading = true;
    error = null;
    actionError = null;
    retryAction = null;
    _pauseAd();
    _notify();
    try {
      final swipes = await dependencies.getSessionSwipes(
        studentId: studentId,
        sessionId: sessionId,
      );
      if (_disposed || revision != _loadRevision) return;
      _countedSwipes.addAll(swipes.map((swipe) => swipe.id));
      final results = await (
        (_loadFeed ?? _buildFeed)(
          studentId: studentId,
          sessionId: sessionId,
          filter: filter,
          previouslySeenCoaches: _countedSwipes.length,
        ),
        dependencies.getSwipeLimits(studentId: studentId, sessionId: sessionId),
      ).wait;
      if (_disposed || revision != _loadRevision) return;
      final pendingAd = currentAd;
      final reloadedAd = results.$1
          .whereType<AdFeedItem<RankedCoach>>()
          .where((ad) => ad.feedPosition == pendingAd?.feedPosition)
          .firstOrNull;
      final keepPending =
          pendingAd != null &&
          (_loadFeed != null || reloadedAd?.ad.id == pendingAd.ad.id);
      if (!keepPending) {
        _adTime = null;
        _adUnlocked = false;
      }
      limits = results.$2;
      _feed = [
        if (keepPending) pendingAd,
        for (final item in results.$1)
          if (item is! AdFeedItem<RankedCoach> ||
              (!_dismissedSlots.contains(item.feedPosition) &&
                  (!keepPending || item.feedPosition > pendingAd.feedPosition)))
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
    final coaches = await dependencies.getDiscoveryFeed(
      studentId: studentId,
      sessionId: sessionId,
      filter: _effectiveFilter(draft, profile?.modality, profile?.radiusKm),
    );
    return coaches.length;
  }

  DiscoveryFilter _effectiveFilter(
    DiscoveryFilter filter,
    CoachModality? modality,
    int? radiusKm,
  ) {
    final useRadius =
        filter.maxDistanceKm == null &&
        radiusKm != null &&
        modality != CoachModality.online &&
        filter.modality != CoachModality.online;
    return !useRadius
        ? filter
        : DiscoveryFilter(
            modality: filter.modality,
            maxDistanceKm: radiusKm.toDouble().clamp(1.0, 100.0),
            specialties: filter.specialties,
            minPrice: filter.minPrice,
            maxPrice: filter.maxPrice,
            minRating: filter.minRating,
            gender: filter.gender,
            language: filter.language,
          );
  }

  Future<List<FeedItem<RankedCoach>>> _buildFeed({
    required String studentId,
    required String sessionId,
    DiscoveryFilter filter = const DiscoveryFilter(),
    int previouslySeenCoaches = 0,
  }) async {
    final profile = await dependencies.getStudentProfile(studentId);
    preferredRadiusKm =
        profile == null || profile.modality == CoachModality.online
        ? null
        : profile.radiusKm.toDouble().clamp(1.0, 100.0);
    return dependencies.getDiscoveryFeed.withAds(
      studentId: studentId,
      sessionId: sessionId,
      filter: _effectiveFilter(filter, profile?.modality, profile?.radiusKm),
      previouslySeenCoaches: previouslySeenCoaches,
      adFree: adFree,
      includeDueAd: true,
      loadAds: () async {
        final personalized = await _canUsePersonalizedAds();
        return dependencies.getActiveAds(
          authorizedProfileId: personalized ? studentId : null,
        );
      },
    );
  }

  Future<bool> _canUsePersonalizedAds() async {
    final consentService = dependencies.consentService;
    try {
      final consent = await consentService.getConsent(studentId);
      if (consent.personalizedAdsAccepted && tracking != null) {
        final status = await tracking!.authorizationStatus();
        if (status != consent.trackingStatus) {
          await consentService.updateConsent(
            userId: studentId,
            trackingStatus: status,
          );
        }
      }
      return await consentService.canShowPersonalizedAds(studentId);
    } catch (_) {
      return false;
    }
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

  void setAnimatingDecision(bool value) {
    _animatingDecision = value;
    _runQueuedReload();
  }

  void _runQueuedReload() {
    if (_reloadRequested && !busy && !_animatingDecision && !_disposed) {
      _reloadRequested = false;
      unawaited(load());
    }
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
    _countedSwipes.remove(undone.id);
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
      _runQueuedReload();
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
    if (_active == visible) return;
    _active = visible;
    if (visible) {
      _beginAdIfVisible();
    } else {
      _pauseAd();
    }
  }

  void _beginAdIfVisible() {
    final item = currentAd;
    if (!_active || _disposed || loading || item == null) return;
    if (_adTime == null) {
      _adTime = Stopwatch();
      _trackAd(item, AdEventType.impression);
    }
    _adTime!.start();
    if (!_adUnlocked && _skipTimer == null) {
      _skipTimer = Timer(skipDelay - adViewed, () {
        _skipTimer = null;
        _adUnlocked = true;
        _notify();
      });
    }
  }

  void _pauseAd() {
    _adTime?.stop();
    _skipTimer?.cancel();
    _skipTimer = null;
  }

  void clickAd() {
    if (currentAd case final item?) _trackAd(item, AdEventType.click);
  }

  void dismissAd({bool gesture = false}) {
    final item = currentAd;
    if (item == null || loading || _disposed || (!gesture && !canSkipAd)) {
      return;
    }
    _pauseAd();
    _trackAd(item, AdEventType.skipped);
    _adTime = null;
    _adUnlocked = false;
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
        await Future.wait([
          dependencies.trackAdEvent(
            adId: item.ad.id,
            type: type,
            profileId: profileId,
            viewedSeconds: viewed,
            feedPosition: item.feedPosition,
          ),
          dependencies.analyticsService.track(
            name: switch (type) {
              AdEventType.impression => AnalyticsEventName.adImpression,
              AdEventType.click => AnalyticsEventName.adClick,
              AdEventType.skipped => AnalyticsEventName.adSkipped,
            },
            userId: profileId,
            properties: {
              'adId': item.ad.id,
              'viewedSeconds': viewed,
              'feedPosition': item.feedPosition,
            },
          ),
        ]);
      }),
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _pauseAd();
    _disposed = true;
    super.dispose();
  }
}
