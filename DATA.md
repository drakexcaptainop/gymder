# DATA.md — Contrato de datos de Its Gymtastic (Gymder)

Este documento describe el contrato vigente entre dominio, repositorios, servicios transversales, mocks, migraciones y la UI. La aplicación tiene dos roles: **estudiante** y **coach**.

## 1. Estado actual y fuentes de verdad

- `gymder.dbml`: modelo relacional de referencia.
- `migrations/0001_init_schema.sql`: esquema SQLite usado por el backend local/mock.
- `migrations/0002_triggers.sql`: reglas de integridad y efectos automáticos.
- `seed/seed.sql`: dataset reproducible base.
- `lib/domain/`: modelos, servicios puros (`computeCompatibility`, `AdFeedInserter`) y puertos (agnósticos del proveedor, sin dependencias de Flutter, Supabase ni SQLite).
- `lib/application/`: casos de uso que debe invocar la UI.
- `lib/infrastructure/`: implementaciones mock en memoria y adaptadores Supabase, seleccionados en `AppDependencies`.

Con `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY` se inicializa el cliente y se componen los adaptadores Supabase; sin ambas variables se usan mocks. La UI accede a casos de uso y servicios de `AppDependencies`. Véase `docs/SUPABASE_CONTRACT.md` para el contrato remoto. Los adaptadores y las políticas se prueban contra un servidor local con `bash supabase/tests/e2e_local.sh`; las pantallas no se han recorrido a mano contra un servidor.

## 2. Identidades

`profiles.id` identifica a la persona y es el valor usado como `senderId`, `recipientId`, `readerId`, `blockerId` y `userId` en perfiles de estudiante.

Un coach tiene dos identificadores distintos:

- `coaches.id`: identifica la ficha profesional y se usa en planes, favoritos, swipes, solicitudes, métricas del panel y reseñas.
- `coaches.profile_id`: identifica a la persona y se usa en chat, notificaciones y bloqueos.

Identidades disponibles para desarrollar UI:

| Rol | Nombre | profile id | coach id |
|---|---|---|---|
| Estudiante | Jorge Barahona | `10000000-0000-4000-8000-000000000005` | — |
| Coach | Carlos Mendoza | `10000000-0000-4000-8000-000000000002` | `20000000-0000-4000-8000-000000000001` |

`AppDependencies` expone `currentStudentId`, `currentCoachProfileId` y `currentCoachId`. Son identidades de desarrollo; serán reemplazadas por una sesión autenticada.

## 3. Entidades

### Coach

Combina `coaches`, `profiles`, `coach_media`, `coach_certifications` y estadísticas derivadas de `reviews`.

- `id`, `profileId`, `name`
- `specialty` (compatibilidad) y `specialties` (lista hasta 5), `bio` (máx. 300), `experienceYears`
- `certifications` (`CoachCertification`: `name`, `institution`, `year`), `languages`
- `city`, `zone` (ubicación aproximada, nunca dirección exacta), `schedule`, `modality`, `distanceKm`
- `startingPrice`, `currencyCode`, `trialClassAvailable`, `trialClassPrice`
- `isVerified`, `verificationStatus` (`notSubmitted | inReview | verified | rejected`)
- `isAvailable`, `isPaused`, `openMessages`
- `photos` (ordenada; `photos.first` es `coverPhoto`), `shortVideoUrl`
- `rating`, `reviewsCount` derivados; nunca editables directamente
- `recentActivityScore` (`0.0..1.0` para compatibilidad), `gender` (opcional)

### StudentProfile

Perfil editable del estudiante (§6.1, §7.7):

- `userId`, `name`, `goals[]`, `level` (`beginner | intermediate | advanced`)
- `modality` (`online | inPerson | hybrid`), `radiusKm`, `budgetMin`, `budgetMax`, `currencyCode`
- `age`, `gender` (opcional), `city`, `photoUrl`
- `adFree` (flag reservado para futuro plan "Sin anuncios"), `onboardingCompleted`

### CoachProfile y CoachProfileCompletion

Ficha editable del coach (§6.2, §8.1, §8.4):

- `coachId`, `profileId`, `publicName`, `avatarUrl`, `bio` (máx. 300), `experienceYears`
- `specialties[]` (máx. 5), `certifications[]`, `languages[]`
- `modality`, `city`, `zone`, `schedule`, `startingPrice`, `currencyCode`
- `gallery[]` (ordenable; índice 0 = portada, máx. 6), `shortVideoUrl`
- `visible`, `isPaused`, `openMessages`, `verificationStatus`
- `computeCompletion()` calcula `percentage` (0–100), `pendingItems[]` y `isEligibleForFeed`.
- **Regla de publicación en el feed**: un coach solo aparece en discovery cuando `visible == true`, `isPaused == false`, completó pasos 1–3 (identidad, especialidades, bio e idiomas) y tiene al menos **3 fotos** en `gallery`.

