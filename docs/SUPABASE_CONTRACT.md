# Contrato Supabase para adaptadores Gymder

Este contrato describe las migraciones `20261129000001` a `20261130000019`. Los IDs son UUID; `profiles.id = auth.uid()` y `coaches.id` es un UUID distinto. Nunca derive el actor de un parámetro del cliente: para los métodos que reciben `studentId`, `profileId`, `userId`, `readerId`, `senderId`, `reporterId` o `blockerId`, compare todo valor no nulo con `currentUser.id` y lance `StateError` si no coincide; para eventos publicitarios y analíticos se permite además null aunque exista sesión. Las funciones usan `auth.uid()`. `coachId` siempre es `coaches.id`. Fechas son UTC ISO-8601. Use RLS con la clave publicable y la sesión actual; nunca utilice una clave de servicio en Flutter.

Un coach activo y visible, cuyo perfil tiene rol `coach` y no está pausado, puede consultarse sin sesión. Un bloqueo en cualquier sentido oculta perfiles, catálogo, solicitudes, conversaciones y mensajes entre las partes. Los buckets públicos `avatars` y `coach-gallery` sirven sus URLs públicas a cualquiera que las conozca, incluso después de un bloqueo; no poner contenido privado en ellos. Respuestas vacías de RLS no distinguen inexistencia de falta de permiso: métodos obligatorios deben transformar cero filas en `StateError`; métodos que retornan nullable pueden devolver null. `profiles.role` es el rol actual y se puede actualizar sin borrar el otro perfil. El cliente debe paginar consultas de listado cuando superen el máximo de PostgREST; utilice siempre un desempate por `id`.

## Mapeos y errores

- `Coach`: `coaches` + `profiles` (`coaches.profile_id=profiles.id`), `coach_media` ordenado por `sort_order,id`, `coach_certifications` por `sort_order,id` y `coach_stats` (`rating,reviews_count`); `status=active` es disponible; `visible` y `is_paused` se comprueban en el feed. `verificationStatus`: sin fila en `coach_verifications` = `notSubmitted`, `in_review` = `inReview`, `verified` = `verified`, `rejected` = `rejected`; las filas de verificación solo son visibles al dueño, y el catálogo público puede usar `coaches.is_verified` para `verified` y, en otro caso, `notSubmitted`. Los coaches demo se dejan sin verificación aunque el mock muestra algunos verificados: solo administración puede verificar. `distanceKm=null` si no existe fuente de ubicación; `recentActivityScore=1` como valor por defecto del modelo. `CoachProfile.publicName=profiles.full_name`, `avatarUrl=profiles.avatar_path`, `gallery=coach_media.image_url`.
- `StudentProfile`: `student_profiles` + `profiles.full_name`; `userId=user_id`; `adFree=ad_free` (solo servidor); `photoUrl=photo_url`. Cuando una consulta de estudiante ajeno no devuelve fila, retorne null.
- `Plan`: nombres snake_case de las columnas de `plans`; `isActive = status == active`. `includes` es array de texto, `billing_period` es `monthly|total`. `tier` es `start|plus|pro`; modalidad `inPerson` ↔ `in_person`.
- `ContactRequest`: columnas de `contact_requests`, más nombres y avatar desde `profiles` y coach; el `conversationId` se consulta por `(student_id,coach_id)` cuando existe. `inquired_plan_title` es una instantánea, no una unión obligatoria.
- `Conversation`: columnas de `conversations`, `origin` `match|direct_message` ↔ `match|directMessage`; `ChatMessage.text=messages.body`, `imageUrl=image_url`, `sentAt=created_at`. La persona opuesta es `student_id` si el lector es el coach; si no, `coaches.profile_id`.
- `Review`: columnas de `reviews`, `studentName=profiles.full_name`; `coachReply=coach_reply`, `repliedAt=replied_at`. `Notification.type=notification_type`, fechas y referencias directas. `Ad`: columnas de `ads`; `isActive=status=active`, `media_type=image|video`.
- Enums compuestos Dart en snake_case: `superInterest=super_interest`, `coachProfile=coach_profile`, `studentProfile=student_profile`, `inappropriateContent=inappropriate_content`, `fakeProfile=fake_profile`, `misleadingAd=misleading_ad`, `notDetermined=not_determined`, y eventos de analítica análogamente (`signUp=sign_up`, etc.).
- `P0001` con `plan_limit_reached`, `super_interest_limit`, `undo_limit`, `coach_unavailable`, `direct_chat_unavailable`, `accepted_request_required`, `blocked_pair`, `coach_not_owned`, `plan_not_found`, `review_not_found`, `authentication_required`, `profile_not_found` o `invalid_contact_participants` → `StateError`. `22023` con `invalid_swipe`, `invalid_session`, `invalid_review_reply`, `verification_documents_required`, `invalid_document_path` o `invalid_dashboard_range`, `invalid_report_target`, `invalid_gallery`, `invalid_public_name` → `ArgumentError`; `P0001` con `gallery_limit_reached` también → `ArgumentError`. `23505` en `uq_reviews_student_coach` o `uq_contact_requests_pending_pair` → `StateError`; en otra clave duplicada de un recurso → `StateError`. `23514` en `ck_*`, `plans_title_check`, `plans_price_check`, rating o presupuesto → `ArgumentError`; `invalid_inquired_plan` también → `ArgumentError`. Errores `22P02`, `22003`, `23502` derivados de parámetros inválidos → `ArgumentError`. `42501` (RLS/privilegios), `23503` (recurso inexistente), o cero filas en modificación que exige un recurso → `StateError`. Para otros códigos conserve el error original; no clasifique todos los `P0001` o `23505` sin leer el mensaje o constraint. Valide en Dart antes de enviar, sobre todo nombre vacío, rating 1–5, precio ≥0, duración >0, sesiones ≥0, bio ≤300, especialidades ≤5, reply 1–1000, presupuesto, auto-bloqueo e identidad.
- La respuesta de PostgREST contiene `code`, `message`, `details`, `hint`; el nombre de constraint puede venir en `message` o `details`. Los nombres de constraints inline que PostgreSQL crea automáticamente se comprueban en el esquema si el servidor los presenta. No convierta indiscriminadamente errores de red a `StateError`.

