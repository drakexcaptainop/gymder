# API de Its Gymtastic

Cada fila de las tablas define un `POST /v1/{puerto}/{método}`. Envíe `Content-Type: application/json` y un objeto JSON, incluso si es `{}`. La respuesta exitosa siempre es HTTP 200 con `{"data": ...}`. Una operación Dart de tipo `void` devuelve `{"data":null}`. IDs son UUID como cadenas salvo `sessionId` (texto no vacío). Todas las fechas son cadenas ISO-8601 UTC con `Z`. En los esquemas, `?` indica campo nullable, `[]` es un array y `campo?` en la columna de argumentos también permite omitir el campo. Las claves de respuesta siempre están presentes. Los objetos y enums usan los nombres Dart indicados abajo.

Envíe `Authorization: Bearer <IdToken>` de Cognito. Las rutas **P** aceptan peticiones sin token y aplican los bloqueos del actor cuando se envía un token válido. Las rutas **A** requieren token. Cualquier ID que represente al actor se compara con el `sub` antes de operar. Para anuncios y analítica, un ID explícitamente nulo (o ausente) conserva el evento anónimo aunque haya sesión. En `recordProfileView`, `viewerId` ausente o nulo conserva la visita anónima. Para leer una ficha o buscar una conversación, los IDs de los participantes son filtros sujetos a permisos.

Los errores de la aplicación tienen el formato `{"error":{"code":"state_error","message":"El coach no está disponible.","detail":"coach_unavailable"}}`. `argument_error` (400) corresponde a `ArgumentError` y `state_error` (409) a `StateError`. `unauthenticated` (401), `forbidden` (403), `not_found` (404) e `internal` (500 o 503) indican errores de sesión, acceso, ruta o servicio. API Gateway puede devolver su formato nativo `{"message":"Unauthorized"}` al rechazar un token antes de invocar Lambda. Todas las rutas pueden tener argumentos inválidos, errores de servicio y errores de sesión. `actor_mismatch` es `state_error`. Los demás detalles de negocio aparecen en cada tabla. Una lectura nullable sin una fila accesible da `null`; un listado sin filas accesibles da `[]`.

## Catálogo y perfiles

| Puerto/método | Argumentos | `data` | Acceso y errores adicionales |
|---|---|---|---|
| coaches/getDiscoveryCoaches | — | Coach[] | P |
| coaches/getCoachById | id | Coach? | P |
| coaches/getCoachesBySpecialty | specialty | Coach[] | P |
| coach-profile/getCoachIdForProfile | profileId | string? | A |
| coach-profile/ensureCoachProfile | profileId, displayName, city? | string | A · profile_not_found, coach_not_owned, invalid_public_name |
| coach-profile/getCoachProfile | coachId | CoachProfile? | P |
| coach-profile/updateCoachProfile | profile: CoachProfile | CoachProfile | A · coach_not_owned, invalid_public_name, invalid_gallery, gallery_limit_reached |
| coach-profile/reorderGallery | coachId, orderedUrls: string[] | CoachProfile | A · coach_not_owned, invalid_gallery, gallery_limit_reached |
| coach-profile/setVisibility | coachId, visible: bool | CoachProfile | A · coach_not_owned |
| coach-profile/setPaused | coachId, isPaused: bool | CoachProfile | A · coach_not_owned |
| coach-profile/getProfileCompletion | coachId | CoachProfileCompletion | A · coach_not_owned |
| coach-profile/submitVerification | coachId, idDocumentUrl, certificationDocumentUrl | CoachProfile | A · coach_not_owned, verification_documents_required, invalid_document_path |
| coach-profile/deleteCoachProfile | coachId | null | A · coach_not_owned si pertenece a otro actor |
| student-profile/getStudentProfile | userId | StudentProfile? | A · propio o estudiante con una solicitud no bloqueada al coach actor |
| student-profile/updateStudentProfile | profile: StudentProfile | StudentProfile | A · profile_not_found, invalid_public_name |

## Planes, favoritos y solicitudes