### Swipe, SwipeLimits, SwipeResult y RankedCoach

- `Swipe`: `id`, `studentId`, `coachId`, `type` (`like | pass | superInterest`), `sessionId`, `createdAt`.
- `SwipeLimits`: cuenta gratuita con límite de **1 super interés por día** (día UTC con reloj inyectable) y **1 deshacer por sesión**.
- `DiscoveryFilter`: `modality`, `maxDistanceKm`, `specialties`, `minPrice`, `maxPrice`, `minRating`, `gender`, `language`.
- `RankedCoach`: combina `Coach` + `CompatibilityScore` (`score` 0–100 y 2–3 `reasons` legibles).

### Compatibilidad (`computeCompatibility`)

Función pura en `lib/domain/services/compatibility_scorer.dart`:

- **40%** objetivos del estudiante vs. especialidades del coach
- **25%** distancia y modalidad
- **20%** presupuesto vs. tarifa del coach
- **10%** calificación (`rating / 5`)
- **5%** actividad reciente del coach (`recentActivityScore`)

Devuelve puntaje `0..100` y entre 2 y 3 razones legibles (por ejemplo: *"Entrena fuerza como buscas"*, *"A 3 km de ti"*, *"Dentro de tu presupuesto"*).

### Favorite

Clave compuesta `(studentId, coachId)`. No tiene ID propio. Sólo perfiles con rol estudiante pueden crear favoritos.

### ContactRequest

Solicitud de un estudiante a un coach. Estados: `pending`, `accepted`, `declined`, `cancelled`.

Incluye `studentName`, `studentAvatarPath`, `coachName`, `coachAvatarPath`, `isSuperInterest`, `inquiredPlanId`, `inquiredPlanTitle` y `studentGoal` como datos de presentación y filtrado para ambos roles.

- El estudiante crea y puede cancelar una solicitud pendiente.
- El coach lista las solicitudes que recibió y puede aceptar o rechazar una pendiente.
- Aceptar crea o reutiliza la conversación (es el **match**).
- Aceptar o rechazar notifica al estudiante.
- Sólo puede existir una solicitud pendiente por pareja estudiante/coach.

### Conversation y ConversationSummary

`Conversation` representa una conversación entre estudiante y coach. Registra su `origin` (`ConversationOrigin.match` cuando se abrió al aceptar una solicitud de contacto, o `ConversationOrigin.directMessage` cuando se abrió mediante `openDirectConversation` porque el coach activó «Mensajes abiertos» sin requerir match previo). Puede incluir `inquiredPlanId` e `inquiredPlanTitle` cuando se originó en una consulta de plan (§8.3) para mostrar la etiqueta en la cabecera del chat del coach.

### Elegibilidad de reseñas según origen de conversación

- Conversación por `match`: habilita al estudiante a dejar una reseña única al coach.
- Conversación por `directMessage` («Mensajes abiertos»): habilita a reseñar únicamente cuando el coach ya respondió al menos un mensaje dentro de la conversación (evitando reseñas de contactos unidireccionales no atendidos).

`ConversationSummary` es la proyección para una fila de la bandeja de chat de cualquiera de los roles:

- `conversationId`
- `otherProfileId`, `otherDisplayName`, `otherAvatarPath`
- `inquiredPlanId`, `inquiredPlanTitle` (opcionales)
- `lastMessage`
- `unreadCount`
- `updatedAt`

### ChatMessage

- `id`, `conversationId`, `senderId`, `text`, `imageUrl` (opcional), `sentAt`, `readAt`
- El receptor se deduce de la conversación.
- Admite texto (1 a 2000 caracteres), imagen (`imageUrl` subida vía `MediaStorage` en carpeta `chat-media`) o ambos (`caption` opcional de hasta 2000 caracteres).
- Sólo los participantes pueden enviar o marcar mensajes como leídos.
- El contenido es inmutable; únicamente puede fijarse `readAt` una vez.

### QuickReplyTemplate

Plantillas de respuesta rápida guardadas por el coach para agilizar el chat (§8.3):

- `id`, `coachId`, `title` (1..60 caracteres), `body` (1..500 caracteres), `sortOrder`, `createdAt`, `updatedAt`.
- CRUD completo por coach (`QuickReplyRepository`): listar, crear, editar y borrar.

### Plan

Planes de entrenamiento creados por cada coach (§7.4, §8.4):