En consultas con `single`/`maybeSingle`, `supabase_flutter` puede entregar el estado HTTP como código y el JSON de PostgREST como mensaje; los adaptadores recuperan el código real con `postgrestError` antes de traducirlo. `PGRST116` (cero filas) es `StateError`.

## CoachRepository

- `getDiscoveryCoaches`: SELECT `coaches` visibles por RLS, `status=active`, `visible=true`, `is_paused=false`; obtener las relaciones indicadas arriba y ordenar `id` ascendente para estabilidad. No aplicar `computeCompletion().isEligibleForFeed`: el mock solo filtra disponibilidad y pausa. RLS además exige que el coach sea visible, su perfil tenga rol coach y no exista bloqueo, por decisión de producto; el servidor no calcula distancia.
- `getCoachById(id)`: igual con `id=...`, `maybeSingle()`. A diferencia del mock, RLS oculta fichas inactivas u ocultas a terceros y a usuarios bloqueados; el dueño puede leer la suya.
- `getCoachesBySpecialty(specialty)`: leer catálogo como arriba y filtrar `specialty` o cualquier elemento de `specialties` con coincidencia parcial sin distinguir mayúsculas; solo activos y no pausados, orden por `id`.

## CoachProfileRepository

- `getCoachIdForProfile(profileId)`: SELECT `coaches.id` WHERE `profile_id=profileId`, `maybeSingle`.
- `ensureCoachProfile(profileId,displayName,city)`: comprobar identidad, actualizar `profiles.full_name`, insertar `coaches(profile_id,city,visible=false)` con upsert por `profile_id` sin sobrescribir una fila existente, luego SELECT `id`; el perfil debe estar en rol `coach` antes de crearla.
- `getCoachProfile(coachId)`: SELECT relaciones descritas y `coach_verifications` propio; devolver null si no existe o RLS oculta.
- `updateCoachProfile(profile)`: RPC `save_coach_profile(p_coach_id,p_profile)`, con JSON completo `public_name,avatar_url,bio,experience_years,specialties,languages,modality,city,zone,schedule,starting_price,currency_code,short_video_url,visible,is_paused,open_messages,certifications, gallery`; `certifications` es array de objetos `{name,institution,year}` y `gallery` array de URLs públicas HTTP(S). Reemplaza atómicamente el perfil, las certificaciones y la galería; el servidor no acepta estado de verificación desde el cliente. Devuelve `coaches`; recargar el perfil completo.
- `reorderGallery(coachId,orderedUrls)`: RPC `replace_coach_gallery(p_coach_id,p_gallery)` con array de hasta seis URLs; reemplazo atómico. `setVisibility` y `setPaused`: UPDATE `visible` o `is_paused`, respectivamente, por `id`; recargar el perfil. `getProfileCompletion`: cargar y llamar `computeCompletion()` en Dart.
- `submitVerification`: RPC `submit_coach_verification(p_coach_id,p_id_document_path,p_certification_document_path)`; los controladores pasan `upload.url=storage://verification-docs/<uid>/<nombre>`: el adaptador debe validar y quitar exactamente el prefijo `storage://verification-docs/` para enviar ambos paths relativos, que deben empezar con `<auth.uid()>/`; devuelve fila con `status=in_review`. Después recargar perfil. Estado de revisión solo lo cambia el servidor.
- `deleteCoachProfile`: DELETE `coaches` WHERE `id=coachId AND profile_id=auth.uid()`; es idempotente, cascadas eliminan hijos. `onProfileChanged`: escuchar `coaches` por Realtime; emitir IDs de eventos visibles, y volver a consultar tras reconectar.

