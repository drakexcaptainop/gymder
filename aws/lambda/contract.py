"""Argumentos y formas públicas. Los modelos de BD pueden contener otros campos."""

from dataclasses import dataclass
from datetime import datetime, timezone
import math
import re
from uuid import UUID

from errors import STATES, invalid, state

MODALITY = "online|inPerson|hybrid"
ANALYTICS = (
    "signUp|onboardingCompleted|swipe|matchCreated|planViewed|planInquired|"
    "adImpression|adClick|adSkipped|profileViewed|accountDeleted"
)
TRACKING = "notDetermined|authorized|denied|restricted"
TARGET = "coachProfile|studentProfile|ad|message|conversation"
REASON = "spam|inappropriateContent|harassment|fakeProfile|misleadingAd|other"
RANGES = {"days7": 7, "days30": 30, "days90": 90}

INPUT_MODELS = {
    "Certification": "name:s institution:s year:i",
    "CoachProfile": (
        "coachId:u profileId:u publicName:s avatarUrl:s? bio:s? experienceYears:i specialties:s[] "
        f"certifications:Certification[] languages:s[] modality:{MODALITY} city:s? zone:s? schedule:s? "
        "startingPrice:n? currencyCode:s? gallery:s[] shortVideoUrl:s? visible:b isPaused:b openMessages:b verificationStatus:s?"
    ),
    "Plan": (
        "id:s? coachId:u tier:start|plus|pro title:s description:s? durationWeeks:i? price:n currencyCode:s "
        f"billingPeriod:monthly|total modality:{MODALITY}? sessionsPerWeek:i? includes:s[] "
        "targetAudience:s? requirements:s? cancellationPolicy:s? isPopular:b sortOrder:i isActive:b"
    ),
    "StudentProfile": (
        f"userId:u name:s? goals:s[] level:beginner|intermediate|advanced modality:{MODALITY} "
        "radiusKm:i budgetMin:n budgetMax:n currencyCode:s age:i? gender:s? city:s? photoUrl:s? adFree:b? onboardingCompleted:b"
    ),
}


@dataclass(frozen=True)
class Route:
    args: str
    result: str = ""
    public: bool = False
    actor: str = ""


