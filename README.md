# Its Gymtastic

App Flutter para descubrir coaches, comparar sus planes y contactar con ellos.

## Estructura y cómo ejecutar

La base se verificó con Flutter 3.41.4, Dart 3.11.1 y SQLite 3 disponible en la terminal para el test de migraciones. Desde la raíz:

```sh
flutter pub get
flutter analyze
flutter test
flutter build bundle
```

Para iniciar la aplicación en un dispositivo configurado, ejecutar `flutter run`.

- `lib/core/theme/app_theme.dart` exporta `buildAppTheme`, `AppColors`, `AppTypography`, `AppRadii` y `AppSpacing`. Inter 400/500/600/700 se carga desde `assets/fonts/`.
- `lib/ui/ui.dart` exporta `PrimaryButton`, `SecondaryButton`, `DarkButton`, `AppTextField`, `AppChip`, `AppCard`, `AppBadge`, `CompatPill`, `RatingStars`, `AppAvatar`, `AppBottomNav`, `AppNavDestination`, `showAppBottomSheet`, `SkeletonBox`, `EmptyState`, `ErrorState`, `StepProgress`, `SegmentedCodeField`, `AppSnack`, `SectionHeader` y `LucideIcons`.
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
| `oauthCallback` | `/auth/callback` |
| `studentOnboarding` | `/incorporacion/estudiante` |
| `coachOnboarding` | `/incorporacion/coach` |
| `studentDiscover` | `/estudiante/descubrir` |
| `studentFavorites` | `/estudiante/favoritos` |
| `studentMessages` | `/estudiante/mensajes` |
| `studentProfile` | `/estudiante/perfil` |
| `coachDashboard` | `/coach/panel` |
| `coachInterested` | `/coach/interesados` |
| `coachMessages` | `/coach/mensajes` |
| `coachProfile` | `/coach/mi-perfil` |

### Sesión de demo y Fase 2

- `jorge@correo.com` abre la cáscara de estudiante con el perfil de Jorge Barahona. Un correo que empiece por `coach`, como `coach.carlos@correo.com`, abre la cáscara de coach con el perfil de Carlos Mendoza. Usar cualquier contraseña de demo no vacía. `error` muestra el fallo de credenciales.
- El registro admite el rol seleccionado y el código `123456`. Las cuentas registradas tienen IDs locales propios. Para probar relaciones y conversaciones precargadas, usar las identidades de demo. Cerrar sesión desde **Perfil** o **Mi perfil**.
- Las rutas de incorporación y las ocho pestañas tienen reemplazos marcados con `TODO(fase2)`. Al completar la incorporación, llamar a `AuthRepository.markOnboardingCompleted()`.
- Google, Apple, correo de verificación y recuperación se simulan. El esquema `itsgymtastic://auth/callback` está registrado en iOS y Android. El adaptador futuro procesará la URL y publicará la sesión mediante `authStateChanges`. Términos y Privacidad requieren los destinos legales finales.