## StudentProfileRepository

- `getStudentProfile(userId)`: SELECT `student_profiles` WHERE `user_id=userId`, unir perfil para nombre; `maybeSingle`. El dueño y coaches con una solicitud no bloqueada pueden leerlo.
- `updateStudentProfile(profile)`: verificar `profile.userId`; actualizar `profiles.full_name` si se proporcionó y UPSERT `student_profiles` por `user_id`, con `goals,level,modality,radius_km,budget_min,budget_max,currency_code,age,gender,city,photo_url,onboarding_completed`. No enviar `ad_free` ni `updated_at`; recargar.

## PlanRepository

- `getCoachPlans`: SELECT `plans` WHERE `coach_id=coachId AND status=active`, orden `sort_order`, `tier`, `id` ascendente. `getAllCoachPlans`: igual sin filtro de estado, accesible al dueño. `getPlanById`: WHERE `id`, `maybeSingle`.
- `createPlan` y `updatePlan`: RPC `save_plan(p_coach_id,p_plan,p_plan_id)`; para crear `p_plan_id=null`, para editar el UUID. `p_plan` contiene `tier,title,description,price,currency_code,status,is_popular,duration_weeks,billing_period,modality,sessions_per_week,includes,target_audience,requirements,cancellation_policy,sort_order`. Envíe la entidad completa: es reemplazo, no patch. Devuelve fila `plans`. Al crear con `sort_order=0` el servidor asigna el orden siguiente si ya hay planes. En una transacción valida el tope y sustituye el popular; un plan inactivo también puede ser popular. Un máximo de cinco activos se aplica con bloqueo por coach.
- `setPlanActive`: UPDATE `status=active|inactive` por `id` y `coach_id`, SELECT la fila; el trigger aplica el límite. `setPopularPlan`: RPC `set_popular_plan(p_coach_id,p_plan_id)`. `reorderPlans`: UPDATE `sort_order` por cada `id` y `coach_id`, índice de la lista; IDs inexistentes se ignoran; no es atómico.
- `deletePlan`: DELETE por `id,coach_id`, SELECT el ID borrado; cero filas → `StateError`. `deleteAllCoachPlans`: DELETE por `coach_id`, idempotente.

## FavoriteRepository

- `addFavorite`: INSERT `favorites(profile_id=auth.uid(),coach_id)`; para idempotencia use upsert con conflicto `profile_id,coach_id` y `ignoreDuplicates=true`.
- `removeFavorite`: DELETE por esos dos campos, idempotente. `isFavorite`: SELECT clave por esos campos, existencia. `getFavoriteCoaches`: SELECT favoritos propios ORDER BY `created_at DESC,coach_id`, y resolver cada coach visible con el mapeo de catálogo.

## ContactRequestRepository