ROUTES = {
    "coaches/getDiscoveryCoaches": Route("", "Coach[]", public=True),
    "coaches/getCoachById": Route("id:u", "Coach", public=True),
    "coaches/getCoachesBySpecialty": Route("specialty:s", "Coach[]", public=True),
    "coach-profile/getCoachIdForProfile": Route("profileId:u", "scalar"),
    "coach-profile/ensureCoachProfile": Route("profileId:u displayName:s city:s?", "scalar", actor="profileId"),
    "coach-profile/getCoachProfile": Route("coachId:u", "CoachProfile", public=True),
    "coach-profile/updateCoachProfile": Route("profile:CoachProfile", "CoachProfile", actor="profile.profileId"),
    "coach-profile/reorderGallery": Route("coachId:u orderedUrls:s[]", "CoachProfile"),
    "coach-profile/setVisibility": Route("coachId:u visible:b", "CoachProfile"),
    "coach-profile/setPaused": Route("coachId:u isPaused:b", "CoachProfile"),
    "coach-profile/getProfileCompletion": Route("coachId:u", "Completion"),
    "coach-profile/submitVerification": Route("coachId:u idDocumentUrl:s certificationDocumentUrl:s", "CoachProfile"),
    "coach-profile/deleteCoachProfile": Route("coachId:u"),
    "student-profile/getStudentProfile": Route("userId:u", "StudentProfile"),
    "student-profile/updateStudentProfile": Route("profile:StudentProfile", "StudentProfile", actor="profile.userId"),
    "plans/getCoachPlans": Route("coachId:u", "Plan[]", public=True),
    "plans/getAllCoachPlans": Route("coachId:u", "Plan[]"),
    "plans/getPlanById": Route("planId:u", "Plan", public=True),
    "plans/createPlan": Route("plan:Plan", "Plan"),
    "plans/updatePlan": Route("plan:Plan", "Plan"),
    "plans/setPlanActive": Route("coachId:u planId:u isActive:b", "Plan"),
    "plans/setPopularPlan": Route("coachId:u planId:u", "Plan"),
    "plans/reorderPlans": Route("coachId:u orderedPlanIds:u[]"),
    "plans/deletePlan": Route("coachId:u planId:u"),
    "plans/deleteAllCoachPlans": Route("coachId:u"),
    "favorites/addFavorite": Route("studentId:u coachId:u", actor="studentId"),
    "favorites/removeFavorite": Route("studentId:u coachId:u", actor="studentId"),
    "favorites/isFavorite": Route("studentId:u coachId:u", "scalar", actor="studentId"),
    "favorites/getFavoriteCoaches": Route("studentId:u", "Coach[]", actor="studentId"),
    "contact-requests/createRequest": Route(
        "studentId:u coachId:u message:s? inquiredPlanId:u? inquiredPlanTitle:s? studentGoal:s?", "ContactRequest", actor="studentId"
    ),
    "contact-requests/getStudentRequests": Route("studentId:u", "ContactRequest[]", actor="studentId"),
    "contact-requests/getCoachRequests": Route("coachId:u", "ContactRequest[]"),
    "contact-requests/resolveRequest": Route("requestId:u coachId:u status:accepted|declined", "ContactRequest"),
    "contact-requests/cancelRequest": Route("requestId:u", "ContactRequest"),
    "contact-requests/deleteRequestsForCoach": Route("coachId:u"),
    "chat/getConversations": Route("studentId:u", "Conversation[]", actor="studentId"),
    "chat/getConversation": Route("conversationId:u readerId:u?", "Conversation", actor="readerId"),
    "chat/findConversationBetween": Route("studentId:u coachId:u", "Conversation"),
    "chat/openDirectConversation": Route(
        "studentId:u coachId:u inquiredPlanId:u? inquiredPlanTitle:s?", "Conversation", actor="studentId"
    ),
    "chat/getConversationSummaries": Route("profileId:u", "ConversationSummary[]", actor="profileId"),
    "chat/getMessages": Route("conversationId:u readerId:u?", "ChatMessage[]", actor="readerId"),
    "chat/sendMessage": Route("conversationId:u senderId:u text:s? imageUrl:s?", "ChatMessage", actor="senderId"),
    "chat/markMessagesAsRead": Route("conversationId:u readerId:u", "scalar", actor="readerId"),
    "chat/watchMessages": Route("conversationId:u readerId:u?", "ChatMessage[]", actor="readerId"),
    "chat/deleteConversationsForCoach": Route("coachId:u"),
    "reviews/getCoachReviews": Route("coachId:u", "Review[]", public=True),
    "reviews/createReview": Route("studentId:u coachId:u rating:i comment:s?", "Review", actor="studentId"),
    "reviews/replyToReview": Route("reviewId:u coachId:u reply:s", "Review"),
    "quick-replies/getTemplates": Route("coachId:u", "QuickReplyTemplate[]"),
    "quick-replies/createTemplate": Route("coachId:u title:s body:s", "QuickReplyTemplate"),
    "quick-replies/updateTemplate": Route("coachId:u templateId:u title:s body:s", "QuickReplyTemplate"),
    "quick-replies/deleteTemplate": Route("coachId:u templateId:u"),
    "quick-replies/deleteAllTemplates": Route("coachId:u"),
    "notifications/getNotifications": Route("recipientId:u", "AppNotification[]", actor="recipientId"),
    "notifications/getUnreadCount": Route("recipientId:u", "scalar", actor="recipientId"),
    "notifications/markAsRead": Route("notificationId:u"),
    "ads/getActiveAds": Route("", "Ad[]", public=True),
    "ads/trackEvent": Route(
        "adId:u profileId:u? type:impression|click|skipped viewedSeconds:i? feedPosition:i?", public=True, actor="profileId"
    ),
    "swipes/recordSwipe": Route(
        "studentId:u coachId:u type:s sessionId:s message:s? inquiredPlanId:u? inquiredPlanTitle:s?", "SwipeResult", actor="studentId"
    ),
    "swipes/undoLastSwipe": Route("studentId:u sessionId:s", "Swipe", actor="studentId"),
    "swipes/getSessionSwipes": Route("studentId:u sessionId:s", "Swipe[]", actor="studentId"),
    "swipes/getSeenCoachIds": Route("studentId:u sessionId:s", "scalar", actor="studentId"),
    "swipes/getPassedCoaches": Route("studentId:u", "Coach[]", actor="studentId"),
    "swipes/resetPassedCoaches": Route("studentId:u sessionId:s", actor="studentId"),
    "swipes/getSwipeLimits": Route("studentId:u sessionId:s", "SwipeLimits", actor="studentId"),
    "coach-analytics/getDashboardMetrics": Route("coachId:u range:s", "Dashboard"),
    "coach-analytics/recordProfileView": Route("coachId:u viewerId:u?", public=True, actor="viewerId"),
    "moderation/reportContent": Route(
        f"reporterId:u targetId:u targetType:{TARGET} reason:{REASON} details:s?", "ModerationReport", actor="reporterId"
    ),
    "moderation/blockUser": Route("blockerId:u blockedUserId:u", actor="blockerId"),
    "moderation/unblockUser": Route("blockerId:u blockedUserId:u", actor="blockerId"),
    "moderation/getBlockedUserIds": Route("blockerId:u", "scalar", actor="blockerId"),
    "moderation/getMutuallyBlockedUserIds": Route("userId:u", "scalar", actor="userId"),
    "moderation/isBlocked": Route("blockerId:u targetUserId:u", "scalar", actor="blockerId"),
    "moderation/isBlockedBetween": Route("userA:u userB:u", "scalar"),
    "moderation/getReportsByUser": Route("reporterId:u", "ModerationReport[]", actor="reporterId"),
    "consent/getConsent": Route("userId:u", "UserConsent", actor="userId"),
    "consent/updateConsent": Route(
        f"userId:u dataProcessingAccepted:b? personalizedAdsAccepted:b? trackingStatus:{TRACKING}? policyVersion:s?",
        "UserConsent", actor="userId"
    ),
    "consent/canShowPersonalizedAds": Route("userId:u", "scalar", actor="userId"),
    "consent/clearConsent": Route("userId:u", actor="userId"),
    "analytics/track": Route(f"name:{ANALYTICS} userId:u? properties:o?", public=True, actor="userId"),
    "analytics/getTrackedEvents": Route("", "AnalyticsEvent[]"),
    "push/registerToken": Route("userId:u token:s platform:ios|android", actor="userId"),
    "push/unregisterToken": Route("userId:u token:s", actor="userId"),
    "push/getRegisteredToken": Route("userId:u", "scalar", actor="userId"),
    "media/presign": Route("bucket:s path:s contentType:s sizeBytes:i", "scalar"),
    "media/deleteMedia": Route("storagePath:s"),
    "media/resolveDisplayUrl": Route("url:s", "scalar"),
    "account/deleteAccount": Route(""),
    "account/getProfile": Route("", "AccountProfile"),
    "account/setRole": Route("role:student|coach"),
    "account/markOnboardingCompleted": Route(""),
}