- Campos base: `id`, `coachId`, `tier` (`start | plus | pro`), `title`, `description`, `price`, `currencyCode`, `isActive`.
- Campos extendidos: `durationWeeks`, `billingPeriod` (`monthly | total`), `modality`, `sessionsPerWeek`, `includes[]`, `targetAudience`, `requirements`, `cancellationPolicy`, `isPopular`, `sortOrder`.
- Reglas de negocio CRUD:
  - **Máximo 5 planes activos por coach**.
  - **Solo un plan "Más popular" por coach** (marcar uno desmarca el anterior automáticamente).
  - No existe pago in-app; el pago se acuerda directamente con el coach.

### CoachDashboardMetrics e InterestedStudent

- `CoachDashboardMetrics`: métricas para rangos `days7 | days30 | days90` (`profileViews`, `interestsReceived`, `matches`, `planInquiries`), cada una con `currentValue`, `previousValue`, `delta` y `deltaPercentage`, más la serie diaria `dailyInterest[]`.
- `InterestedStudent`: proyección enriquecida para la pestaña "Interesados" del coach, ordenada con **super interés primero** y luego por compatibilidad descendente, filtrable por objetivo y por plan consultado.

### Review

Una reseña por pareja `(studentId, coachId)`, calificación de 1 a 5, comentario opcional y respuesta pública opcional del coach (`coachReply`, `repliedAt`). El estudiante sólo puede reseñar a un coach con quien tenga conversación. Crear una reseña notifica al coach y actualiza las estadísticas derivadas que devuelven discovery, detalle y favoritos. El coach puede responder públicamente con `ReviewRepository.replyToReview` (1..1000 caracteres); las reseñas no se pueden borrar.

### AppNotification

Tipos:

- `contactRequestCreated`: para el coach.
- `contactRequestResolved`: para el estudiante.
- `reviewCreated`: para el coach.

Se ordenan de más reciente a más antigua y pueden marcarse como leídas.

### Ad, AdEvent y AdFeedInserter

- Los anuncios se muestran sólo si están activos y dentro de su ventana de fechas.
- `Ad` incluye `advertiserName`, `title`, `body`, `ctaLabel`, `imageUrl`, `mediaType` (`image | video`), `videoDurationSeconds`, `destinationUrl`, `isHouseAd`.
- `AdEvent`: eventos append-only `impression | click | skipped`, con `viewedSeconds` y `feedPosition` opcionales.
- `AdFeedInserter` (servicio puro en `lib/domain/services/ad_feed_inserter.dart`): intercala **1 anuncio cada 7 tarjetas de coach vistas**, nunca en la primera posición, nunca dos seguidos, contando solo coaches, con anuncio de relleno (`defaultHouseAd`) si no hay inventario activo y sin anuncios si `adFree == true`.

### Servicios transversales

- `AnalyticsService`: registra eventos de §11 (`signUp`, `onboardingCompleted`, `swipe`, `matchCreated`, `planViewed`, `planInquired`, `adImpression`, `adClick`, `adSkipped`, `profileViewed`, `accountDeleted`).
- `MediaStorage`: sube archivos (`image | video | document`) y devuelve URL/ruta de almacenamiento (el mock devuelve `local://media/...`).
- `ModerationService`: reportar perfiles/anuncios/mensajes (`reportContent`) y bloquear/desbloquear usuarios (`blockUser`/`unblockUser`). Los coaches o estudiantes bloqueados desaparecen inmediatamente del feed y de "Interesados".
- `PushNotificationService`: registro y revocación de tokens APNs/FCM (mock en memoria sin efectos externos).
- `ConsentService`: almacena consentimiento de datos y publicidad personalizada junto con el estado de ATT (`TrackingAuthorizationStatus`). `canShowPersonalizedAds` solo devuelve `true` si ambos están autorizados.

## 4. Casos de uso para la UI

Todos están disponibles desde `AppDependencies()`.

### Compartidos

- `getCoachDetail`
- `getCoachPlans`, `getPlanDetail`
- `getCoachReviews`
- `getConversation`, `findConversationBetween`, `getConversationSummaries`, `getChatMessages`, `sendChatMessage`, `sendChatImageMessage`, `markChatMessagesRead`, `watchChatMessages`
- `getNotifications`, `getUnreadNotificationCount`, `markNotificationRead`
- `reportContent`, `blockUser`, `unblockUser`, `getBlockedUsers`
- Servicios directos: `adFeedInserter`, `analyticsService`, `mediaStorage`, `moderationService`, `pushNotificationService`, `consentService`

### Estudiante