- `createRequest`: INSERT `contact_requests(student_id=auth.uid(),coach_id,message,is_super_interest,inquired_plan_id,inquired_plan_title,student_goal)`, SELECT fila. `inquired_plan_id`, si existe, debe pertenecer al coach. El estado empieza en `pending` y la fecha de resolución la genera el servidor. Cuando `isSuperInterest=true`, enviar igualmente INSERT directo con `is_super_interest=true`: un trigger reserva de forma atómica el mismo cupo de un super interés por día UTC usado por `recordSwipe`; `P0001/super_interest_limit` → `StateError`. Cancelar o borrar una solicitud creada directamente no devuelve ese cupo. Esta limitación compartida es una decisión de servidor adicional al mock de solicitudes.
- `getStudentRequests`: SELECT por `student_id` propio; `getCoachRequests`: SELECT por `coach_id`; ambos ORDER BY `created_at DESC,id DESC` y enriquecer según mapeos.
- `resolveRequest`: validar `accepted|declined` o `ArgumentError`; UPDATE `status` WHERE `id=requestId,coach_id=coachId,status=pending`, SELECT fila; cero filas → `StateError`. `cancelRequest`: UPDATE `status=cancelled` WHERE `id=requestId,student_id=auth.uid(),status=pending`, SELECT fila; cero → `StateError`. Trigger asigna `resolved_at`, notifica y abre/reutiliza conversación al aceptar. Un directo anterior conserva `origin=direct_message`.
- `deleteRequestsForCoach`: RPC `delete_coach_requests(p_coach_id)`, idempotente y solo dueño.

## ChatRepository

- `getConversations(studentId)`: SELECT `conversations` WHERE `student_id=auth.uid()` ORDER BY `created_at DESC,id DESC`. `getConversation(conversationId,readerId)`: comprobar identidad del lector si se proporciona, SELECT por `id`, `maybeSingle`. `findConversationBetween`: la sesión debe ser ese estudiante o el dueño de ese coach (las pantallas del coach también lo llaman; RLS limita las filas), SELECT por `student_id,coach_id`, `maybeSingle`.
- `openDirectConversation`: RPC `open_direct_conversation(p_coach_id,p_inquired_plan_id,p_inquired_plan_title)`; valida `open_messages`, disponibilidad y bloqueo, crea o reutiliza fila y devuelve `conversations`. Un chat directo no permite reseñar sin solicitud aceptada.
- `getConversationSummaries(profileId)`: SELECT conversaciones visibles donde estudiante = actor o coach pertenece al actor; para cada una, obtener perfil opuesto, plan y SELECT `messages` ORDER BY `created_at DESC,id DESC` LIMIT 1; COUNT donde `sender_id != auth.uid()` y `read_at IS NULL`. `updatedAt` es fecha del último mensaje o `conversations.created_at`; ordenar descendente por ella y `conversationId`.
- `getMessages`: comprobar `readerId` si existe, verificar SELECT de conversación y lanzar `StateError` si no está visible; SELECT `messages` WHERE `conversation_id` ORDER BY `created_at,id` ascendente. `sendMessage`: validar sender y contenido, INSERT `messages(conversation_id,sender_id=auth.uid(),body,image_url)`, SELECT fila; servidor asigna ID y fecha. Texto vacío requiere imagen no vacía. Para imágenes enviar y almacenar exactamente `storage://chat-media/<sender uid>/<nombre>` y devolver en `ChatMessage.imageUrl` una URL firmada HTTPS de 60 segundos, también en los resultados de lectura, resumen y stream; no escribir la URL firmada en `messages.image_url`. `markMessagesAsRead`: UPDATE `read_at` con hora UTC actual WHERE `conversation_id`, `sender_id != auth.uid()`, `read_at IS NULL`; solicitar IDs retornados y contar. Leer nuevamente no altera marcas.
- `watchMessages`: emitir lista inicial con `getMessages`, suscribirse a cambios Postgres de `public.messages` filtrados por `conversation_id`, y recargar la lista tras cada evento y reconexión. `deleteConversationsForCoach`: RPC `delete_coach_conversations(p_coach_id)`. `onConversationsChanged`: eventos de `public.conversations`; recargar en reconexión. Realtime publica tablas, pero el servicio no fue probado localmente.

## ReviewRepository

- `getCoachReviews`: SELECT `reviews` WHERE `coach_id` ORDER BY `created_at DESC,id DESC`, resolver `profiles.full_name` del autor.
- `createReview`: INSERT `reviews(student_id=auth.uid(),coach_id,rating,comment)` y SELECT; debe existir al menos una `contact_requests.status=accepted` del par. Duplicado → `StateError`.
- `replyToReview`: RPC `reply_to_review(p_review_id,p_reply)`; comprobar que la fila devuelta tiene `coach_id` esperado. No hay DELETE de reseñas para clientes.