def snake(key):
    return re.sub(r"([A-Z])", r"_\1", key).lower()


def camel(key):
    first, *rest = key.split("_")
    return first + "".join(word.title() for word in rest)


def validate_value(value, spec, field):
    if spec.endswith("[]") and isinstance(value, list):
        return [validate_value(item, spec[:-2], field) for item in value]
    if spec in INPUT_MODELS:
        return validate_object(value, INPUT_MODELS[spec])
    if spec == "u" and isinstance(value, str):
        try:
            return str(UUID(value))
        except ValueError as error:
            raise invalid(message=f"El campo {field} requiere un UUID.") from error
    if spec == "o" and isinstance(value, dict):
        return value  # Las claves de properties pertenecen al cliente.
    if spec == "s" and isinstance(value, str):
        return value
    if spec == "b" and type(value) is bool:
        return value
    if spec == "i" and type(value) is int:
        return value
    if spec == "n" and (type(value) is int or (type(value) is float and math.isfinite(value))):
        return value
    if "|" in spec and isinstance(value, str) and value in spec.split("|"):
        return snake(value)
    raise invalid(message=f"El campo {field} no es válido.")


def validate_object(body, args):
    fields = dict(field.split(":", 1) for field in args.split())
    if not isinstance(body, dict) or body.keys() - fields.keys():
        raise invalid(message="El cuerpo debe ser un objeto con los campos del método.")
    result = {}
    for field, spec in fields.items():
        value = body.get(field)
        if value is None and spec.endswith("?"):
            continue
        result[snake(field)] = validate_value(value, spec.removesuffix("?"), field)
    return result


