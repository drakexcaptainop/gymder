# Its Gymtastic

App Flutter para descubrir coaches, comparar sus planes y contactar con ellos.

## Estructura y cómo ejecutar

La rama de estudiante se verificó con Flutter 3.41.4, Dart 3.11.1 y SQLite 3 disponible en la terminal para el test de migraciones. Ejecutar desde la raíz.

```sh
flutter pub get
flutter analyze
flutter test
flutter build bundle
```

`flutter pub get` resolvió las dependencias, `flutter analyze` terminó sin incidencias, `flutter test` pasó 226 pruebas y `flutter build bundle` compiló el bundle. Para iniciar la aplicación en un dispositivo configurado, ejecutar `flutter run`. La compilación nativa de iOS queda por verificar en un equipo con Xcode.

- `lib/core/theme/app_theme.dart` exporta `buildAppTheme`, `AppColors`, `AppTypography`, `AppRadii` y `AppSpacing`. Inter 400/500/600/700 se carga desde `assets/fonts/`.
- `lib/ui/ui.dart` exporta `PrimaryButton`, `SecondaryButton`, `DarkButton`, `AppTextField`, `AppChip`, `AppCard`, `AppBadge`, `CompatPill`, `RatingStars`, `AppAvatar`, `AppBottomNav`, `AppNavDestination`, `showAppBottomSheet`, `SkeletonBox`, `EmptyState`, `ErrorState`, `StepProgress`, `SegmentedCodeField`, `AppSnack`, `SectionHeader`, `LucideIcons`, el logo `AppLogo` y las animaciones de `motion.dart` (`PopOnChange`, `PressScale`, `EntranceIcon`, `AnimatedIconSwap`), que respetan la opción de reducir movimiento.
- `lib/app/` compone los providers de `AppDependencies`, `AuthRepository` y `SessionController`. Las pantallas pueden observar `context.watch<SessionController>()` y usar el `user.id` como ID de perfil. `AppDependencies` sigue siendo el punto de acceso a los casos de uso del catálogo. El ID de la ficha profesional del coach es distinto del ID de perfil. Véase `DATA.md`.
- `lib/domain/auth/auth_repository.dart` es el puerto de autenticación. `ItsGymtasticApp(authRepository: ...)` permite inyectar un adaptador. La app usa el mock por defecto y conserva el perfil de la sesión activa entre reinicios. Las cuentas nuevas, contraseñas y verificaciones del mock viven en memoria.

### Navegación

Los nombres de `AppRoutes` en `lib/app/app_routes.dart` se usan con `goNamed` y `pushNamed`. `lib/app/app_router.dart` aplica los permisos de ruta. Cada cáscara usa `StatefulShellRoute.indexedStack` para preservar sus pilas de navegación.

| Nombre | Ruta |
| --- | --- |
| `splash` | `/inicio` |
| `welcome` | `/bienvenida` |
| `login` | `/iniciar-sesion` |
| `register` | `/crear-cuenta` |
| `passwordReset` | `/recuperar-contrasena` |
| `terms` | `/terminos` |
| `privacy` | `/privacidad` |
| `oauthCallback` | `/auth/callback` |
| `studentOnboarding` | `/incorporacion/estudiante` |
| `coachOnboarding` | `/incorporacion/coach` |
| `studentDiscover` | `/estudiante/descubrir` |
| `studentFavorites` | `/estudiante/favoritos` |
| `studentMessages` | `/estudiante/mensajes` |
| `studentProfile` | `/estudiante/perfil` |
| `studentProfileEdit` | `/estudiante/perfil/editar` |
| `studentConsent` | `/estudiante/perfil/consentimiento` |
| `studentCoachDetail` | `/estudiante/coaches/:coachId` |
| `studentPlanDetail` | `/estudiante/planes/:planId` |
| `studentMatch` | `/estudiante/match/:coachId` |
| `chat` | `/chat/:conversationId` |
| `coachDashboard` | `/coach/panel` |
| `coachInterested` | `/coach/interesados` |
| `coachMessages` | `/coach/mensajes` |
| `coachProfile` | `/coach/mi-perfil` |

