# Revisión cruzada · App del Estudiante, Autenticación y UI Kit

Auditoría de solo lectura sobre la rama integrada `app/final` enfocada en:
- `lib/features/student/**`
- `lib/app/**` (router, shells, auth, sesión)
- `lib/ui/**` y `lib/core/theme/**`
- `lib/domain/auth/**` y `lib/infrastructure/auth/**`

Referencias contrastadas: `design/PROMPT.md` (§2–§3, §5–§7, §9, §11), `design/prototipo/index.html`, `DATA.md` y `docs/IOS_RELEASE.md`.

---

## Resumen ejecutivo

| Severidad | Cantidad |
|---|---:|
| **Crítico** | 5 |
| **Importante** | 13 |
| **Menor** | 11 |
| **Total** | **29** |

- **Estado base de verificación:** `flutter analyze` limpio (0 issues) y 265 tests existentes en verde.
- **Pruebas de caracterización añadidas:** `test/review/student_auth_review_test.dart` (8 pruebas que reproducen de forma determinista los principales bugs reales sin modificar código ajeno; suite total en verde).

---

## Resultado de la corrección

Se ejecutaron las ocho pruebas de caracterización en la rama base y reprodujeron el comportamiento descrito. Se trasladaron a `test/features/student/student_auth_regression_test.dart` y ahora verifican el comportamiento corregido. Los hallazgos y la matriz conservan la evidencia de la revisión inicial.

- `flutter analyze` sin incidencias.
- `flutter test` con 291 pruebas en verde.

| Hallazgo | Estado |
|---|---|
| C1 | corregido (commit `737a430`) |
| C2 | corregido (commit `737a430`) |
| C3 | corregido (commit `db6ae12`) |
| C4 | corregido (commit `8150ae6`) |
| C5 | corregido (commit `db6ae12`) |
| I1 | corregido (commit `db6ae12`) |
| I2 | corregido (commit `db6ae12`) |
| I3 | corregido (commit `db6ae12`) |
| I4 | corregido (commit `8150ae6`) |
| I5 | corregido (commit `3faff6b`) |
| I6 | corregido (commit `8150ae6`) |
| I7 | corregido (commit `7e6f4e9`) |
| I8 | corregido (commit `8150ae6`) |
| I9 | corregido (commit `737a430`) |
| I10 | pendiente de Supabase (aprovisionamiento de rol en OAuth y sincronización del perfil remoto) |
| I11 | corregido (commit `d9fa269`) |
| I12 | corregido (commit `4548cb3`) |
| I13 | pendiente de Supabase (aplicación remota de la privacidad de mensajes y borrado de cuenta) |
| M1 | corregido (commit `4548cb3`) |
| M2 | corregido (commit `737a430`) |
| M3 | corregido (commit `db6ae12`) |
| M4 | corregido (commit `db6ae12`) |
| M5 | corregido (commit `db6ae12`) |
| M6 | corregido (commit `26ea8f2`) |
| M7 | corregido (commit `8150ae6`) |
| M8 | corregido (commit `737a430`) |
| M9 | corregido (commit `db6ae12`) |
| M10 | corregido (commit `737a430`) |
| M11 | corregido (commit `4548cb3`) |