## QuickReplyRepository

- `getTemplates`: SELECT `coach_quick_replies` WHERE `coach_id`, ORDER BY `sort_order,created_at,id` ascendente.
- `createTemplate`: SELECT el máximo `sort_order` del coach e INSERT `coach_id,title,body,sort_order` con máximo + 1 (o 0 sin filas), con texto recortado; validación 1–60 y 1–500 caracteres. `updateTemplate`: UPDATE `title,body` por `id,coach_id`, SELECT fila. `deleteTemplate`: DELETE por `id,coach_id`, exigir fila. `deleteAllTemplates`: DELETE por `coach_id`, idempotente. Servidor asigna ID y fechas.

## NotificationRepository

- `getNotifications`: SELECT `notifications` WHERE `recipient_id=auth.uid()` ORDER BY `created_at DESC,id DESC`. `getUnreadCount`: COUNT mismas condiciones y `read_at IS NULL`. `markAsRead`: UPDATE `read_at` WHERE `id,recipient_id=auth.uid(),read_at IS NULL`; si no se modifica, consultar para diferenciar ya leída de inexistente si la interfaz lo necesita. Inserciones son solo triggers.

## AdRepository

- `getActiveAds`: SELECT `ads` WHERE `status=active` y `(starts_at IS NULL OR starts_at<=now)` y `(ends_at IS NULL OR ends_at>now)`, ORDER BY `id`; RLS también aplica ventana.
- `trackEvent`: INSERT `ad_events(ad_id,profile_id,event_type,viewed_seconds,feed_position)`; `profile_id` debe enviarse exactamente como lo recibió el método: null permanece null incluso con sesión, o el ID propio; un ID diferente al de la sesión es `StateError` y un usuario anónimo solo puede enviar null; `event_type=impression|click|skipped`. No UPDATE ni DELETE.

## SwipeRepository

- `recordSwipe`: RPC `record_swipe(p_coach_id,p_type,p_session_id,p_message,p_inquired_plan_id,p_inquired_plan_title)`; validar `studentId`, `p_type=like|pass|super_interest`. Devuelve JSON `{swipe,contact_request,is_match,limits}`. La operación serializa por perfil y crea favorito y solicitud cuando corresponda; reutiliza solicitud aceptada antes de pendiente. Si ya existe pendiente o aceptada, un swipe super consume el cupo pero no modifica `is_super_interest` ni el mensaje de esa solicitud, igual que el mock; `is_match` solo es true para la aceptada. El cupo es compartido con solicitudes super directas, a diferencia del mock que solo cuenta swipes; también se conserva al borrar solicitudes o cambiar de sesión y se libera únicamente al deshacer el swipe que lo reservó. `limits` tiene `super_interests_used_today,undos_used_in_session,has_undoable_swipe`; el día es UTC.
- `undoLastSwipe`: RPC `undo_last_swipe(p_session_id)`, devuelve fila o null; cancela solo la solicitud que creó el swipe si sigue pendiente y elimina solo el favorito que creó. 1 deshacer por sesión; si no había swipe no consume el límite.
- `getSessionSwipes`: SELECT `swipes` propios por `session_id` ORDER BY `created_at,id` ascendente. `getSeenCoachIds`: SELECT propios, incluir todos en sesión y `like|super_interest` de sesiones anteriores; conjunto de `coach_id`.
- `getPassedCoaches`: SELECT swipes propios ORDER BY `created_at DESC,id DESC`, conservar el último por coach cuyo tipo sea `pass`, resolver coach visible y disponible en ese orden. `resetPassedCoaches`: RPC `reset_passed_coaches()`; elimina todos los `pass` propios. `getSwipeLimits`: RPC `get_swipe_limits(p_session_id)` con los tres campos descritos.

## CoachAnalyticsRepository

- `recordProfileView`: INSERT `coach_profile_views(coach_id,viewer_id)`; viewer es auth.uid() o null anónimo.
- `getDashboardMetrics`: RPC `get_coach_dashboard_metrics(p_coach_id,p_range_days)` con 7, 30 o 90; devuelve JSON `profile_views`, `interests_received`, `matches`, `plan_inquiries`, cada uno `{current,previous}`, y `daily_interest` array `{date,count}`. Periodos por día UTC, actual incluye hoy, previo contiguo; sin datos artificiales de mock. Solo dueño, excluye relaciones bloqueadas.
- `get_interested_students(p_coach_id)` es un RPC auxiliar opcional para la vista: devuelve `request_id,student_id,student_name,student_avatar_path,age,goals,level,modality,budget_min,budget_max,currency_code,is_super_interest,inquired_plan_id,inquired_plan_title,student_goal,status,created_at` ordenados por `created_at DESC,id DESC`, únicamente al dueño y sin bloqueados. El caso de uso también puede llamar `getCoachRequests` y `getStudentProfile` para obtener los datos y ordenar compatibilidad en Dart.