| Puerto/método | Argumentos | `data` | Acceso y errores adicionales |
|---|---|---|---|
| plans/getCoachPlans | coachId | Plan[] | P · activos |
| plans/getAllCoachPlans | coachId | Plan[] | A · coach_not_owned |
| plans/getPlanById | planId | Plan? | P |
| plans/createPlan | plan: Plan | Plan | A · coach_not_owned, plan_limit_reached |
| plans/updatePlan | plan: Plan | Plan | A · coach_not_owned, plan_not_found, plan_limit_reached |
| plans/setPlanActive | coachId, planId, isActive: bool | Plan | A · coach_not_owned, plan_not_found, plan_limit_reached |
| plans/setPopularPlan | coachId, planId | Plan | A · coach_not_owned, plan_not_found |
| plans/reorderPlans | coachId, orderedPlanIds: string[] | null | A · coach_not_owned, plan_not_found, invalid_plan_order |
| plans/deletePlan | coachId, planId | null | A · coach_not_owned, plan_not_found |
| plans/deleteAllCoachPlans | coachId | null | A · coach_not_owned |
| favorites/addFavorite | studentId, coachId | null | A · coach_unavailable, blocked_pair, invalid_contact_participants |
| favorites/removeFavorite | studentId, coachId | null | A |
| favorites/isFavorite | studentId, coachId | bool | A |
| favorites/getFavoriteCoaches | studentId | Coach[] | A |
| contact-requests/createRequest | studentId, coachId, message?, inquiredPlanId?, inquiredPlanTitle?, studentGoal? | ContactRequest | A · coach_unavailable, blocked_pair, uq_contact_requests_pending_pair, invalid_contact_participants, invalid_inquired_plan |
| contact-requests/getStudentRequests | studentId | ContactRequest[] | A |
| contact-requests/getCoachRequests | coachId | ContactRequest[] | A · coach_not_owned |
| contact-requests/resolveRequest | requestId, coachId, status: accepted o declined | ContactRequest | A · coach_not_owned, request_not_pending, blocked_pair |
| contact-requests/cancelRequest | requestId | ContactRequest | A · request_not_pending, blocked_pair |
| contact-requests/deleteRequestsForCoach | coachId | null | A · coach_not_owned |

Agregar un favorito es idempotente y crea una solicitud normal si no existe una pendiente o aceptada. Quitar el favorito deja intacta la solicitud. El plan consultado se guarda junto a su título como instantánea. El servidor asigna el ID al crear un plan. `orderedPlanIds` va en orden ascendente de posición, sin duplicados.

## Chat, reseñas y notificaciones

| Puerto/método | Argumentos | `data` | Acceso y errores adicionales |
|---|---|---|---|
| chat/getConversations | studentId | Conversation[] | A |
| chat/getConversation | conversationId, readerId? | Conversation? | A |
| chat/findConversationBetween | studentId, coachId | Conversation? | A · solo participantes |
| chat/openDirectConversation | studentId, coachId, inquiredPlanId?, inquiredPlanTitle? | Conversation | A · direct_chat_unavailable, blocked_pair, invalid_inquired_plan, invalid_contact_participants |
| chat/getConversationSummaries | profileId | ConversationSummary[] | A |
| chat/getMessages | conversationId, readerId? | ChatMessage[] | A · conversation_not_found, blocked_pair |
| chat/sendMessage | conversationId, senderId, text? (por defecto vacío), imageUrl? | ChatMessage | A · conversation_not_found, blocked_pair, invalid_document_path |
| chat/markMessagesAsRead | conversationId, readerId | int | A · conversation_not_found, blocked_pair |
| chat/watchMessages | conversationId, readerId? | ChatMessage[] | A · snapshot, mismos errores que getMessages |
| chat/deleteConversationsForCoach | coachId | null | A · coach_not_owned |
| reviews/getCoachReviews | coachId | Review[] | P |
| reviews/createReview | studentId, coachId, rating: int, comment? | Review | A · accepted_request_required, uq_reviews_student_coach, blocked_pair |
| reviews/replyToReview | reviewId, coachId, reply | Review | A · review_not_found, coach_not_owned, blocked_pair, invalid_review_reply |
| quick-replies/getTemplates | coachId | QuickReplyTemplate[] | A · coach_not_owned |
| quick-replies/createTemplate | coachId, title, body | QuickReplyTemplate | A · coach_not_owned |
| quick-replies/updateTemplate | coachId, templateId, title, body | QuickReplyTemplate | A · coach_not_owned, template_not_found |
| quick-replies/deleteTemplate | coachId, templateId | null | A · coach_not_owned, template_not_found |
| quick-replies/deleteAllTemplates | coachId | null | A · coach_not_owned |
| notifications/getNotifications | recipientId | AppNotification[] | A |
| notifications/getUnreadCount | recipientId | int | A |
| notifications/markAsRead | notificationId | null | A · notification_not_found |

