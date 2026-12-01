import '../../domain/models/ad.dart';
import '../../domain/models/app_notification.dart';
import '../../domain/models/chat_message.dart';
import '../../domain/models/coach.dart';
import '../../domain/models/coach_dashboard.dart';
import '../../domain/models/coach_profile.dart';
import '../../domain/models/contact_request.dart';
import '../../domain/models/conversation.dart';
import '../../domain/models/plan.dart';
import '../../domain/models/quick_reply_template.dart';
import '../../domain/models/review.dart';
import '../../domain/models/student_profile.dart';
import '../../domain/models/swipe.dart';
import '../../domain/auth/app_user.dart';
import '../../domain/services/analytics_service.dart';
import '../../domain/services/consent_service.dart';
import '../../domain/services/moderation_service.dart';

import 'aws_api_client.dart';

typedef AwsDecoder<T> = T Function(Object?);

AwsJson awsObject(Object? value) {
  if (value is AwsJson) return value;
  throw const FormatException('Se esperaba un objeto JSON.');
}

List<T> awsList<T>(Object? value, AwsDecoder<T> decode) {
  if (value is! List) {
    throw const FormatException('Se esperaba una lista JSON.');
  }
  return value.map(decode).toList();
}

T? awsNullable<T>(Object? value, AwsDecoder<T> decode) =>
    value == null ? null : decode(value);

String awsString(Object? value) => value as String;
int awsInt(Object? value) => (value as num).toInt();
bool awsBool(Object? value) => value as bool;
double _double(Object? value) => (value as num).toDouble();
DateTime _date(Object? value) => DateTime.parse(value as String).toUtc();

SwipeType _swipeType(Object? value) {
  final name = value as String;
  if (name == 'favorite') {
    return SwipeType.values.firstWhere(
      (type) => type.name == 'favorite' || type.name == 'like',
    );
  }
  return SwipeType.values.byName(name);
}

Ad decodeAd(Object? value) {
  final json = awsObject(value);
  return Ad(
    id: json['id'] as String,
    advertiserName: json['advertiserName'] as String,
    title: json['title'] as String,
    body: json['body'] as String?,
    ctaLabel: awsNullable(json['ctaLabel'], awsString) ?? 'Conocer más',
    imageUrl: json['imageUrl'] as String?,
    mediaType:
        awsNullable(
          json['mediaType'],
          (raw) => AdMediaType.values.byName(raw as String),
        ) ??
        AdMediaType.image,
    videoDurationSeconds: awsNullable(json['videoDurationSeconds'], awsInt),
    destinationUrl: json['destinationUrl'] as String,
    isActive: awsNullable(json['isActive'], awsBool) ?? true,
    isHouseAd: awsNullable(json['isHouseAd'], awsBool) ?? false,
    startsAt: awsNullable(json['startsAt'], _date),
    endsAt: awsNullable(json['endsAt'], _date),
  );
}

AppNotification decodeAppNotification(Object? value) {
  final json = awsObject(value);
  return AppNotification(
    id: json['id'] as String,
    recipientId: json['recipientId'] as String,
    type: NotificationType.values.byName(json['type'] as String),
    contactRequestId: json['contactRequestId'] as String?,
    reviewId: json['reviewId'] as String?,
    createdAt: _date(json['createdAt']),
    readAt: awsNullable(json['readAt'], _date),
  );
}

ChatMessage decodeChatMessage(Object? value) {
  final json = awsObject(value);
  return ChatMessage(
    id: json['id'] as String,
    conversationId: json['conversationId'] as String,
    senderId: json['senderId'] as String,
    text: json['text'] as String,
    imageUrl: json['imageUrl'] as String?,
    sentAt: _date(json['sentAt']),
    readAt: awsNullable(json['readAt'], _date),
  );
}

CoachCertification decodeCoachCertification(Object? value) {
  final json = awsObject(value);
  return CoachCertification(
    name: json['name'] as String,
    institution: json['institution'] as String,
    year: awsInt(json['year']),
  );
}