- `getDiscoveryCoaches`, `getCoachesBySpecialty`
- `getDiscoveryFeed` (`call` para lista ordenada por compatibilidad; `.withAds` para pila con anuncios cada 7 coaches)
- `recordSwipe`, `undoLastSwipe`, `getPassedCoaches`, `resetPassedCoaches`, `getSwipeLimits`
- `getStudentProfile`, `updateStudentProfile`
- `toggleFavorite`, `getFavoriteCoaches`
- `requestContact`, `getMyContactRequests`, `cancelContactRequest`
- `createReview`
- `getActiveAds`, `trackAdEvent`

### Coach

- `getCoachProfile`, `updateCoachProfile`, `reorderCoachGallery`, `setCoachVisibility`, `setCoachPaused`, `getCoachProfileCompletion`, `submitCoachVerification`
- `getAllCoachPlans`, `createCoachPlan`, `updateCoachPlan`, `setPlanActive`, `setPopularPlan`, `reorderCoachPlans`, `deleteCoachPlan`
- `getCoachDashboardMetrics`, `recordCoachProfileView`, `getInterestedStudents`
- `getCoachContactRequests`, `resolveContactRequest` con estado `accepted` o `declined`
- `replyToReview` (responder reseñas públicas; no se pueden borrar)
- `getQuickReplyTemplates`, `createQuickReplyTemplate`, `updateQuickReplyTemplate`, `deleteQuickReplyTemplate`
- Casos compartidos de chat y notificaciones usando `currentCoachProfileId`

## 5. Flujos esperados

### Mapeo Swipe → Favorito → Solicitud → Match

1. El estudiante consume `getDiscoveryFeed.withAds(studentId, sessionId, filter)` para obtener la pila ordenada por compatibilidad, excluyendo coaches ya vistos en la sesión y coaches bloqueados, con 1 anuncio cada 7 coaches.
2. Si el estudiante desliza **"Pasar"** (`SwipeType.pass`), el coach sale del feed de la sesión y pasa a `getPassedCoaches(studentId)` para la acción "Revisar los que pasaste" (`resetPassedCoaches`).
3. Si el estudiante desliza **"Me interesa"** (`SwipeType.like`) o **"Super interés"** (`SwipeType.superInterest`, limitado a 1/día en cuenta gratis), `recordSwipe`:
   - Agrega el coach a `FavoriteRepository` (aparece en Favoritos).
   - Crea una `ContactRequest` en estado `pending` (con `isSuperInterest: true` si aplica), lo que notifica al coach con `contactRequestCreated`.
4. Si el estudiante usa **"Deshacer"** (`undoLastSwipe`, limitado a 1/sesión en cuenta gratis), revierte el último swipe, quita el favorito creado, cancela la solicitud pendiente generada y libera la cuota diaria si fue un super interés.
5. El coach ve al estudiante en `getInterestedStudents` (super interés primero) y ejecuta `resolveContactRequest(..., accepted)` para crear el **match**, abrir la conversación y notificar al estudiante con `contactRequestResolved` (o `declined` para rechazar sin abrir chat).
6. Ambos roles usan `getConversationSummaries`, `sendChatMessage`, `markChatMessagesRead` y `watchChatMessages`.

### Lectura del chat

Al abrir una conversación, la UI ejecuta `markChatMessagesRead` con el profile ID de la sesión y luego consume el historial/stream. El método sólo marca mensajes entrantes pendientes.

## 6. Correspondencia con SQLite y Supabase

| Dominio / Puerto | Tabla / operación en Supabase |
|---|---|
| `CoachRepository` | `coaches` + `profiles` + `coach_media` + `coach_stats` |
| `CoachProfileRepository` | `coaches`, `profiles`, `coach_media`, `coach_certifications`, `coach_verifications` |
| `StudentProfileRepository` | `profiles` + `student_profiles` |
| `SwipeRepository` | `swipes` + coordinación con `favorites` y `contact_requests` |
| `FavoriteRepository` | `favorites` |
| `ContactRequestRepository` | `contact_requests` |
| `ChatRepository` | `conversations` + `messages` (Realtime) |
| `QuickReplyRepository` | `coach_quick_replies` (RLS por `coach_id`) |
| `PlanRepository` | `plans` |
| `ReviewRepository` | `reviews` + join a `profiles` |
| `NotificationRepository` | `notifications` |
| `AdRepository` | `ads` + `ad_events` |
| `CoachAnalyticsRepository` | `coach_profile_views` + RPC `get_coach_dashboard_metrics` |
| `AnalyticsService` | `analytics_events` (o SDK externo) |
| `MediaStorage` | Supabase Storage (`avatars`, `coach-gallery`, `verification-docs`, `chat-media`) |
| `ModerationService` | `moderation_reports` + `blocked_users` |
| `PushNotificationService` | `device_push_tokens` + APNs/FCM |
| `ConsentService` | `user_consents` + estado ATT iOS |