Los mensajes se devuelven de antiguo a reciente y con URLs HTTPS firmadas de 60 segundos para adjuntos. Para enviarlos use la referencia privada de `presign`. `watchMessages` y los streams de cambios se implementan consultando snapshots periódicamente y emitiendo diferencias. Para `onProfileChanged`, `onConversationsChanged` y `onBlocksChanged` use lecturas periódicas de perfil, resúmenes y bloqueos mutuos respectivamente.

## Anuncios, swipes y métricas

| Puerto/método | Argumentos | `data` | Acceso y errores adicionales |
|---|---|---|---|
| ads/getActiveAds | — | Ad[] | P |
| ads/trackEvent | adId, profileId?, type: impression\|click\|skipped, viewedSeconds?: int, feedPosition?: int | null | P · ad_not_found |
| swipes/recordSwipe | studentId, coachId, type: favorite\|pass (acepta like como alias de favorite), sessionId, message?, inquiredPlanId?, inquiredPlanTitle? | SwipeResult | A · blocked_pair, coach_unavailable, invalid_swipe, invalid_session, invalid_contact_participants, invalid_inquired_plan |
| swipes/undoLastSwipe | studentId, sessionId | Swipe? | A · invalid_session, undo_limit |
| swipes/getSessionSwipes | studentId, sessionId | Swipe[] | A · invalid_session |
| swipes/getSeenCoachIds | studentId, sessionId | string[] | A · invalid_session |
| swipes/getPassedCoaches | studentId | Coach[] | A |
| swipes/resetPassedCoaches | studentId, sessionId | null | A · invalid_session |
| swipes/getSwipeLimits | studentId, sessionId | SwipeLimits | A · invalid_session |
| coach-analytics/getDashboardMetrics | coachId, range: days7\|days30\|days90 | CoachDashboardMetrics | A · coach_not_owned, invalid_dashboard_range |
| coach-analytics/recordProfileView | coachId, viewerId? | null | P · coach_unavailable, blocked_pair |

`favorite` registra el swipe y guarda el favorito con una solicitud normal. Reutiliza una solicitud aceptada o pendiente y `isMatch` es true para una aceptada. Deshacer cancela solo la solicitud pendiente creada por ese swipe y quita solo el favorito creado por ese swipe. La métrica «Favoritos recibidos» cuenta favoritos guardados y compara el período actual UTC, incluido hoy, con el período anterior inmediato.

## Moderación, consentimiento, analítica y push

| Puerto/método | Argumentos | `data` | Acceso y errores adicionales |
|---|---|---|---|
| moderation/reportContent | reporterId, targetId, targetType, reason, details? | ModerationReport | A · invalid_report_target |
| moderation/blockUser | blockerId, blockedUserId | null | A · invalid_block_target, profile_not_found |
| moderation/unblockUser | blockerId, blockedUserId | null | A · invalid_block_target |
| moderation/getBlockedUserIds | blockerId | string[] | A |
| moderation/getMutuallyBlockedUserIds | userId | string[] | A |
| moderation/isBlocked | blockerId, targetUserId | bool | A |
| moderation/isBlockedBetween | userA, userB | bool | A · uno debe ser el actor |
| moderation/getReportsByUser | reporterId | ModerationReport[] | A |
| consent/getConsent | userId | UserConsent | A |
| consent/updateConsent | userId, dataProcessingAccepted?: bool, personalizedAdsAccepted?: bool, trackingStatus?, policyVersion? | UserConsent | A |
| consent/canShowPersonalizedAds | userId | bool | A |
| consent/clearConsent | userId | null | A |
| analytics/track | name, userId?, properties?: objeto JSON (por defecto {}) | null | P |
| analytics/getTrackedEvents | — | AnalyticsEvent[] | A |
| push/registerToken | userId, token, platform: ios\|android | null | A |
| push/unregisterToken | userId, token | null | A |
| push/getRegisteredToken | userId | string? | A |