Coach decodeCoach(Object? value) {
  final json = awsObject(value);
  return Coach(
    id: json['id'] as String,
    profileId: json['profileId'] as String,
    name: json['name'] as String,
    specialty: json['specialty'] as String?,
    specialties: awsList(json['specialties'] ?? const [], awsString),
    bio: json['bio'] as String?,
    experienceYears: awsNullable(json['experienceYears'], awsInt) ?? 0,
    certifications: awsList(
      json['certifications'] ?? const [],
      decodeCoachCertification,
    ),
    languages: awsList(json['languages'] ?? const ['Español'], awsString),
    city: json['city'] as String?,
    zone: json['zone'] as String?,
    schedule: json['schedule'] as String?,
    modality: awsNullable(
      json['modality'],
      (raw) => CoachModality.values.byName(raw as String),
    ),
    distanceKm: awsNullable(json['distanceKm'], _double),
    startingPrice: awsNullable(json['startingPrice'], _double),
    currencyCode: json['currencyCode'] as String?,
    trialClassAvailable:
        awsNullable(json['trialClassAvailable'], awsBool) ?? false,
    trialClassPrice: awsNullable(json['trialClassPrice'], _double),
    isVerified: awsNullable(json['isVerified'], awsBool) ?? false,
    verificationStatus:
        awsNullable(
          json['verificationStatus'],
          (raw) => VerificationStatus.values.byName(raw as String),
        ) ??
        VerificationStatus.notSubmitted,
    isAvailable: awsNullable(json['isAvailable'], awsBool) ?? true,
    isPaused: awsNullable(json['isPaused'], awsBool) ?? false,
    openMessages: awsNullable(json['openMessages'], awsBool) ?? false,
    photos: awsList(json['photos'] ?? const [], awsString),
    shortVideoUrl: json['shortVideoUrl'] as String?,
    rating: awsNullable(json['rating'], _double) ?? 0,
    reviewsCount: awsNullable(json['reviewsCount'], awsInt) ?? 0,
    recentActivityScore:
        awsNullable(json['recentActivityScore'], _double) ?? 1.0,
    gender: json['gender'] as String?,
  );
}

MetricWithDelta decodeMetricWithDelta(Object? value) {
  final json = awsObject(value);
  return MetricWithDelta(
    currentValue: awsInt(json['currentValue']),
    previousValue: awsInt(json['previousValue']),
  );
}

DailyInterestPoint decodeDailyInterestPoint(Object? value) {
  final json = awsObject(value);
  return DailyInterestPoint(
    date: _date(json['date']),
    count: awsInt(json['count']),
  );
}

CoachDashboardMetrics decodeCoachDashboardMetrics(
  Object? value,
  DashboardRange requestedRange,
) {
  final json = awsObject(value);
  return CoachDashboardMetrics(
    range:
        awsNullable(
          json['range'],
          (raw) => DashboardRange.values.byName(raw as String),
        ) ??
        requestedRange,
    profileViews: decodeMetricWithDelta(json['profileViews']),
    interestsReceived: decodeMetricWithDelta(json['favoritesReceived']),
    matches: decodeMetricWithDelta(json['matches']),
    planInquiries: decodeMetricWithDelta(json['planInquiries']),
    dailyInterest: awsList(json['dailyFavorites'], decodeDailyInterestPoint),
  );
}

CoachProfileCompletion decodeCoachProfileCompletion(Object? value) {
  final json = awsObject(value);
  return CoachProfileCompletion(
    percentage: awsInt(json['percentage']),
    pendingItems: awsList(json['pendingItems'], awsString),
    isEligibleForFeed: json['isEligibleForFeed'] as bool,
  );
}