## MediaStorage

`uploadMedia`: comprobar `ownerId=auth.uid()`, bytes no vacíos y nombre saneado; generar un nombre único para evitar reemplazos accidentales. `MediaUploadResult.storagePath` es siempre `<bucket>/<uid>/<nombre>`. La ruta se escoge exclusivamente con `folder`:

- `avatars` y `general` → bucket público `avatars`, objeto `<uid>/<nombre>`; `coach-gallery` → bucket público `coach-gallery`, objeto `<uid>/<nombre>`. `MediaUploadResult.url` es la URL pública HTTP(S) estable de Storage (`getPublicUrl(objectName)`), y esa URL se guarda en `profiles.avatar_path`, `student_profiles.photo_url`, `coach_media.image_url` o `coaches.short_video_url`.
- `verification-docs` y `chat-media` → buckets privados homónimos, objeto `<uid>/<nombre>`; `MediaUploadResult.url` es exactamente `storage://<bucket>/<uid>/<nombre>`, no una URL firmada. En chat se guarda esa referencia literalmente en `messages.image_url`. No se requiere ni se pasa ID de conversación a `uploadMedia`.

En `deleteMedia(storagePath)`, separar la primera barra en bucket y object-name y llamar `storage.from(bucket).remove([objectName])`; `resolveLocalBytes` devuelve null. `resolveDisplayUrl` conserva HTTP(S) y para una referencia `storage://` valida bucket y ruta y pide una URL firmada con vencimiento de 60 segundos usando la sesión actual. El uploader puede leer y borrar su objeto de chat antes de enviarlo y después de un bloqueo. Otro usuario solo puede leerlo si participa en una conversación sin bloqueo con un mensaje que contiene exactamente la referencia y cuyo `sender_id` coincide con el UID del path; una referencia forjada por otro remitente no concede acceso. Una URL firmada puede funcionar hasta expirar tras un bloqueo.

Límites del bucket: `avatars` y `chat-media` 10 MiB, `verification-docs` 20 MiB, `coach-gallery` 50 MiB (el máximo global configurado); informe al usuario si el archivo supera el límite. Los cuatro aceptan JPEG, PNG, WebP, HEIC y HEIF; avatares y chat también GIF; galería además GIF, MP4, QuickTime/MOV, WebM y 3GPP; documentos además PDF. El picker de video limita la duración a 30 segundos; Storage limita tamaño y MIME, no duración. Enviar el MIME correcto según el archivo; tipos no listados fallan. Estas restricciones son del servidor, además de las validaciones del selector.

## ModerationService

- `reportContent`: validar actor y no auto-reporte, INSERT `moderation_reports(reporter_id,target_id,target_type,reason,details)` y SELECT fila; el servidor comprueba que el objetivo exista y sea visible para el actor. `getReportsByUser`: SELECT por `reporter_id=auth.uid()` ORDER BY `created_at DESC,id DESC`.
- `blockUser`: INSERT `blocked_users(blocker_id=auth.uid(),blocked_id)` con conflicto ignorado; IDs son `profiles.id`, resolver primero `coaches.profile_id` si se recibió un coach. Auto-bloqueo → `ArgumentError`. `unblockUser`: DELETE por par, idempotente. `getBlockedUserIds`: SELECT `blocked_id` WHERE `blocker_id=auth.uid()`. `getMutuallyBlockedUserIds`: RPC `get_mutual_blocks()` devuelve filas `{profile_id}` de ambos sentidos. `isBlocked`: existencia en lista propia; `isBlockedBetween`: uno de los dos IDs debe ser el actor, consultar `get_mutual_blocks` para el otro. `onBlocksChanged`: emitir tras cambios propios y refrescar RPC al reconectar/volver a primer plano; los bloqueos entrantes no son necesariamente visibles como eventos RLS.