### Sesión de demo

- `jorge@correo.com` abre la cáscara de estudiante con el perfil de Jorge Barahona. Un correo que empiece por `coach`, como `coach.carlos@correo.com`, abre la cáscara de coach con el perfil de Carlos Mendoza. Usar cualquier contraseña de demo no vacía. `error` muestra el fallo de credenciales.
- El registro admite el rol seleccionado y el código `123456`. Las cuentas registradas tienen IDs locales propios. Para probar relaciones y conversaciones precargadas, usar las identidades de demo. Cerrar sesión desde **Perfil** o **Mi perfil**.
- Google, Apple y el envío de correos de verificación y recuperación se simulan. El esquema `itsgymtastic://auth/callback` está registrado en iOS y Android. El adaptador futuro procesará la URL y publicará la sesión mediante `authStateChanges`. Términos y Privacidad abren documentos de la demo en la app.

### Fase 2 de estudiante

- `StudentProfileForm(onboarding: true)` guarda objetivos, nivel, preferencias y datos opcionales antes de completar el onboarding. El perfil también permite editar los datos, cambiar correo y contraseña, y eliminar la cuenta con confirmación. Los cambios se escriben en los puertos de perfil y autenticación según corresponda.
- `DiscoveryPage` ordena los coaches por compatibilidad y ofrece filtros, gestos, acciones equivalentes, tutorial persistente y publicidad contextual. `AdFeedInserter` intercala después de los coaches 7, 14, 21… Los anuncios ocupan las posiciones 8, 16, 24… de la lista completa. El tiempo visto se registra al hacer clic u omitir y la impresión se registra al mostrar la tarjeta.
- `StudentFavoritesPage` reúne intereses, matches y pasados. `StudentCoachDetailPage` muestra galería, compatibilidad, información del coach, planes y reseñas. `StudentPlanDetailPage` inicia una consulta con el plan. `StudentMatchPage` abre un chat existente o vuelve al feed. El mock puede detectar un match en primer plano consultando el puerto de avisos.
- `StudentConsentGate` registra las decisiones de datos y publicidad antes del primer acceso a las pestañas. Cuando el uso de datos se rechaza, los eventos de anuncios se registran sin ID de perfil. `StudentConsentPage` permite actualizar ambas decisiones desde ajustes.

### Integración pendiente

- Conectar la bandeja de Mensajes en `AppRoutes.studentMessages` y reemplazar `StudentChatPlaceholderPage` en `AppRoutes.chat`. La pantalla recibe `conversationId` desde la ruta y `StudentChatIntent` opcional en `state.extra`, con `draft`, `planId` y `pendingRequestId`. Cuando el ID comienza por `solicitud-`, resolver la solicitud antes de pasar un ID de conversación al puerto de chat.
- Los puertos actuales permiten leer las conversaciones y asociar un plan al crear una solicitud. Faltan abrir una conversación directa cuando el coach permite mensajes y actualizar una solicitud pendiente existente con otro plan. Mientras tanto, el detalle conserva la consulta como borrador y muestra el estado de la solicitud en la ruta provisional.
- Para producción quedan los destinos legales y de soporte, el adaptador de autenticación, la eliminación de datos asociados a la cuenta, la recepción de push, la aplicación de la privacidad de mensajes y la sincronización de ATT y campañas personalizadas. La demo ofrece Español y campañas contextuales. Algunas campañas de prueba usan URLs de ejemplo y muestran el reemplazo de imagen o el estado de video no disponible.
- El catálogo no dispone de edad del coach, coordenadas de zona ni transformaciones con consentimiento. La ficha muestra experiencia y un esquema de zona aproximada. Las fotos elegidas usan `MediaStorage` y el mock muestra la vista previa local durante la sesión.