CoachProfile decodeCoachProfile(Object? value) {
  final json = awsObject(value);
  return CoachProfile(
    coachId: json['coachId'] as String,
    profileId: json['profileId'] as String,
    publicName: json['publicName'] as String,
    avatarUrl: json['avatarUrl'] as String?,
    bio: json['bio'] as String?,
    experienceYears: awsNullable(json['experienceYears'], awsInt) ?? 0,
    specialties: awsList(json['specialties'] ?? const [], awsString),
    certifications: awsList(
      json['certifications'] ?? const [],
      decodeCoachCertification,
    ),
    languages: awsList(json['languages'] ?? const ['Español'], awsString),
    modality:
        awsNullable(
          json['modality'],
          (raw) => CoachModality.values.byName(raw as String),
        ) ??
        CoachModality.inPerson,
    city: json['city'] as String?,
    zone: json['zone'] as String?,
    schedule: json['schedule'] as String?,
    startingPrice: awsNullable(json['startingPrice'], _double),
    currencyCode: json['currencyCode'] as String? ?? 'BOB',
    gallery: awsList(json['gallery'] ?? const [], awsString),
    shortVideoUrl: json['shortVideoUrl'] as String?,
    visible: awsNullable(json['visible'], awsBool) ?? true,
    isPaused: awsNullable(json['isPaused'], awsBool) ?? false,
    openMessages: awsNullable(json['openMessages'], awsBool) ?? false,
    verificationStatus:
        awsNullable(
          json['verificationStatus'],
          (raw) => VerificationStatus.values.byName(raw as String),
        ) ??
        VerificationStatus.notSubmitted,
  );
}

ContactRequest decodeContactRequest(Object? value) {
  final json = awsObject(value);
  return ContactRequest(
    id: json['id'] as String,
    studentId: json['studentId'] as String,
    coachId: json['coachId'] as String,
    studentName: json['studentName'] as String?,
    studentAvatarPath: json['studentAvatarPath'] as String?,
    coachName: json['coachName'] as String?,
    coachAvatarPath: json['coachAvatarPath'] as String?,
    message: json['message'] as String?,
    inquiredPlanId: json['inquiredPlanId'] as String?,
    inquiredPlanTitle: json['inquiredPlanTitle'] as String?,
    studentGoal: json['studentGoal'] as String?,
    status:
        awsNullable(
          json['status'],
          (raw) => ContactRequestStatus.values.byName(raw as String),
        ) ??
        ContactRequestStatus.pending,
    conversationId: json['conversationId'] as String?,
    createdAt: _date(json['createdAt']),
    resolvedAt: awsNullable(json['resolvedAt'], _date),
  );
}

Conversation decodeConversation(Object? value) {
  final json = awsObject(value);
  return Conversation(
    id: json['id'] as String,
    studentId: json['studentId'] as String,
    coachId: json['coachId'] as String,
    origin:
        awsNullable(
          json['origin'],
          (raw) => ConversationOrigin.values.byName(raw as String),
        ) ??
        ConversationOrigin.match,
    inquiredPlanId: json['inquiredPlanId'] as String?,
    inquiredPlanTitle: json['inquiredPlanTitle'] as String?,
    createdAt: _date(json['createdAt']),
  );
}

ConversationSummary decodeConversationSummary(Object? value) {
  final json = awsObject(value);
  return ConversationSummary(
    conversationId: json['conversationId'] as String,
    otherProfileId: json['otherProfileId'] as String,
    otherDisplayName: json['otherDisplayName'] as String,
    otherAvatarPath: json['otherAvatarPath'] as String?,
    inquiredPlanId: json['inquiredPlanId'] as String?,
    inquiredPlanTitle: json['inquiredPlanTitle'] as String?,
    lastMessage: awsNullable(json['lastMessage'], decodeChatMessage),
    unreadCount: awsInt(json['unreadCount']),
    updatedAt: _date(json['updatedAt']),
  );
}

Plan decodePlan(Object? value) {
  final json = awsObject(value);
  return Plan(
    id: json['id'] as String,
    coachId: json['coachId'] as String,
    tier:
        awsNullable(
          json['tier'],
          (raw) => PlanTier.values.byName(raw as String),
        ) ??
        PlanTier.start,
    title: json['title'] as String,
    description: json['description'] as String?,
    durationWeeks: awsNullable(json['durationWeeks'], awsInt),
    price: _double(json['price']),
    currencyCode: json['currencyCode'] as String,
    billingPeriod:
        awsNullable(
          json['billingPeriod'],
          (raw) => PlanBillingPeriod.values.byName(raw as String),
        ) ??
        PlanBillingPeriod.monthly,
    modality: awsNullable(
      json['modality'],
      (raw) => CoachModality.values.byName(raw as String),
    ),
    sessionsPerWeek: awsNullable(json['sessionsPerWeek'], awsInt),
    includes: awsList(json['includes'] ?? const [], awsString),
    targetAudience: json['targetAudience'] as String?,
    requirements: json['requirements'] as String?,
    cancellationPolicy: json['cancellationPolicy'] as String?,
    isPopular: awsNullable(json['isPopular'], awsBool) ?? false,
    sortOrder: awsNullable(json['sortOrder'], awsInt) ?? 0,
    isActive: awsNullable(json['isActive'], awsBool) ?? true,
  );
}