La solicitud del permiso ATT se verificó con un adaptador inyectado. La prueba del diálogo nativo requiere Xcode completo y un dispositivo iOS. El entorno tiene seleccionado Command Line Tools y `NSUserTrackingUsageDescription` ya está declarado en `ios/Runner/Info.plist`. [Documentación de App Tracking Transparency](https://developer.apple.com/documentation/apptrackingtransparency)

---

## Hallazgos Críticos

### C1 · Identidad de sesión desconectada en `Mensajes` y `ChatPage` (bloquea el chat para usuarios registrados)
- **Archivo y líneas:** `lib/app/app_router.dart:77-81`, `lib/app/app_router.dart:118-134`, `lib/app/app_router.dart:155-165`
- **Qué pasa:** El router instancia `const MessagesTab(role: UserRole.student)` (y `UserRole.coach`) y `ChatPage(conversationId: id, role: ..., initialDraft: intent?.draft)` **sin pasar `profileId`** (el `user.id` de `SessionController`), ni `preferences: context.read<AppPreferences>()`, ni `inquiredPlanTitle`, ni una `ValueKey(user.id)` para recrear `MessagesTab` al cambiar de cuenta. Ambos widgets caen a `deps.currentStudentId` (`Jorge Barahona`). Para cualquier estudiante recién registrado (`id = 'local-...'`), `MessagesTab` muestra las conversaciones de Jorge y, al abrir su propio match en `ChatPage`, `MockChatRepository` rechaza la lectura y el envío (`El lector/remitente no pertenece a esta conversación`), además de mostrar `"Conversación"` en lugar del nombre del coach.
- **Cómo reproducirlo:** Registrar una cuenta nueva de estudiante → completar verificación/onboarding → aceptar una solicitud con un coach → pulsar `"Enviar mensaje"` desde la pantalla de Match (o abrir la pestaña `"Mensajes"`) → intentar enviar un texto. El envío falla con `"No pudimos enviar el mensaje. Toca Reintentar."`. Reproducido en `test/review/student_auth_review_test.dart`.
- **Arreglo propuesto:** En `app_router.dart`, envolver `MessagesTab` y `ChatPage` leyendo `SessionController` y `AppPreferences`: pasar `key: ValueKey(user.id)`, `profileId: user.id`, `preferences: context.read<AppPreferences>()` y, en `ChatPage`, además `inquiredPlanTitle` cuando provenga de `StudentChatIntent`.
- Verificación en la corrección. Una cuenta recién registrada envía mensajes con su propio ID y ve al coach en su bandeja. Se comprueba la instancia de preferencias y la clave depende del perfil.
- Estado: corregido (commit `737a430`)

### C2 · "Contactar" con coaches de mensajes abiertos y "Consultar este plan" sin match abren una pantalla placeholder
- **Archivo y líneas:** `lib/features/student/student_actions.dart:46-93`, `lib/app/app_router.dart:124-126`, `lib/features/student/student_chat_placeholder.dart:6-36`
- **Qué pasa:** Cuando un estudiante pulsa `"Contactar"` en un coach con `openMessages == true` (sin match previo) o `"Consultar este plan"` en `StudentPlanDetailPage`, `studentChatIntent()` genera un ID sintético `'solicitud-${pending.id}'` y el router abre `StudentChatPlaceholderPage` (`// TODO(integracion): reemplazar por el chat de Mensajes.`). Esto contradice §7.3, §7.4 y §7.6 (que habilitan chat directo si `openMessages == true` y pre-llenan el borrador del plan) y descarta el texto pre-llenado (`draft`).
- **Cómo reproducirlo:** Abrir el detalle de un coach con `openMessages == true` sin conversación previa y pulsar `"Contactar"`, o pulsar `"Consultar este plan"` sin match previo. Aparece `"Solicitud enviada"` en `StudentChatPlaceholderPage` en lugar de `ChatPage`. Reproducido en `test/review/student_auth_review_test.dart`.
- **Arreglo propuesto:** Exponer en `ChatRepository` / casos de uso la apertura de conversación directa para coaches con `openMessages == true` (conservando `inquiredPlanId`/`inquiredPlanTitle`) y eliminar `StudentChatPlaceholderPage`; para coaches sin `openMessages` ni match, mostrar confirmación clara de solicitud enviada con el mensaje de consulta guardado en la `ContactRequest` (sin redirigir a una ruta `/chat/solicitud-...` falsa).
- Verificación en la corrección. Se comprobó el chat real de contacto directo y el borrador y título al consultar desde un chat existente. Sin match y con mensajes cerrados, la solicitud nueva guarda el texto y el plan. Si ya hay una solicitud pendiente, se conserva el borrador localmente para abrirlo desde Match. El puerto de chat directo queda inyectable. Falta la operación remota de apertura y de actualización de una solicitud existente.
- Estado: corregido (commit `737a430`)

### C3 · El botón `"Continuar"` permite omitir el anuncio en `t = 0 s`, burlando la cuenta regresiva de 3 s de `"Omitir"`
- **Archivo y líneas:** `lib/features/student/discovery/discovery_page.dart:596-606`, `lib/features/student/discovery/discovery_cards.dart:361-438`
- **Qué pasa:** Mientras `DiscoveryAdCard` muestra la cuenta regresiva circular `"Omitir en 3 s"` (bloqueando el botón `"Omitir"` hasta cumplir 3 s), la barra inferior renderiza un `PrimaryButton(label: 'Continuar', enabled: !_moving)` **habilitado desde el segundo 0** que invoca inmediatamente `_dismissAd(controller)` y registra `AdEventType.skipped` con `viewedSeconds: 0`. Además, el botón `"Continuar"` usa estilo lima primario (compitiendo directamente con el CTA lima del anunciante dentro de la tarjeta) y reemplaza los 4 botones de swipe en lugar de mostrarlos visualmente desactivados (§7.1).
- **Cómo reproducirlo:** Deslizar 7 tarjetas de coach en `DiscoveryPage` para llegar al primer anuncio (posición 8). Con `"Omitir en 3 s"` todavía visible, pulsar `"Continuar"`: el anuncio se descarta de inmediato con `viewedSeconds == 0`. Reproducido en `test/review/student_auth_review_test.dart`.
- **Arreglo propuesto:** Sincronizar el estado de desbloqueo de 3 s desde `DiscoveryController` (o pasar un callback/notifier de desbloqueo) para que `"Continuar"` esté deshabilitado (o muestre la cuenta regresiva) hasta alcanzar los 3 s —o aclarar si el gesto de swipe libre puede descartar antes—, cambiar `"Continuar"` a `DarkButton` como en `design/prototipo/index.html:380` para no competir con el CTA lima del anuncio, y deshabilitar visualmente los botones de swipe según §7.1.
- Verificación en la corrección. Omitir y Continuar comparten el desbloqueo a los 3 segundos visibles. La prueba verifica el botón deshabilitado a los 2 segundos y el tiempo registrado al desbloquearlo. El gesto de descarte inmediato se conserva según §7.1.
- Estado: corregido (commit `db6ae12`)

### C4 · Deep link `itsgymtastic://auth/callback` descartado sin seam en `AuthRepository` ni flujo de recuperación de contraseña
- **Archivo y líneas:** `lib/app/app_router.dart:181-199`, `lib/domain/auth/auth_repository.dart:16-64`, `lib/app/auth/password_reset_page.dart:45-90`
- **Qué pasa:** Al llegar una URI `itsgymtastic://auth/callback?code=...` (OAuth PKCE con Google/Apple o enlace de `resetPasswordForEmail` en Supabase Auth):
  1. En arranque en frío (`SessionStatus.cargando`), `_redirect` devuelve `/inicio` y **pierde los query params/fragmentos** (`code`, `type=recovery`, `error`).
  2. En caliente (`SessionStatus.sinSesion`), `_redirect` devuelve inmediatamente `/bienvenida` antes de que ningún adaptador procese el callback ni muestre estado de carga.
  3. `AuthRepository` no expone `handleAuthCallback(Uri)` ni `completePasswordRecovery(String newPassword)`, y el router no tiene pantalla para fijar la nueva contraseña cuando el usuario vuelve desde el correo de recuperación.
- **Cómo reproducirlo:** Entregar `itsgymtastic://auth/callback?code=abc&type=recovery` al router con sesión cerrada: redirige de inmediato a `/bienvenida` sin invocar ningún método de `AuthRepository`.
- **Arreglo propuesto:** Agregar `Future<void> handleAuthCallback(Uri uri)` y soporte de evento/estado `recuperandoContrasena` (más pantalla `NewPasswordPage` con `updateRecoveredPassword`) en `AuthRepository` y `SessionController`; mantener `/auth/callback` en una pantalla de espera mientras se intercambia el código PKCE antes de redirigir.
- Verificación en la corrección. Se probó el arranque con el esquema móvil y el paso del query y fragmento al adaptador, la entrega en caliente, el mensaje de enlace inválido y la recuperación de contraseña. Pendiente de Supabase el intercambio PKCE, el envío de correo real y el manejo de sesiones de recuperación del proveedor.
- Estado: corregido (commit `8150ae6`)

### C5 · ATT (App Tracking Transparency) sin puente ni solicitud antes de publicidad personalizada
- **Archivo y líneas:** `lib/features/student/profile/student_consent.dart:14, 50-124`, `lib/features/student/discovery/discovery_controller.dart:187-202, 368-390`
- **Qué pasa:** Aunque `StudentConsentGate` bloquea `DiscoveryPage` hasta elegir preferencias y `Info.plist` incluye `NSUserTrackingUsageDescription`:
  1. `_ConsentController.save()` nunca solicita el diálogo nativo de ATT ni actualiza `trackingStatus` en `ConsentService` (permanece `TrackingAuthorizationStatus.notDetermined` siempre) ni informa al usuario el estado de ATT si activa `"Publicidad personalizada"`.
  2. `DiscoveryController._buildFeed()` nunca consulta `consentService.canShowPersonalizedAds(studentId)` para decidir anuncios personalizados vs. no personalizados (solo lee `dataProcessingAccepted` al registrar eventos).
  3. La versión de política está hardcodeada como `const _policy = 'demo-1'`.
- **Cómo reproducirlo:** Activar `"Publicidad personalizada"` en `StudentConsentGate` o `StudentConsentPage` y guardar: `ConsentService.getConsent(userId).trackingStatus` sigue en `notDetermined` y `canShowPersonalizedAds` permanece en `false` sin solicitar ATT ni avisar al usuario.
- **Arreglo propuesto:** Introducir un puerto `TrackingTransparencyService` (implementado en iOS con `app_tracking_transparency` y en mock/tests en memoria), disparar la solicitud ATT cuando el usuario activa publicidad personalizada y `trackingStatus == notDetermined`, persistir el resultado en `ConsentService`, propagar `canShowPersonalizedAds` al origen de anuncios (`GetActiveAds` / red publicitaria) y reemplazar `'demo-1'` por una versión real de política.
- Verificación en la corrección. Una prueba inyecta el permiso denegado y verifica el estado guardado. Otra comprueba que conceder o revocar ATT cambia el acceso al inventario personalizado. La política local pasa a la versión `1.0`. La prueba del prompt en dispositivo y la red publicitaria siguen pendientes. `NSUserTrackingUsageDescription` ya existe en el plist de iOS.
- Estado: corregido (commit `db6ae12`)

---

## Hallazgos Importantes

### I1 · Coaches a los que se dio `"Me interesa"` / `"Super interés"` reaparecen en Descubrir en la siguiente sesión
- **Archivo y líneas:** `lib/features/student/discovery/discovery_controller.dart:146-179`, `lib/application/swipes/swipe_use_cases.dart:93-96`
- **Qué pasa:** `DiscoveryController._eligible` filtra `getDiscoveryFeed` (que excluye solo `seenIds` del `sessionId` actual) más `getPassedCoaches(studentId)`, pero **no excluye coaches ya marcados con `like`/`superInterest` o con `ContactRequest` activa/aceptada en sesiones anteriores**. Al cerrar sesión o reiniciar la app (nuevo `sessionId`), coaches ya guardados en Favoritos vuelven a salir en Descubrir.
- **Cómo reproducirlo:** Dar `SwipeType.like` al primer coach en sesión 1 → crear un nuevo `DiscoveryController` con sesión 2 para el mismo `studentId` → el mismo coach aparece nuevamente en el feed. Reproducido en `test/review/student_auth_review_test.dart`.
- **Arreglo propuesto:** Excluir en `GetDiscoveryFeed` (o en `SwipeRepository.getSeenCoachIds`) todos los coaches con swipe histórico de tipo `like`/`superInterest` (o en `favorites`/`contact_requests`), manteniendo el filtro por sesión/reset únicamente para `pass`.
- Verificación en la corrección. El commit `c7efb8d` conserva el historial de intereses y `db6ae12` excluye solicitudes pendientes o aceptadas. Se comprobó que un like no reaparece en una segunda sesión y que Descubrir excluye el match del estudiante del seed.
- Estado: corregido (commit `db6ae12`)

### I2 · Swipes desde `StudentCoachDetailPage` y `StudentPlanDetailPage` no cuentan para la cadencia de 1 anuncio cada 7 coaches
- **Archivo y líneas:** `lib/features/student/discovery/discovery_controller.dart:50, 249`, `lib/features/student/coach/student_coach_detail.dart:178-192`, `lib/features/student/coach/student_plan_detail.dart:85-94`
- **Qué pasa:** `DiscoveryController` lleva el conteo de coaches vistos en un campo privado local `_seenCoaches`, que solo incrementa en `DiscoveryController.swipe()`. Cuando el estudiante abre un perfil o plan y pulsa `"Me interesa"` / `"Consultar este plan"`, se llama a `dependencies.recordSwipe` directo y `DiscoveryController.load()` recarga el feed sin incrementar `_seenCoaches`. Si un estudiante decide desde los perfiles detallados, puede ver 7+ coaches sin recibir nunca un anuncio.
- **Cómo reproducirlo:** Registrar 7 swipes vía `dependencies.recordSwipe` en la misma sesión (como hacen detalle de coach/plan) y recargar `DiscoveryController`: no se inserta anuncio. Reproducido en `test/review/student_auth_review_test.dart`.
- **Arreglo propuesto:** Derivar `previouslySeenCoaches` de `swipeRepository.getSessionSwipes(studentId, sessionId).length` (o sincronizar mediante `StudentActivity` / `SwipeRepository`) para que todos los swipes de la sesión cuenten de forma consistente.
- Verificación en la corrección. Los swipes registrados desde los detalles cuentan en la sesión y aparece el anuncio al llegar a siete. La recarga conserva el slot consumido.
- Estado: corregido (commit `db6ae12`)

### I3 · Eventos publicitarios no se emiten a `AnalyticsService`
- **Archivo y líneas:** `lib/features/student/discovery/discovery_controller.dart:368-390`, `lib/application/ads/ad_use_cases.dart:15-33`
- **Qué pasa:** `DiscoveryController._trackAd` llama únicamente a `dependencies.trackAdEvent` (`AdRepository`), pero nunca emite `AnalyticsEventName.adImpression`, `AnalyticsEventName.adClick` ni `AnalyticsEventName.adSkipped` a `AnalyticsService`, incumpliendo el contrato de telemetría de §11 y `DATA.md` (línea 175).
- **Cómo reproducirlo:** Ver, clicar y omitir un anuncio en `DiscoveryPage` y revisar `MockAnalyticsService.events`: no contiene eventos de anuncio.
- **Arreglo propuesto:** Inyectar `AnalyticsService` en `TrackAdEvent` (igual que hace `RecordSwipe`) o emitir los eventos correspondientes desde `DiscoveryController._trackAd` respetando el consentimiento de datos.
- Verificación en la corrección. Se verificó que impresión, clic y descarte llegan a `AnalyticsService` junto con posición y segundos vistos. El ID se omite cuando no se autoriza vincular métricas.
- Estado: corregido (commit `db6ae12`)

### I4 · Indicador de fuerza de contraseña muestra `"Buena"` en lima para contraseñas inválidas de 3 caracteres
- **Archivo y líneas:** `lib/app/auth/register_page.dart:470-487`
- **Qué pasa:** `_PasswordStrength` suma 4 reglas independientes (`>= 8`, mayúscula, dígito, símbolo). Una contraseña como `"A1!"` (solo 3 caracteres) puntúa `3/4`, pinta 3 barras en **lima** y muestra `"Buena"`, mientras que al pulsar `"Continuar"` falla la validación con `"Usa al menos 8 caracteres"`.
- **Cómo reproducirlo:** En `RegisterPage` paso 2, escribir `"A1!"` en el campo Contraseña. Reproducido en `test/review/student_auth_review_test.dart`.
- **Arreglo propuesto:** Si `password.isEmpty` mostrar 0; si `password.length < 8`, limitar la puntuación máxima a `1` (`"Débil"`, color error) sin importar los caracteres incluidos.
- Verificación en la corrección. `A1!` se muestra como «Débil» y el indicador anuncia el cambio mediante una región activa.
- Estado: corregido (commit `8150ae6`)

### I5 · Onboarding de estudiante atrapa a usuarios con nombre `< 3` caracteres incluso al pulsar `"Saltar"`
- **Archivo y líneas:** `lib/features/student/profile/student_profile_form.dart:157`, `lib/features/student/profile/student_profile_form.dart:590-593`
- **Qué pasa:** En modo `onboarding: true`, el campo `Nombre` está oculto (`if (!onboarding)` en línea 590), pero `next()` ejecuta siempre `if (name.text.trim().length < 3) return _invalid('Escribe tu nombre.');` incluso cuando `skip == true` (`"Saltar"` en el paso 4). Si un usuario llega por Sign in with Apple / OAuth con nombre vacío o corto (ej. `"Li"`), queda bloqueado indefinidamente en el paso 4 sin campo para editarlo.
- **Cómo reproducirlo:** Iniciar sesión con un `AppUser(name: 'Li', onboardingCompleted: false)`, avanzar al paso 4 del onboarding de estudiante y pulsar `"Saltar"` o `"Empezar a descubrir"`: aparece `"Escribe tu nombre."` y no avanza. Reproducido en `test/review/student_auth_review_test.dart`.
- **Arreglo propuesto:** Mostrar el campo `Nombre` en el paso 4 del onboarding cuando `name.text.trim().length < 3` (o relajar la validación mínima a `>= 2` caracteres y no exigirla cuando `skip == true` si ya existe nombre en cuenta).
- Verificación en la corrección. El estudiante con nombre `Li` puede saltar los datos opcionales. El nombre queda editable si llegó vacío o corto.
- Estado: corregido (commit `3faff6b`)

### I6 · Sesión persistente de `MockAuthRepository` pierde cuentas registradas tras reinicio en frío
- **Archivo y líneas:** `lib/infrastructure/auth/mock_auth_repository.dart:74-83`, `lib/infrastructure/auth/mock_auth_repository.dart:188-198`, `lib/infrastructure/auth/mock_auth_repository.dart:243-298`
- **Qué pasa:** `_restore()` solo persiste/restaura el usuario activo (`_sessionKey`), no el mapa `_accounts`. Tras un reinicio en frío:
  1. Si el usuario registrado cambia correo/contraseña, `_reauthenticate()` no encuentra `_accounts[user.email]` y acepta cualquier contraseña distinta de `'error'`.
  2. Si cierra sesión y vuelve a entrar con su correo y contraseña, `signInWithEmail` cae a `_demoUser(normalized)` y lo autentica como **Jorge Barahona** (`student`, ID seed), perdiendo su cuenta, rol y perfil.
- **Cómo reproducirlo:** Registrar una cuenta `coach` con `elena@correo.com`, crear un nuevo `MockAuthRepository` sobre las mismas preferencias, llamar `signOut()` y luego `signInWithEmail('elena@correo.com', 'Password123!')`: inicia sesión como Jorge Barahona (`UserRole.student`). Reproducido en `test/review/student_auth_review_test.dart`.
- **Arreglo propuesto:** Persistir también el registro de cuentas mock en desarrollo (o documentar explícitamente su alcance), y en `_reauthenticate()` exigir coincidencia cuando la cuenta sea local.
- Verificación en la corrección. La cuenta mock, rol y contraseña vuelven a funcionar tras reiniciar y cerrar sesión. El almacenamiento conserva un hash. Las cuentas que la versión anterior ya había descartado carecen de credenciales recuperables.
- Estado: corregido (commit `8150ae6`)

### I7 · Retroceder del paso 3 al paso 2 en Registro y corregir datos con el mismo correo falla con `correoEnUso`
- **Archivo y líneas:** `lib/app/auth/register_page.dart:117-148`, `lib/infrastructure/auth/mock_auth_repository.dart:95-97`
- **Qué pasa:** Tras enviar el paso 2 (`signUp`), si el usuario retrocede al paso 2 o 1 y corrige su nombre, contraseña o rol manteniendo el mismo correo, `draft != _submitted` vuelve a llamar `auth.signUp(...)`, que lanza `AuthFailureCode.correoEnUso` (`"Ya existe una cuenta con este correo."`), atrapando al usuario sin posibilidad de corregir antes de verificar.
- **Cómo reproducirlo:** Completar paso 1 y 2 en `RegisterPage` → llegar al paso 3 → pulsar Volver → editar una letra del nombre → pulsar `"Continuar"`.
- **Arreglo propuesto:** Bloquear edición de rol/correo una vez enviada la verificación ofreciendo explícitamente `"Cambiar correo"` (que reinicie el flujo) o permitir actualizar el borrador pendiente de verificación en `AuthRepository`.
- Verificación en la corrección. El puerto de actualización del borrador se introdujo en `8150ae6`. Se probó corregir el nombre sin cambiar el correo y verificar desde el teclado. También se probó retomar el mismo registro tras reiniciar.
- Estado: corregido (commit `7e6f4e9`)

### I8 · Excepciones no `AuthFailure` quedan sin capturar en pantallas de autenticación
- **Archivo y líneas:** `lib/app/auth/login_page.dart:70-81`, `lib/app/auth/register_page.dart:139-149, 192-201`, `lib/app/auth/password_reset_page.dart:47-54`
- **Qué pasa:** Los bloques `try` solo capturan `on AuthFailure catch`. Si un adaptador real (Supabase, `sign_in_with_apple`, red) lanza `SocketException`, `TimeoutException` o `PlatformException` sin envolver, el error escapa sin capturar y el usuario ve que el botón deja de cargar sin ningún mensaje de error ni opción de reintento.
- **Cómo reproducirlo:** Inyectar un `AuthRepository` cuyo `signInWithEmail` o `signUp` lance `SocketException` o `StateError` y pulsar `"Entrar"`.
- **Arreglo propuesto:** Añadir `catch (error)` de respaldo (como ya hace `_CredentialSheetState._save` en `student_profile_page.dart:505-512`) mapeando `isOffline(error)` a `AuthFailureCode.sinConexion` y el resto a `AuthFailureCode.desconocido` con botón `"Reintentar"`.
- Verificación en la corrección. Login, Registro y Recuperación capturan fallos del adaptador. Se probó un timeout en Login seguido de un reintento correcto.
- Estado: corregido (commit `8150ae6`)

### I9 · Uso de `SessionController.user!` sin guarda nula en 5 pantallas de estudiante
- **Archivo y líneas:** `lib/features/student/coach/student_coach_detail.dart:37`, `lib/features/student/coach/student_plan_detail.dart:28`, `lib/features/student/student_match_page.dart:32`, `lib/features/student/profile/student_profile_form.dart:26`, `lib/features/student/profile/student_consent.dart:42`
- **Qué pasa:** A diferencia de `DiscoveryPage`, `StudentFavoritesPage` y `StudentProfilePage` (que verifican `if (user == null) return const SizedBox.shrink();`), estas 5 pantallas usan `context.read<SessionController>().user!` directamente. Si la sesión expira o se cierra mientras alguna de estas pantallas construye o transiciona, lanzará `TypeError: Null check operator used on a null value`.
- **Cómo reproducirlo:** Montar cualquiera de estas rutas cuando `SessionController.user` es `null` (p. ej. al expirar sesión durante una navegación/reconstrucción).
- **Arreglo propuesto:** Leer `final user = context.read<SessionController>().user; if (user == null) return const SizedBox.shrink();` en las 5 pantallas.
- Verificación en la corrección. Se montaron las cinco pantallas con sesión cerrada. Las guardas complementarias están en `3faff6b` y `db6ae12`.
- Estado: corregido (commit `737a430`)

### I10 · Acoplamientos que estorban al conectar Supabase
- **Archivo y líneas:**
  - `lib/features/student/coach/student_coach_detail.dart:85` (`dependencies.favoriteRepository.isFavorite(...)`)
  - `lib/features/student/favorites/student_favorites_page.dart:100-108` (`dependencies.favoriteRepository.removeFavorite(...)`)
  - `lib/features/student/discovery/discovery_controller.dart:181-202` (reimplementa `GetDiscoveryFeed.withAds`)
  - `lib/domain/auth/auth_repository.dart:41-56` (`signInWithGoogle`/`signInWithApple`, `changeEmail`/`changePassword`, ausencia de `refreshCurrentUser`)
  - `lib/app/its_gymtastic_app.dart:28-31` (doble instancia de `AppPreferences` y `AppDependencies()` singleton sin inyección)
  - `lib/features/student/student_support.dart:2, 157-184` (`import 'dart:io' show SocketException;`)
- **Qué pasa:**
  1. Dos vistas de estudiante saltan la capa `application/` accediendo directamente a `favoriteRepository`; además `StudentFavoritesController.remove()` elimina el favorito sin cancelar la `ContactRequest` pendiente (el coach sigue recibiendo la solicitud y el detalle muestra `"Interés enviado"`).
  2. `changeEmail` y `changePassword` exigen `currentPassword`, lo cual bloquea a usuarios autenticados con Google o Apple (sin contraseña local) y no refleja el flujo de actualización con sesión/reauth de Supabase Auth.
  3. `signInWithGoogle()` y `signInWithApple()` no contemplan la elección de `UserRole` para cuentas nuevas en Supabase (donde el usuario OAuth todavía no tiene fila en `profiles`).
  4. No existe `AuthRepository.refreshCurrentUser()` ni propagación de cambios de `name`/`photoUrl`/`city`/`adFree` a `SessionController.user`.
  5. `ItsGymtasticApp` crea `AppPreferences` separado de `AppDependencies.preferences` y no permite inyectar `AppDependencies` (dificulta sustituir mocks por adaptadores Supabase desde la raíz).
  6. `student_support.dart` importa `dart:io` (`SocketException`) directamente (incompatible con Flutter Web y ciego a `http.ClientException` / `AuthException` de red de `supabase_flutter`).
- **Arreglo propuesto:** Añadir casos de uso `IsFavorite` / `RemoveFavorite` (o `ToggleFavorite`), usar `getDiscoveryFeed.withAds`, aceptar `AppDependencies?` y unificar `AppPreferences` en `ItsGymtasticApp`, hacer opcional `currentPassword` en `changeEmail`/`changePassword`, agregar estado `SessionStatus.sinRol` para primer login OAuth y `refreshCurrentUser()`, y abstraer la detección de conectividad sin importar `dart:io` en código UI compartido.
- Verificación en la corrección. Se corrigieron los accesos directos a favoritos y se probó que quitar uno cancela la solicitud pendiente y conserva el match (`737a430`). Descubrir usa `withAds` (`db6ae12`). La raíz comparte preferencias y admite inyección de dependencias. La detección de red usa un import condicional y existe `refreshCurrentUser` (`8150ae6`). El perfil expone si hay contraseña local y la cuenta social mock puede cambiar el correo y crear su primera contraseña (`0edc606`). La asignación inicial de rol, los desafíos de reautenticación y la proyección de perfil desde el servidor dependen del adaptador real.
- Estado: pendiente de Supabase (aprovisionamiento de rol en OAuth y sincronización del perfil remoto)

### I11 · Bugs de ciclo de vida y reproducción en `StudentVideo`
- **Archivo y líneas:** `lib/features/student/student_video.dart:41-74, 125-133`
- **Qué pasa:**
  1. `didUpdateWidget` no verifica `widget.uri != oldWidget.uri`: si el widget se reutiliza con otra URL, mantiene el `VideoPlayerController` anterior.
  2. Cuando `autoplay == true` pero `active == false` al terminar `initialize()` (p. ej. pestaña inactiva al cargar un anuncio de video), `_started` queda en `false`; cuando `active` cambia a `true`, `didUpdateWidget` exige `_started == true` y **el video nunca arranca automáticamente**.
  3. Si `player.value.size` es `Size.zero`, `SizedBox(width: 0, height: 0)` dentro de `FittedBox` no renderiza nada.
- **Cómo reproducirlo:** Montar `StudentVideo(uri: ..., maxSeconds: 15, autoplay: true, active: false)` y luego reconstruir con `active: true`: no llama `play()`.
- **Arreglo propuesto:** Reinicializar el controlador cuando cambie `widget.uri`; iniciar reproducción en `didUpdateWidget` cuando `widget.active && !oldWidget.active && (widget.autoplay || _started) && !MediaQuery.disableAnimationsOf(context)`; usar fallback `aspectRatio` si `size.isEmpty`.
- Verificación en la corrección. La prueba verifica activación diferida del autoplay, cambio de URI, liberación del controlador anterior, tamaño de video de respaldo y movimiento reducido.
- Estado: corregido (commit `d9fa269`)

### I12 · Foco cian visible (`#22D3EE`) ausente en controles Material fuera del kit UI
- **Archivo y líneas:** `lib/core/theme/app_theme.dart:46-105`, `lib/features/student/discovery/discovery_page.dart:398, 436`, `lib/features/student/discovery/discovery_cards.dart:219, 241, 307, 413`, `lib/features/student/favorites/student_favorites_page.dart:176, 323`, `lib/features/student/student_match_page.dart:179`, `lib/features/student/coach/student_coach_detail.dart:529, 649, 657, 784, 789`
- **Qué pasa:** Aunque los componentes del kit (`AppButton`, `AppCard`, `AppChip`, `AppBottomNav`, `AppTextField`, `SegmentedCodeField`, `_SwipeButton`) implementan correctamente el anillo de foco cian de 2 px, `buildAppTheme()` no configura `iconButtonTheme`, `textButtonTheme`, `outlinedButtonTheme`, `segmentedButtonTheme` ni `listTileTheme` con foco cian. Por ello, todos los controles Material estándar usados directamente en las vistas carecen de foco cian visible (§3, §11).
- **Cómo reproducirlo:** Navegar con teclado (`Tab`) por Descubrir (botón de filtros, botón `(i)`, flechas de fotos, `"Omitir"`), Favoritos (`SegmentedButton` y botones de tarjeta) o Match (`"Seguir explorando"`).
- **Arreglo propuesto:** Configurar `iconButtonTheme`, `textButtonTheme`, `outlinedButtonTheme` y `segmentedButtonTheme` en `buildAppTheme()` con `side` cian de 2 px cuando `states.contains(WidgetState.focused)` y radio `AppRadii.control`.
- Verificación en la corrección. Se probó que `IconButton`, `TextButton`, `OutlinedButton` y `SegmentedButton` resuelven el borde cian de foco. `ListTile` lo indica mediante el color de foco del tema.
- Estado: corregido (commit `4548cb3`)

### I13 · Ajustes de Privacidad, Notificaciones y Eliminación de cuenta incompletos en Perfil del estudiante
- **Archivo y líneas:** `lib/features/student/profile/student_profile_page.dart:87-108, 192-218, 340-384`
- **Qué pasa:**
  1. `"Quién puede escribirme"` (`message_privacy_$userId`) se guarda en preferencias locales pero no lo lee ni aplica ningún repositorio, caso de uso ni vista.
  2. El interruptor `"Notificaciones"` solo silencia `StudentMatchWatcher` y nunca registra/revoca tokens en `PushNotificationService`.
  3. `deleteAccount()` no limpia preferencias locales del usuario (`student_consent_*`, `notifications_enabled_*`, `message_privacy_*`) ni revoca tokens push.
  4. No existe pantalla/lista para ver o desbloquear usuarios bloqueados (`getBlockedUsers` / `unblockUser` existen en `AppDependencies` pero no tienen UI en Perfil → Privacidad).
  5. Los ítems `Idioma`, `Cuenta`, `Ayuda`, `Términos` y `Política de privacidad` (líneas 340–384) no comprueban `controller.busy`, permitiendo abrir `_CredentialSheet` mientras corre `signOut` o `deleteAccount`.
- **Cómo reproducirlo:** Revisar usos de `PrefKeys.messagePrivacy` y `pushNotificationService` en `lib/features/student/`; o pulsar `"Cerrar sesión"` / `"Eliminar cuenta"` y acto seguido `"Cuenta"`.
- **Arreglo propuesto:** Conectar `Notificaciones` con `PushNotificationService`, añadir gestión de usuarios bloqueados en Privacidad, deshabilitar todos los ítems mientras `controller.busy == true`, limpiar preferencias y tokens al eliminar cuenta, y modelar `messagePrivacy` en `StudentProfile` para persistirlo en Supabase.
- Verificación en la corrección. La app local permite desbloquear usuarios, deshabilita acciones durante el trabajo y limpia preferencias y consentimientos al eliminar la cuenta (`26ea8f2`, `edab39d`). Las pruebas comprueban registro y revocación con un token inyectado. La entrega real requiere conectar `DevicePushTokenSource` a APNs o FCM y enlazar el registro remoto.
- Estado: pendiente de Supabase (aplicación remota de la privacidad de mensajes y borrado de cuenta)

---

## Hallazgos Menores

### M1 · Colores, radios y estilos literales sueltos fuera del tema
- **Archivo y líneas:** `lib/app/auth/welcome_page.dart:183` (`0xFF33496A`), `lib/ui/app_avatar.dart:48` (`0xFF33496A`), `lib/ui/app_card.dart:43` (`0xFFF7FBEA`), `lib/ui/primary_button.dart:35` (`0xFFA6E22A`), `lib/ui/secondary_button.dart:35` (`0xFFF5F7FA`), `lib/ui/dark_button.dart:35` (`0xFF13305A`), `lib/ui/skeleton_box.dart:80` (`0xFFF2F4F8`), `lib/features/student/discovery/discovery_cards.dart:39` (`0xC90B1F3A`, `0x000B1F3A`), `lib/features/student/coach/student_coach_detail.dart:682` (radio `14`), `lib/features/student/discovery/discovery_page.dart:759` (radio `8`), `lib/features/student/student_video.dart:113` (`TextStyle` sin `AppTypography`), `lib/features/student/student_match_page.dart:179-187` (`OutlinedButton` pill sin radio `12`).
- **Arreglo propuesto:** Centralizar los tonos derivados en `AppColors` (p. ej. `surfaceTint`, `photoPlaceholder`, `limeHover`, `navyHover`, `shimmerHighlight`) y usar `AppRadii.control`/`AppRadii.card` y `AppTypography`.
- Verificación en la corrección. Se centralizaron los tonos derivados. Las vistas usan los radios y la tipografía del tema en `737a430`, `db6ae12` y `d9fa269`.
- Estado: corregido (commit `4548cb3`)

### M2 · Divergencias visuales menores respecto a `PROMPT.md` y prototipo
- **Archivo y líneas:** `lib/features/student/discovery/discovery_cards.dart:19-31` (`SwipeCard` sin sombra suave, §3); `lib/features/student/coach/student_coach_detail.dart:807` y `lib/features/student/coach/student_plan_detail.dart:137` (plan `isPopular` en tarjeta blanca en vez de superficie navy + texto blanco + acento lima, §2); `lib/features/student/favorites/student_favorites_page.dart:258-364` (falta badge cian `"Super"` en tarjetas con Super interés, prototipo `index.html:471`); `lib/features/student/discovery/discovery_page.dart:398` (botón de filtros circular en vez de radio 12); `lib/features/student/coach/student_coach_detail.dart:386-543` (falta sección 10 "Resultados / transformaciones" de §7.3, también ausente en el modelo `Coach`).
- **Arreglo propuesto:** Añadir sombra suave solo a `SwipeCard`, aplicar variante oscura navy a planes `isPopular`, mostrar badge cian `"Super"` en Favoritos y definir si la galería de transformaciones entra en el modelo de dominio.
- Verificación en la corrección. Los planes populares usan navy y Favoritos muestra el distintivo «Super». El filtro adopta el radio del tema y la tarjeta de swipe incorpora sombra suave (`4548cb3`, `db6ae12`). La galería de resultados es opcional en §7.3.
- Estado: corregido (commit `737a430`)

### M3 · Límites gratuitos (1/día, 1/sesión) no se comunican antes de agotarlos
- **Archivo y líneas:** `lib/features/student/discovery/discovery_page.dart:618-675`
- **Qué pasa:** El texto explicativo y los tooltips solo comunican el límite **después** de haberlo consumido (y el tutorial solo menciona `"Tienes uno por día"` para Super interés, no `"1 por sesión"` para Deshacer).
- **Arreglo propuesto:** Incluir `"Deshacer (1 por sesión)"` y `"Super interés (1 por día)"` en tooltips/etiquetas accesibles como en el prototipo (`index.html:381, 383`).
- Verificación en la corrección. Los límites de Deshacer y Super interés aparecen en tooltips y en las indicaciones accesibles antes del consumo.
- Estado: corregido (commit `db6ae12`)

### M4 · Posible `NaN` en rotación de tarjeta con ancho 0 y ventana de 250 ms entre animación y `controller.swipe`
- **Archivo y líneas:** `lib/features/student/discovery/discovery_page.dart:325-327, 562`
- **Qué pasa:** En línea 562, `(drag.dx / _width * .26).clamp(-.3, .3)` devuelve `NaN` si `_width == 0` y `drag.dx == 0`. En líneas 325–327, durante los 250 ms de `_animateTo`, `controller.busy` sigue en `false`, por lo que una recarga concurrente por `catalogRevision` puede cancelar silenciosamente el swipe al terminar la animación.
- **Arreglo propuesto:** Proteger con `_width > 0 ? ... : 0` y bloquear/encolar recargas mientras dure la animación de salida.
- Verificación en la corrección. El cálculo evita dividir entre cero. La prueba comprueba que una recarga espera a que termine la decisión animada.
- Estado: corregido (commit `db6ae12`)

### M5 · Efecto secundario dentro de `build()` en `DiscoveryPage`
- **Archivo y líneas:** `lib/features/student/discovery/discovery_page.dart:361`
- **Qué pasa:** `controller.setVisible(_visible)` se invoca directamente en `build()`, lo que dispara `_beginAdIfVisible()` y `_trackAd(impression)` durante la fase de construcción del árbol.
- **Arreglo propuesto:** Mover la sincronización de visibilidad a `didChangeDependencies()` o a un `postFrameCallback` solo cuando cambie el valor de `_visible`.
- Verificación en la corrección. La sincronización de visibilidad pasa a `didChangeDependencies` y al final del frame. La recarga por catálogo espera a que Descubrir vuelva a estar visible.
- Estado: corregido (commit `db6ae12`)

### M6 · Cargas sin control de carrera en `StudentSettingsController` y `_ConsentController`
- **Archivo y líneas:** `lib/features/student/profile/student_profile_page.dart:66-85`, `lib/features/student/profile/student_consent.dart:67-93`, `lib/features/student/profile/student_profile_form.dart:216`
- **Qué pasa:** `StudentSettingsController.load()` y `_ConsentController.load()` no tienen contador `_loadRevision` (a diferencia de `StudentResource` y `DiscoveryController`); y `StudentProfileEditor.next()` llama `activity.changed(catalog: true)` tras varios `await` sin comprobar `_disposed`.
- **Arreglo propuesto:** Añadir `_loadRevision` en ambos controladores y verificar `if (!_disposed)` antes de `activity.changed(...)`.
- Verificación en la corrección. Se probó que una carga anterior de Ajustes no pisa la nueva. Consentimiento comprueba la revisión (`db6ae12`) y el formulario verifica su ciclo de vida (`3faff6b`).
- Estado: corregido (commit `26ea8f2`)

### M7 · Textos demo, código muerto y desfase documental para App Store
- **Archivo y líneas:** `lib/app/auth/onboarding_placeholder_page.dart` (sin referencias en toda la app), `lib/app/auth/legal_page.dart:20` (`'Its Gymtastic · Demo'` sin URLs HTTPS), `lib/app/auth/login_page.dart:175` y `lib/app/auth/register_page.dart:429` (ayudas `"Demo:"`), `docs/IOS_RELEASE.md:46-49, 82, 114-120` (menciona `itsgymtastic://login-callback/` en lugar de `itsgymtastic://auth/callback` y marca `deleteAccount`/UI de moderación como pendientes).
- **Arreglo propuesto:** Eliminar `onboarding_placeholder_page.dart`, ocultar mensajes `"Demo:"` tras un flag de entorno mock, enlazar URLs HTTPS reales en `LegalPage` antes de producción y alinear `docs/IOS_RELEASE.md` con `AppRoutes.oauthCallbackUri`.
- Verificación en la corrección. Se retiró el placeholder sin usos y las ayudas demo dependen de `SHOW_MOCK_AUTH_HINTS`. `IOS_RELEASE.md` refleja el callback y los flujos disponibles. Quedan por publicar las URL jurídicas y de soporte definitivas.
- Estado: corregido (commit `8150ae6`)

### M8 · Botón `"Ver todas"` innecesario en reseñas y swipe duplicado al consultar plan con match existente
- **Archivo y líneas:** `lib/features/student/coach/student_coach_detail.dart:529-532`, `lib/features/student/coach/student_plan_detail.dart:84-105`
- **Qué pasa:** `"Ver todas"` aparece incluso con 1–3 reseñas; `inquire()` registra un nuevo `SwipeType.like` aunque ya exista conversación/match con ese coach (y descarta `inquiredPlanId`/`inquiredPlanTitle` en el mock).
- **Arreglo propuesto:** Renderizar `"Ver todas"` solo si `reviews.length > 3`, y en `inquire()` verificar primero si ya existe conversación antes de llamar `recordSwipe`.
- Verificación en la corrección. «Ver todas» aparece cuando hay más de tres reseñas. Consultar un plan en una conversación existente abre el mismo chat con su borrador y título. Se verificó en el código base que al crear una solicitud nueva el mock ya persistía sus campos de plan.
- Estado: corregido (commit `737a430`)

### M9 · `"Revisar los que pasaste"` sin feedback cuando no hay pasados o los filtros los siguen ocultando
- **Archivo y líneas:** `lib/features/student/discovery/discovery_page.dart:490-498`, `lib/features/student/discovery/discovery_controller.dart:222-231`
- **Qué pasa:** En el estado vacío, pulsar `"Revisar los que pasaste"` borra todos los `pass` en el repositorio incluso si no había ninguno o si un filtro activo impide mostrarlos, dejando la pantalla vacía sin aviso.
- **Arreglo propuesto:** Mostrar un `AppSnack` informativo si tras `reviewPassed()` el feed sigue vacío (sugiriendo limpiar filtros) o deshabilitar el botón cuando no haya pasados.
- Verificación en la corrección. La prueba comprueba el aviso cuando el feed sigue vacío tras revisar pasados.
- Estado: corregido (commit `db6ae12`)

### M10 · `StudentMatchWatcher` repite 4 consultas cada 30 s cuando las notificaciones están desactivadas
- **Archivo y líneas:** `lib/features/student/student_match_page.dart:326-329`
- **Qué pasa:** Si `notificationsEnabled == false`, el watcher no marca como leída la notificación `contactRequestResolved`, por lo que cada 30 s vuelve a consultar notificaciones, solicitudes, bloqueados y preferencias para los mismos avisos.
- **Arreglo propuesto:** Marcar la notificación como leída (o procesada) tras actualizar `activity.changed()` cuando las alertas están silenciadas.
- Verificación en la corrección. La prueba confirma que el aviso de match se marca leído con notificaciones silenciadas y que la celebración no se abre.
- Estado: corregido (commit `737a430`)

### M11 · Brechas menores de accesibilidad, reducir movimiento y teclado
- **Archivo y líneas:** `lib/features/student/coach/student_plan_detail.dart:255`, `lib/features/student/profile/student_profile_form.dart:641`, `lib/features/student/profile/student_profile_page.dart:289, 324`, `lib/app/auth/register_page.dart:419, 488`, `lib/features/student/discovery/discovery_cards.dart:418`, `lib/features/student/coach/student_coach_detail.dart:286`, `lib/features/student/profile/student_profile_page.dart:157, 222`, `lib/ui/segmented_code_field.dart:121-147`
- **Qué pasa:** Faltan `Semantics(header: true)` en secciones de Plan, Formulario de Perfil y Perfil; falta `Semantics(liveRegion: true)` en el medidor de fuerza de contraseña y etiqueta semántica en la cuenta regresiva circular del anuncio; 3 `AlertDialog` no aplican `AnimationStyle.noAnimation` con reducir movimiento; `SegmentedCodeField` no admite `onSubmitted` ni `RegisterPage` pasa `onCompleted` para verificar desde el teclado.
- **Arreglo propuesto:** Añadir los nodos `Semantics` faltantes, pasar `animationStyle` condicional en los `AlertDialog`, y conectar `onCompleted`/`onSubmitted` en el paso 3 de registro.
- Verificación en la corrección. Se añadieron encabezados semánticos, región activa para la fuerza de contraseña y etiqueta del contador. Los diálogos respetan movimiento reducido. Se probó verificar el registro desde la acción del teclado (`3a86445`).
- Estado: corregido (commit `4548cb3`)

---

## Matriz de estados por pantalla

| Pantalla | Normal | Cargando (esqueleto) | Vacío | Error c/ reintento | Sin conexión | Deshabilitado | Faltantes / Notas |
|---|---|---|---|---|---|---|---|
| `SplashPage` | Sí | Sí (`BusyIndicator`) | N/A | Sí (`ErrorState`) | Sí | N/A | — |
| `WelcomePage` | Sí | N/A | N/A | N/A | N/A | N/A | — |
| `LoginPage` | Sí | Sí (en botón) | N/A | Parcial | Sí | Sí | Sin captura de excepciones no `AuthFailure` (I8) |
| `RegisterPage` (3 pasos) | Sí | Sí (en botón) | N/A | Parcial | Sí | Sí | Sin captura de excepciones no `AuthFailure` (I8) |
| `PasswordResetPage` | Sí | Sí (en botón) | N/A | Parcial | Sí | Sí | Sin captura de excepciones no `AuthFailure` (I8) |
| `StudentProfileForm` (Onboarding / Editar) | Sí | Sí (`StudentSkeleton`) | N/A | Sí | Sí | Parcial | Durante `saving` usa `IgnorePointer` sin estilo visual deshabilitado en inputs |
| `StudentConsentGate` / `Page` | Sí | Sí (`StudentSkeleton`) | N/A | Sí | Sí | Sí | Sin estado/feedback de permiso ATT (C5) |
| `DiscoveryPage` | Sí | Sí (`StudentSkeleton` shimmer) | Sí | Sí | Sí | Parcial | En anuncio, botones de swipe se ocultan y `Continuar` queda activo en 0 s (C3) |
| `DiscoveryFilters` (hoja) | Sí | Sí (en botón Aplicar) | Sí | Sí | Sí | Sí | Permite aplicar con `0 resultados` (muestra estado vacío) |
| `StudentCoachDetailPage` | Sí | Sí (`StudentSkeleton`) | Sí | Sí | Sí | Sí | — |
| `StudentPlanDetailPage` | Sí | Sí (`StudentSkeleton`) | Sí | Sí | Sí | Sí | — |
| `StudentFavoritesPage` | Sí | Sí (`StudentSkeleton`) | Sí | Sí | Sí | Parcial | Esqueleto no es de grilla 2 col.; `SegmentedButton` activo durante `busy` |
| `StudentMatchPage` | Sí | Sí (`StudentSkeleton`) | Sí | Sí | Sí | Parcial | `"Seguir explorando"` no se deshabilita durante `match.busy` |
| `StudentProfilePage` | Sí | Sí (`StudentSkeleton`) | Sí | Sí | Sí | Parcial | 5 ítems (`Cuenta`, `Idioma`, etc.) siguen activos durante `busy` (I13) |
| `StudentChatPlaceholderPage` | Sí | N/A | Sí | No | No | N/A | Pantalla provisional a eliminar (C2) |

---

## Qué verifiqué que SÍ funciona

1. **Regla de intercalado puro cada 7 coaches (`AdFeedInserter` y `DiscoveryController`):** En un flujo normal de swipes desde `DiscoveryPage`, los anuncios aparecen en las posiciones 8 y 16 (`feedPosition: 7, 14`), nunca primero ni dos seguidos, con anuncio de relleno (`defaultHouseAd`) si no hay inventario y sin anuncios si `adFree == true`. Deslizar un anuncio no genera swipes ni modifica favoritos/solicitudes.
2. **Umbral del 35 % y física de swipe:** `swipeDecision` aplica exactamente el 35 % del ancho con dirección dominante (`like` derecha, `pass` izquierda, `superInterest` arriba), vuelve con `SpringSimulation`, usa salida de 250 ms y opera sobre `Transform.translate`/`Transform.rotate` dentro de `RepaintBoundary` + `ValueListenableBuilder` (sin recalcular layout).
3. **Límites gratuitos y Deshacer:** Super interés limitado a 1/día (UTC) y Deshacer a 1/sesión; deshacer restaura el coach al frente de la pila y libera la cuota diaria si el swipe deshecho fue Super interés; durante un anuncio `canSwipe` y `undo` devuelven `false`.
4. **Flujo Registro → Verificación → Onboarding → App:** Selección de rol, validación en línea de correo/contraseña/términos, campo OTP segmentado de 6 dígitos con soporte de pegado, cuenta regresiva real + fake-async de 30 s para reenvío de código, onboarding de estudiante en 4 pasos y persistencia en `StudentProfile`.
5. **Escalado de texto 1.5× sin overflow:** Verificado mediante prueba widget sobre superficie `390×844` con `textScaleFactor = 1.5` recorriendo Bienvenida, Login, Recuperación, Registro (pasos 1–3), Onboarding (pasos 1–4), Consentimiento, Tutorial, Descubrir (coach + anuncio tras 7 swipes), Filtros, Detalle de coach, Detalle de plan, Favoritos (3 pestañas), Perfil y hoja de Cuenta: **0 errores de overflow (`RenderFlex`)**.
6. **Paleta base, tipografía, iconos y copy:** Colores principales exactos en `AppColors` (incluyendo `errorText #B52C2C` para contraste AA sobre blanco), CTA lima siempre con texto navy (cero texto blanco sobre lima), Inter (400/500/600/700) empaquetado localmente en `assets/fonts/`, un único set de iconos (`LucideIcons`), cero emojis y 100 % del copy en español.
7. **Botones accesibles equivalentes a todos los gestos y soporte base de reducir movimiento:** Cada gesto (swipe derecha/izquierda/arriba, deshacer, carrusel de fotos en tarjeta y detalle, carrusel de planes, abrir perfil, descartar anuncio) tiene botón equivalente con tooltip/semantics; `MediaQuery.disableAnimationsOf` se respeta en transiciones del router, tarjetas, resorte, shimmer, `BusyIndicator`, `AppBottomSheet`, `AppSnack`, `StudentMatchPage` y autoplay de `StudentVideo`.
8. **Cumplimiento Apple base ya implementado:** Sign in with Apple presente junto a Google en `LoginPage` con igual jerarquía, eliminación de cuenta con diálogo de confirmación en `StudentProfilePage`, reportar perfiles/anuncios y bloquear coaches con exclusión inmediata del feed/favoritos/detalle, enlaces visibles a Términos y Privacidad en Bienvenida, Registro, Consentimiento y Perfil, y `Info.plist`/`Runner.entitlements`/`PrivacyInfo.xcprivacy` configurados.
9. **Separación de `domain/auth` y vistas sin imports de `infrastructure/`:** `lib/features/student/**`, `lib/ui/**` y `lib/domain/auth/**` no importan `infrastructure/` ni leen listas `kMock*` directamente.

## Qué no se pudo comprobar en este entorno

- **Compilación y ejecución nativa iOS/Android** (`flutter build ios`, `pod install`, pruebas en simulador/dispositivo físico): no se cuenta con Xcode completo ni emulador/dispositivo conectado; tampoco se pudo probar el prompt nativo de ATT, Sign in with Apple real, `url_launcher` in-app WebView ni `share_plus` nativo.
- **Compilación Web temporal (`flutter build web`):** el repositorio no tiene carpeta `web/` generada (se verificó por inspección el uso de `dart:io` en `lib/features/student/student_support.dart:2` como riesgo de compatibilidad web).