def arguments(route, spec, body, identity):
    data = validate_object(body, spec.args)
    if spec.actor:
        value = data
        for field in spec.actor.split("."):
            value = value.get(snake(field))
        if value is not None and (identity is None or identity.sub != value):
            raise state("actor_mismatch", STATES["actor_mismatch"])
    if route == "plans/createPlan":
        data["plan"].pop("id", None)
    elif route == "plans/updatePlan":
        data["plan"]["id"] = validate_value(data["plan"].get("id"), "u", "plan.id")
    if route in ("plans/createPlan", "plans/updatePlan"):
        data["plan"]["status"] = "active" if data["plan"].pop("is_active") else "inactive"
    elif route == "swipes/recordSwipe":
        data["type"] = "favorite" if data["type"] == "like" else data["type"]
    elif route == "coach-analytics/getDashboardMetrics":
        if data["range"] not in RANGES:
            raise invalid("invalid_dashboard_range", "El período debe ser de 7, 30 o 90 días.")
        data["range"] = RANGES[data["range"]]
    elif route == "coach-profile/submitVerification":
        for field in ("id_document_url", "certification_document_url"):
            data[field] = data[field].removeprefix("storage://verification-docs/")
    return data


OUTPUT_MODELS = {
    "Coach": (
        "id profileId name specialty specialties bio experienceYears certifications languages city zone schedule modality:e "
        "distanceKm startingPrice currencyCode trialClassAvailable trialClassPrice isVerified verificationStatus:e "
        "isAvailable=status:a isPaused openMessages photos shortVideoUrl rating reviewsCount recentActivityScore gender"
    ),
    "CoachProfile": (
        "coachId profileId publicName avatarUrl bio experienceYears specialties certifications languages modality:m city zone "
        "schedule startingPrice currencyCode gallery shortVideoUrl visible isPaused openMessages verificationStatus:e"
    ),
    "StudentProfile": "userId name goals level modality:e radiusKm budgetMin budgetMax currencyCode age gender city photoUrl adFree onboardingCompleted",
    "Plan": (
        "id coachId tier title description durationWeeks price currencyCode billingPeriod modality:e sessionsPerWeek includes "
        "targetAudience requirements cancellationPolicy isPopular sortOrder isActive=status:a"
    ),
    "ContactRequest": (
        "id studentId coachId studentName studentAvatarPath coachName coachAvatarPath message inquiredPlanId "
        "inquiredPlanTitle studentGoal status conversationId createdAt:t resolvedAt:t"
    ),
    "Conversation": "id studentId coachId origin:e inquiredPlanId inquiredPlanTitle createdAt:t",
    "ConversationSummary": (
        "conversationId otherProfileId otherDisplayName otherAvatarPath inquiredPlanId inquiredPlanTitle "
        "lastMessage:ChatMessage unreadCount updatedAt:t"
    ),
    "ChatMessage": "id conversationId senderId text=body imageUrl:image sentAt=created_at:t readAt:t",
    "Review": "id coachId studentId studentName rating comment coachReply repliedAt:t createdAt:t",
    "QuickReplyTemplate": "id coachId title body sortOrder createdAt:t updatedAt:t",
    "AppNotification": "id recipientId type=notification_type:e contactRequestId reviewId createdAt:t readAt:t",
    "Ad": "id advertiserName title body ctaLabel imageUrl mediaType videoDurationSeconds destinationUrl isActive=status:a isHouseAd startsAt:t endsAt:t",
    "Swipe": "id studentId coachId type sessionId createdAt:t",
    "SwipeLimits": "undosUsedInSession hasUndoableSwipe",
    "SwipeResult": "swipe:Swipe contactRequest:ContactRequest isMatch limits:SwipeLimits",
    "Dashboard": (
        "profileViews:Delta favoritesReceived:Delta matches:Delta planInquiries:Delta dailyFavorites:Daily[]"
    ),
    "Delta": "currentValue=current previousValue=previous",
    "Daily": "date:t count",
    "ModerationReport": "id reporterId targetId targetType:e reason:e details createdAt:t",
    "UserConsent": "userId dataProcessingAccepted personalizedAdsAccepted trackingStatus:e policyVersion updatedAt:t",
    "AnalyticsEvent": "name:e userId properties timestamp=created_at:t",
    "AccountProfile": "id name role createdAt:t onboardingCompleted",
}