QuickReplyTemplate decodeQuickReplyTemplate(Object? value) {
  final json = awsObject(value);
  return QuickReplyTemplate(
    id: json['id'] as String,
    coachId: json['coachId'] as String,
    title: json['title'] as String,
    body: json['body'] as String,
    sortOrder: awsNullable(json['sortOrder'], awsInt) ?? 0,
    createdAt: _date(json['createdAt']),
    updatedAt: _date(json['updatedAt']),
  );
}

Review decodeReview(Object? value) {
  final json = awsObject(value);
  return Review(
    id: json['id'] as String,
    coachId: json['coachId'] as String,
    studentId: json['studentId'] as String,
    studentName: json['studentName'] as String,
    rating: awsInt(json['rating']),
    comment: json['comment'] as String?,
    coachReply: json['coachReply'] as String?,
    repliedAt: awsNullable(json['repliedAt'], _date),
    createdAt: _date(json['createdAt']),
  );
}

StudentProfile decodeStudentProfile(Object? value) {
  final json = awsObject(value);
  return StudentProfile(
    userId: json['userId'] as String,
    name: json['name'] as String?,
    goals: awsList(json['goals'] ?? const [], awsString),
    level:
        awsNullable(
          json['level'],
          (raw) => StudentLevel.values.byName(raw as String),
        ) ??
        StudentLevel.beginner,
    modality:
        awsNullable(
          json['modality'],
          (raw) => CoachModality.values.byName(raw as String),
        ) ??
        CoachModality.hybrid,
    radiusKm: awsNullable(json['radiusKm'], awsInt) ?? 10,
    budgetMin: awsNullable(json['budgetMin'], _double) ?? 0,
    budgetMax: awsNullable(json['budgetMax'], _double) ?? 300,
    currencyCode: awsNullable(json['currencyCode'], awsString) ?? 'BOB',
    age: awsNullable(json['age'], awsInt),
    gender: json['gender'] as String?,
    city: json['city'] as String?,
    photoUrl: json['photoUrl'] as String?,
    adFree: awsNullable(json['adFree'], awsBool) ?? false,
    onboardingCompleted:
        awsNullable(json['onboardingCompleted'], awsBool) ?? false,
  );
}

Swipe decodeSwipe(Object? value) {
  final json = awsObject(value);
  return Swipe(
    id: json['id'] as String,
    studentId: json['studentId'] as String,
    coachId: json['coachId'] as String,
    type: _swipeType(json['type']),
    sessionId: json['sessionId'] as String,
    createdAt: _date(json['createdAt']),
  );
}

SwipeLimits decodeSwipeLimits(Object? value) {
  final json = awsObject(value);
  return SwipeLimits(
    superInterestsUsedToday: 0,
    undosUsedInSession: awsInt(json['undosUsedInSession']),
    hasUndoableSwipe: json['hasUndoableSwipe'] as bool,
  );
}

SwipeResult decodeSwipeResult(Object? value) {
  final json = awsObject(value);
  return SwipeResult(
    swipe: decodeSwipe(json['swipe']),
    contactRequest: awsNullable(json['contactRequest'], decodeContactRequest),
    isMatch: awsNullable(json['isMatch'], awsBool) ?? false,
    limits: decodeSwipeLimits(json['limits']),
  );
}