Un coach bloqueado deja de ser visible, así que su `coaches.id` se traduce con el RPC `blocked_coach_profile(p_coach_id)`, que solo responde a quien es parte del bloqueo. Una ficha sin moneda se lee con `BOB`.

## ConsentService

- `getConsent`: SELECT `user_consents` por `user_id=auth.uid()`; si no hay fila, crear en memoria valores false, `notDetermined`, versión vacía. `updateConsent`: UPSERT por `user_id` con `data_processing_accepted,personalized_ads_accepted,tracking_status,policy_version`, mezclando campos omitidos con estado actual; devolver fila. `canShowPersonalizedAds`: solo si consentimiento personalizado y `tracking_status=authorized`. `clearConsent`: DELETE propia, idempotente. ATT se obtiene por plataforma; el servidor no puede verificarlo.

## AnalyticsService

- `track`: INSERT `analytics_events(user_id,name,properties)` con `user_id` exactamente igual al argumento: null permanece null incluso con sesión, un ID no nulo debe ser el de la sesión y otro ID es `StateError`; un usuario anónimo solo puede enviar null; evento snake_case y objeto JSON; tiempo lo genera servidor. `getTrackedEvents`: SELECT propios por `user_id=auth.uid()` ORDER BY `created_at,id`; los anónimos no pueden leer eventos. No hay UPDATE/DELETE de cliente.

## PushNotificationService

- `registerToken`: UPSERT `device_push_tokens(user_id=auth.uid(),token,platform)` ON CONFLICT `(user_id,token)` actualizando `platform`; `updated_at` lo asigna trigger. `unregisterToken`: DELETE por actor y token. `getRegisteredToken`: SELECT `token` WHERE `user_id=auth.uid()` ORDER BY `updated_at DESC,token` LIMIT 1. Este contrato registra tokens; no implementa envío APNs/FCM.

## AuthRepository.deleteAccount

Llamar `supabase.functions.invoke('delete-account', method: HttpMethod.post)` con la sesión vigente y sin ID en el body; el SDK envía el bearer. La función valida el JWT consultando Auth `/user`, enumera los objetos de la cuenta mediante `my_account_storage_objects()` con ese mismo JWT, los borra con credenciales exclusivas del servidor y llama a Admin delete para el usuario verificado. La operación de almacenamiento y Auth no es transaccional: un error deja la cuenta y puede haber borrado algunos objetos; reintentar. Al recibir 204, cerrar sesión y limpiar estado local. Responde a `OPTIONS` sin autenticación con CORS y añade las cabeceras CORS también a respuestas exitosas y de error. Respuesta 401 → sesión inválida; 500 → error remoto. Se comprobó el manejador de CORS con respuestas simuladas en Node; la función no se ha desplegado ni ejecutado en el runtime Edge.

## Verificación y despliegue posterior

`bash supabase/tests/local_stack.sh` usa exclusivamente imágenes ya instaladas con `--pull=never`, crea una red y contenedores efímeros terminados en `_gymder`, genera credenciales temporales, aplica todas las migraciones desde cero, ejecuta seed dos veces, pruebas SQL, pruebas CORS sin red y pruebas de concurrencia de planes y super intereses, y limpia su propia infraestructura. No usa `supabase start`, `supabase db reset` ni `supabase test db`. El stack de CLI, servicio Realtime y runtime de la Edge Function no se han ejercitado. Para aplicar al proyecto remoto, el usuario deberá revisar y ejecutar por su cuenta los comandos de despliegue Supabase apropiados tras configurar su proyecto; no se han ejecutado comandos contra la nube.

Después de revisar el destino y obtener autorización para modificarlo, desde el directorio del proyecto el usuario puede ejecutar, sustituyendo el marcador por su referencia real:

```sh
supabase link --project-ref <PROJECT_REF>
supabase db push --remote
supabase functions deploy delete-account
supabase db query --remote --file supabase/seed.sql
```

El enlace requiere acceso y credenciales del usuario. `db push` aplica las migraciones pendientes y no ejecuta el seed; el último comando ejecuta `seed.sql` en el proyecto remoto enlazado. El seed crea cuentas demo sin contraseña y actualiza las cuatro fichas demo, por lo que debe revisarse antes de aplicarlo a producción. La función debe conservar la verificación JWT y los valores de configuración proporcionados por Supabase al runtime; no se debe poner ninguna clave en Flutter ni en el repositorio.