def profile_completion(profile):
    pending, weight = [], 0
    identity = all((profile["public_name"].strip(), (profile["city"] or "").strip(), profile["experience_years"] > 0))
    specialties = 1 <= len(profile["specialties"]) <= 5
    bio = 1 <= len((profile["bio"] or "").strip()) <= 300
    languages = bool(profile["languages"])
    certifications = bool(profile["certifications"])
    rate = bool((profile["modality"] == "online" or (profile["zone"] or "").strip()) and (profile["starting_price"] or 0) > 0)
    for valid, points, message in (
        (identity, 20, "Completa tu nombre, ciudad y años de experiencia"),
        (specialties, 15, "Selecciona al menos una especialidad"),
        (bio, 20 if languages else 0, "Agrega una bio de hasta 300 caracteres"),
        (languages, 0, "Indica al menos un idioma"),
        (certifications, 10, "Agrega una certificación"),
        (rate, 15, "Completa modalidad, zona y precio de referencia"),
    ):
        if valid:
            weight += points
        else:
            pending.append(message)
    photos = len(profile["gallery"])
    if photos < 3:
        pending.append("Sube 1 foto más" if photos == 2 else f"Sube {3 - photos} fotos más")
    return {
        "percentage": weight + (20 if photos >= 3 else photos * 6),
        "pendingItems": pending,
        "isEligibleForFeed": bool(identity and specialties and bio and languages and photos >= 3),
    }


def render(kind, data, sign_image):
    if data is None or kind in ("", "scalar"):
        return data
    if kind.endswith("[]"):
        return [render(kind[:-2], row, sign_image) for row in data]
    if kind == "m":
        return camel(data or "hybrid")
    if kind == "e":
        return camel(data)
    if kind == "a":
        return data == "active"
    if kind == "t":
        return datetime.fromisoformat(data).astimezone(timezone.utc).isoformat().replace("+00:00", "Z")
    if kind == "image":
        return sign_image(data)
    if kind == "Completion":
        return profile_completion(data)
    result = {}
    for field in OUTPUT_MODELS[kind].split():
        names, _, spec = field.partition(":")
        public, _, stored = names.partition("=")
        value = data.get(stored or snake(public))
        result[public] = camel(value or "hybrid") if spec == "m" else render(spec, value, sign_image)
    return result