AppUser decodeAppUser(Object? value) {
  final json = awsObject(value);
  return AppUser(
    id: json['id'] as String,
    role: UserRole.values.byName(json['role'] as String),
    name: json['name'] as String,
    email: json['email'] as String,
    createdAt: _date(json['createdAt']),
    photoUrl: json['photoUrl'] as String?,
    city: json['city'] as String?,
    adFree: awsNullable(json['adFree'], awsBool) ?? false,
    onboardingCompleted:
        awsNullable(json['onboardingCompleted'], awsBool) ?? false,
    hasPassword: awsNullable(json['hasPassword'], awsBool) ?? true,
  );
}

AnalyticsEvent decodeAnalyticsEvent(Object? value) {
  final json = awsObject(value);
  return AnalyticsEvent(
    name: AnalyticsEventName.values.byName(json['name'] as String),
    userId: json['userId'] as String?,
    properties: awsNullable(json['properties'], awsObject) ?? const {},
    timestamp: _date(json['timestamp']),
  );
}

UserConsent decodeUserConsent(Object? value) {
  final json = awsObject(value);
  return UserConsent(
    userId: json['userId'] as String,
    dataProcessingAccepted: json['dataProcessingAccepted'] as bool,
    personalizedAdsAccepted: json['personalizedAdsAccepted'] as bool,
    trackingStatus: TrackingAuthorizationStatus.values.byName(
      json['trackingStatus'] as String,
    ),
    policyVersion: json['policyVersion'] as String,
    updatedAt: _date(json['updatedAt']),
  );
}

ModerationReport decodeModerationReport(Object? value) {
  final json = awsObject(value);
  return ModerationReport(
    id: json['id'] as String,
    reporterId: json['reporterId'] as String,
    targetId: json['targetId'] as String,
    targetType: ReportTargetType.values.byName(json['targetType'] as String),
    reason: ReportReason.values.byName(json['reason'] as String),
    details: json['details'] as String?,
    createdAt: _date(json['createdAt']),
  );
}

AwsJson encodeCoachCertification(CoachCertification value) => {
  'name': value.name.trim(),
  'institution': value.institution,
  'year': value.year,
};

AwsJson encodeCoachProfile(CoachProfile value) => {
  'coachId': value.coachId,
  'profileId': value.profileId,
  'publicName': value.publicName.trim(),
  'avatarUrl': value.avatarUrl,
  'bio': value.bio?.trim(),
  'experienceYears': value.experienceYears,
  'specialties': value.specialties,
  'certifications': value.certifications.map(encodeCoachCertification).toList(),
  'languages': value.languages,
  'modality': value.modality.name,
  'city': value.city,
  'zone': value.zone,
  'schedule': value.schedule,
  'startingPrice': value.startingPrice,
  'currencyCode': value.currencyCode,
  'gallery': value.gallery,
  'shortVideoUrl': value.shortVideoUrl,
  'visible': value.visible,
  'isPaused': value.isPaused,
  'openMessages': value.openMessages,
  'verificationStatus': value.verificationStatus.name,
};

AwsJson encodeStudentProfile(StudentProfile value) => {
  'userId': value.userId,
  'name': value.name?.trim(),
  'goals': value.goals,
  'level': value.level.name,
  'modality': value.modality.name,
  'radiusKm': value.radiusKm,
  'budgetMin': value.budgetMin,
  'budgetMax': value.budgetMax,
  'currencyCode': value.currencyCode,
  'age': value.age,
  'gender': value.gender,
  'city': value.city,
  'photoUrl': value.photoUrl,
  'adFree': value.adFree,
  'onboardingCompleted': value.onboardingCompleted,
};

AwsJson encodePlan(Plan value) => {
  'id': value.id,
  'coachId': value.coachId,
  'tier': value.tier.name,
  'title': value.title.trim(),
  'description': value.description?.trim(),
  'durationWeeks': value.durationWeeks,
  'price': value.price,
  'currencyCode': value.currencyCode,
  'billingPeriod': value.billingPeriod.name,
  'modality': value.modality?.name,
  'sessionsPerWeek': value.sessionsPerWeek,
  'includes': value.includes,
  'targetAudience': value.targetAudience?.trim(),
  'requirements': value.requirements?.trim(),
  'cancellationPolicy': value.cancellationPolicy?.trim(),
  'isPopular': value.isPopular,
  'sortOrder': value.sortOrder,
  'isActive': value.isActive,
};