## Archivos y cuenta

| Puerto/método | Argumentos | `data` | Acceso y errores adicionales |
|---|---|---|---|
| media/presign | bucket, path, contentType, sizeBytes: int | {uploadUrl: string, publicUrl: string} | A · invalid_document_path, invalid_media_type, invalid_media_size, coach_not_owned |
| media/deleteMedia | storagePath | null | A · invalid_document_path, coach_not_owned |
| media/resolveDisplayUrl | url | string | A · invalid_document_path, media_forbidden |
| account/deleteAccount | — | null | A |
| account/getProfile | — | {id: string, name: string, role: student\|coach, createdAt: fecha, onboardingCompleted: bool} | A · profile_not_found |
| account/setRole | role: student\|coach | null | A · profile_not_found |
| account/markOnboardingCompleted | — | null | A · profile_not_found |

Cognito gestiona registro, confirmación, sesión y recuperación. Use `SignUp` con `email`, `name` y `custom:role`, luego `ConfirmSignUp` con el código, `InitiateAuth` con `USER_PASSWORD_AUTH`, y `ForgotPassword` / `ConfirmForgotPassword` para recuperación. Para Google y Apple use el flujo OAuth de código con PKCE de Cognito cuando se configuren los proveedores. En la API, `account/getProfile` devuelve el rol actual y el progreso de ese rol.

Para presign, use un nombre único de hasta 200 caracteres que empiece con una letra o un número y que incluya la extensión del tipo enviado. Solo admite letras ASCII, números, punto, guion y guion bajo. Envíe los bytes al `uploadUrl` mediante PUT, con el `Content-Type` exacto y el `Content-Length` de `sizeBytes`. El navegador establece la longitud a partir del cuerpo binario. La longitud es obligatoria para firmar y hacer cumplir el límite en S3. La URL dura cinco minutos.

| bucket lógico | path | Tipos | Tamaño máximo |
|---|---|---|---|
| avatars | avatars/<sub>/<archivo> | image/jpeg, image/png, image/webp | 5 MiB |
| coach-gallery | gallery/<coachId>/<archivo> | image/jpeg, image/png, image/webp; video/mp4, video/quicktime, video/webm, video/3gpp | 5 MiB fotos, 50 MiB videos |
| verification-docs | verification/<sub>/<archivo> | image/jpeg, image/png, image/webp, application/pdf | 20 MiB |
| chat-media | chat/<sub>/<archivo> | image/jpeg, image/png, image/webp | 5 MiB |

`storagePath` es `<bucket lógico>/<path>`. `publicUrl` es la URL HTTPS estable de CloudFront para avatares y galería. Para documentos y adjuntos es una referencia `storage://<bucket lógico>/<path>` que se resuelve con `resolveDisplayUrl`. Un adjunto puede leerse por su dueño o por un participante no bloqueado si un mensaje del dueño contiene la referencia. Los documentos solo son legibles por su dueño desde la API. Las URLs HTTPS de medios públicos también pueden resolverse localmente.

## Formas JSON

`s`: cadena, `b`: booleano, `n`: número, `i`: entero, `t`: fecha, `m`: `online|inPerson|hybrid`, `v`: `notSubmitted|inReview|verified|rejected`. En argumentos, un campo sin tipo explícito es cadena.