Reglas que deben conservar futuros adaptadores:

- Coaches inactivos, pausados o sin completar pasos 1–3 + >=3 fotos no aparecen en discovery ni reciben solicitudes nuevas.
- Favoritos sólo para estudiantes y de forma idempotente.
- Resolver una solicitud ya resuelta falla.
- Sólo aceptar abre conversación (match).
- Sólo participantes escriben o leen una conversación.
- Una reseña requiere conversación y es única por estudiante/coach.
- Rating y cantidad de reseñas se derivan de los datos actuales.
- Máximo 5 planes activos por coach y un único plan marcado "Más popular".
- Límite gratuito de 1 super interés/día y 1 deshacer/sesión.
- Usuarios bloqueados desaparecen inmediatamente del feed y de la bandeja de interesados.

## 7. Seed y mocks

`seed/seed.sql` conserva el catálogo mínimo reproducible de migraciones. Los mocks en Dart (`lib/infrastructure/datasources/mock/`) conservan todas las identidades del seed y amplían el catálogo para cumplir §12.4:

- **21 coaches** (20 activos elegibles en discovery + 1 inactivo sin verificar: Diego Vargas).
- **13 planes** (incluyendo los 3 niveles de Carlos y Ana más 5 formatos variados: *Plan Fuerza 12 semanas*, *Online Mensual*, *Inicio Express 4 semanas*, *Transformación 16 semanas* y *Sesión suelta*).
- **11 perfiles de estudiantes** (3 del seed + **8 estudiantes interesados** pendientes para Carlos, 2 con super interés y consultas a planes variados).
- **4 anuncios** (**3 activos** + 1 inactivo para validar filtrado), más el anuncio de relleno (*house ad*) en `AdFeedInserter`.
- 3 favoritos base, 1 conversación con 3 mensajes, 1 reseña, 6 notificaciones y 3 eventos publicitarios iniciales.

## 8. Manejo de errores en UI

Los mocks usan:

- `ArgumentError` para parámetros inválidos (rating fuera de 1..5, bio > 300, > 5 especialidades, presupuesto inválido, precio negativo, auto-bloqueo).
- `StateError` para recurso inexistente, participante incorrecto, duplicado, transición no permitida, límite gratuito agotado (super interés diario / deshacer en sesión) o tope de 5 planes activos.
- `SendChatMessage` devuelve `null` para texto vacío o mayor a 2000 caracteres.

La UI debe convertirlos en mensajes para el usuario y no mostrar excepciones crudas.

## 9. Backend remoto (Supabase)

Hay adaptadores para autenticación, repositorios, almacenamiento, analítica, consentimiento y registro de tokens. La entrega efectiva de push, la configuración del servidor y los recorridos completos requieren verificación. La implementación debe:

1. Mantener intactos los modelos y puertos de `lib/domain` salvo cambio de producto explícito.
2. Colocar DTO/mappers fuera del dominio (en `lib/infrastructure/`).
3. Tomar identidad y rol de la sesión autenticada (RLS en Supabase), nunca de IDs confiados al cuerpo de una petición.
4. Implementar autorización por rol (estudiante y coach) mediante Row Level Security.
5. Mantener los mocks seleccionables para desarrollo y pruebas de UI.
6. Replicar las reglas de las migraciones y los efectos de sus triggers.

## 10. Definition of done de la capa mock

- [x] Flujos de estudiante disponibles (discovery con compatibilidad, filtros, swipes, límites diarios/sesión, pasados, favoritos, solicitudes, perfil).
- [x] Flujo de coach disponible (panel con métricas 7/30/90d, interesados con super interés primero, editor de perfil con completitud y regla de >=3 fotos, CRUD de planes con tope de 5 y único popular).
- [x] Inserción de publicidad pura cada 7 tarjetas de coach (`AdFeedInserter`) con house ad y tracking extendido.
- [x] Servicios transversales: analítica, storage, moderación/bloqueos, push y consentimiento/ATT.
- [x] Chat bidireccional, resumen y lectura disponibles.
- [x] Catálogo mock ampliado a §12.4 sin romper identidades del seed.
- [x] Migraciones ejecutables sin `bookings`.
- [x] Análisis estático y pruebas automatizadas en verde.
- [x] Adaptadores Supabase probados contra un servidor local (`test_e2e/`).
- [ ] Verificar el proyecto en la nube, los recorridos de interfaz y los dispositivos.