```text
CoachCertification {name:s, institution:s, year:i}
Coach {id:s, profileId:s, name:s, specialty:s?, specialties:s[], bio:s?, experienceYears:i, certifications:CoachCertification[], languages:s[], city:s?, zone:s?, schedule:s?, modality:m?, distanceKm:n?, startingPrice:n?, currencyCode:s?, trialClassAvailable:b, trialClassPrice:n?, isVerified:b, verificationStatus:v, isAvailable:b, isPaused:b, openMessages:b, photos:s[], shortVideoUrl:s?, rating:n, reviewsCount:i, recentActivityScore:n, gender:s?}
CoachProfile {coachId:s, profileId:s, publicName:s, avatarUrl:s?, bio:s?, experienceYears:i, specialties:s[], certifications:CoachCertification[], languages:s[], modality:m, city:s?, zone:s?, schedule:s?, startingPrice:n?, currencyCode:s?, gallery:s[], shortVideoUrl:s?, visible:b, isPaused:b, openMessages:b, verificationStatus:v}
CoachProfileCompletion {percentage:i, pendingItems:s[], isEligibleForFeed:b}
StudentProfile {userId:s, name:s?, goals:s[], level:beginner|intermediate|advanced, modality:m, radiusKm:i, budgetMin:n, budgetMax:n, currencyCode:s, age:i?, gender:s?, city:s?, photoUrl:s?, adFree:b, onboardingCompleted:b}
Plan {id:s, coachId:s, tier:start|plus|pro, title:s, description:s?, durationWeeks:i?, price:n, currencyCode:s, billingPeriod:monthly|total, modality:m?, sessionsPerWeek:i?, includes:s[], targetAudience:s?, requirements:s?, cancellationPolicy:s?, isPopular:b, sortOrder:i, isActive:b}
ContactRequest {id:s, studentId:s, coachId:s, studentName:s?, studentAvatarPath:s?, coachName:s?, coachAvatarPath:s?, message:s?, inquiredPlanId:s?, inquiredPlanTitle:s?, studentGoal:s?, status:pending|accepted|declined|cancelled, conversationId:s?, createdAt:t, resolvedAt:t?}
Conversation {id:s, studentId:s, coachId:s, origin:match|directMessage, inquiredPlanId:s?, inquiredPlanTitle:s?, createdAt:t}
ConversationSummary {conversationId:s, otherProfileId:s, otherDisplayName:s, otherAvatarPath:s?, inquiredPlanId:s?, inquiredPlanTitle:s?, lastMessage:ChatMessage?, unreadCount:i, updatedAt:t}
ChatMessage {id:s, conversationId:s, senderId:s, text:s, imageUrl:s?, sentAt:t, readAt:t?}
Review {id:s, coachId:s, studentId:s, studentName:s, rating:i, comment:s?, coachReply:s?, repliedAt:t?, createdAt:t}
QuickReplyTemplate {id:s, coachId:s, title:s, body:s, sortOrder:i, createdAt:t, updatedAt:t}
AppNotification {id:s, recipientId:s, type:contactRequestCreated|contactRequestResolved|reviewCreated, contactRequestId:s?, reviewId:s?, createdAt:t, readAt:t?}
Ad {id:s, advertiserName:s, title:s, body:s?, ctaLabel:s, imageUrl:s?, mediaType:image|video, videoDurationSeconds:i?, destinationUrl:s, isActive:b, isHouseAd:b, startsAt:t?, endsAt:t?}
Swipe {id:s, studentId:s, coachId:s, type:favorite|pass, sessionId:s, createdAt:t}
SwipeLimits {undosUsedInSession:i, hasUndoableSwipe:b}
SwipeResult {swipe:Swipe, contactRequest:ContactRequest?, isMatch:b, limits:SwipeLimits}
MetricWithDelta {currentValue:i, previousValue:i}
CoachDashboardMetrics {range:days7|days30|days90, profileViews:MetricWithDelta, favoritesReceived:MetricWithDelta, matches:MetricWithDelta, planInquiries:MetricWithDelta, dailyFavorites:[{date:t,count:i}]}
ModerationReport {id:s, reporterId:s, targetId:s, targetType:coachProfile|studentProfile|ad|message|conversation, reason:spam|inappropriateContent|harassment|fakeProfile|misleadingAd|other, details:s?, createdAt:t}
UserConsent {userId:s, dataProcessingAccepted:b, personalizedAdsAccepted:b, trackingStatus:notDetermined|authorized|denied|restricted, policyVersion:s, updatedAt:t}
AnalyticsEvent {name:signUp|onboardingCompleted|swipe|matchCreated|planViewed|planInquired|adImpression|adClick|adSkipped|profileViewed|accountDeleted, userId:s?, properties:objeto JSON, timestamp:t}
```

En la entrada, `Plan.id` se ignora al crear y es obligatorio al actualizar. `CoachProfile.verificationStatus` y `StudentProfile.adFree` se ignoran al escribir. Si no hay consentimiento guardado, se devuelve `false` en ambos permisos, `notDetermined`, versión vacía y fecha de lectura UTC. Las claves de escritura son las de los modelos, y los valores nulos de campos nullable pueden omitirse.
