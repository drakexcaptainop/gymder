# Its Gymtastic · Lo que falta por hacer

Estado al 28 de noviembre de 2026, rama `app/entrega`. Este documento separa lo que ya está, lo que está en curso y lo que sigue pendiente, para que quien continúe (persona o agente) no tenga que reconstruirlo.

## 1. Estado actual

| Pieza | Estado |
|---|---|
| Diseño y especificación (`design/PROMPT.md`, `design/prototipo/`) | Definitivo, en `main`. |
| Backend mock hexagonal (dominio, casos de uso, repositorios en memoria) | Hecho (`Backend_1st_version`) y ampliado: swipes, compatibilidad, anuncios cada 7, perfiles, planes, panel, moderación, consentimiento, analítica. |
| Tema, kit de componentes, navegación por rol, sesión | Hecho. |
| Autenticación (puerto + mock), registro de 3 pasos, onboarding de estudiante | Hecho. |
| App del estudiante (Descubrir, filtros, perfil de coach, planes, favoritos, match, ajustes) | Hecho. |
| App del coach (onboarding, Panel, Interesados, Mi perfil con planes) y Mensajes | Hecho. |
| Preparación de iOS (`Info.plist`, entitlements, privacidad, lanzamiento) | Configurada, **sin compilar** (ver sección 5). |
| Integración, `flutter analyze` y tests | Rama `app/entrega`: 344 tests en verde, análisis sin incidencias. |
| Revisión cruzada de código | Hecha: 7 críticos, 30 importantes y 17 menores (`docs/REVISION_COACH.md`, `docs/REVISION_ESTUDIANTE.md`). **Todos los críticos están corregidos**; cada hallazgo lleva su estado y commit en esos informes. |

## 2. Qué quedó de la revisión

Cada hallazgo corregido tiene su test de regresión. Lo que sigue abierto depende de un backend real o de un dispositivo:

- **Partes remotas de I10 e I13 (estudiante):** privacidad, notificaciones y eliminación de cuenta del lado del servidor.
- **I15 (coach):** las migraciones SQLite no soportan las reglas nuevas del catálogo ni los datos del chat; hay que rehacerlas para Postgres.
- **I17 (coach):** `AppDependencies.withPorts` ya permite inyectar puertos, pero la composición por defecto sigue siendo de mocks.
- **Autorización por participante en el chat (C2):** está corregida en el mock; hay que replicar la misma regla en las políticas RLS de Supabase.
- **Adaptadores reales** de OAuth, recuperación de contraseña, chat directo, publicidad y notificaciones push (hoy son seams con mock).
- **ATT:** el puente existe, pero su diálogo solo se puede validar en un iPhone.
- **URL legales** (Términos y Privacidad): falta publicarlas.

## 3. Deuda técnica conocida de la integración

1. **Dos caminos para abrir un chat directo:** el estudiante usa `openStudentConversation` (agregado en la rama del estudiante) y el dominio del coach expone `openDirectConversation` con `ConversationOrigin`. Hacen lo mismo con reglas parecidas; hay que unificarlos en uno antes de conectar Supabase.
2. **Identidad del coach:** el router ya pasa `profileId` y nombre de la sesión a todas las pantallas del coach, y cada una resuelve o crea su propia ficha. Los IDs del seed (Carlos Mendoza) quedan solo como respaldo para demos y tests.
3. **Verificación manual pendiente:** los 344 tests y el análisis estático pasan, pero **nadie ha recorrido la app completa a mano** en un simulador o navegador (registro, onboarding, swipe con anuncio, match, chat, en ambos roles). Hacerlo antes de dar la entrega por buena.
4. **PR:** al momento de escribir esto la rama no se ha subido ni hay PR abierto.

## 4. Pendiente para conectar Supabase

La UI solo habla con puertos y casos de uso (`AppDependencies`, `AuthRepository`). Conectar el backend es sustituir las implementaciones `Mock*` por unas de Supabase, sin tocar pantallas.

- **Auth** (`AuthRepository`): email + código OTP, Google, Apple, recuperación de contraseña, cerrar sesión, **borrar cuenta** (requiere una función del servidor: el cliente no puede borrar su propio usuario de Auth), y recibir el callback `itsgymtastic://auth/callback`.
- **Identidad**: hoy el desarrollo usa identidades fijas del seed (`currentStudentId`, `currentCoachId`...). Deben salir de la sesión.
- **Base de datos**: llevar `migrations/` y `seed/` a Postgres. Las migraciones actuales son de SQLite y no soportan todas las reglas nuevas del catálogo ni los datos del chat (hallazgo I15 de la revisión del coach). Definir políticas de seguridad por fila (RLS): solo editar el propio perfil, solo leer conversaciones donde se es participante, bloqueos en ambos sentidos.
- **Repositorios a implementar**: coach, planes, favoritos, solicitudes de contacto, chat (con `watchChatMessages` sobre Realtime), reseñas, notificaciones, anuncios, swipes, perfil de estudiante, perfil de coach, analítica del coach, plantillas rápidas.
- **Servicios**: `MediaStorage` sobre Supabase Storage (fotos y video), `ModerationService` (reportes y bloqueos), `ConsentService`, `AnalyticsService`, `PushNotificationService` (token y envío).
- **Composición**: `lib/core/dependencies.dart` está acoplado a los mocks concretos (hallazgo I17). Hay que separar la composición para poder elegir implementación por entorno.
- **Compatibilidad y feed**: hoy se calculan en el cliente sobre datos mock. Con muchos coaches conviene paginar y calcular distancia en el servidor.
- Referencia: `DATA.md` (contrato de datos) y el comentario de cabecera de cada puerto, que indica la tabla u operación de Supabase que le corresponde.

## 5. Pendiente para publicar en iOS

Nada de esto se pudo verificar: esta Mac solo tiene las herramientas de línea de comandos, **sin Xcode completo ni CocoaPods**. Los archivos de iOS pasan validación de formato, pero ninguna compilación nativa se ha ejecutado.

1. Instalar Xcode completo y CocoaPods; correr `flutter doctor -v`.
2. `flutter pub get`, `pod install` y compilar (`flutter build ios --no-codesign`), luego `flutter build ipa`.
3. Confirmar el bundle id `com.gymder.gymder` con la cuenta de Apple Developer y activar las capacidades (Sign in with Apple).
4. **Ícono de la app**: hecho. Logo propio (`lib/ui/app_logo.dart`, fuente `tool/app_icon.svg`) con íconos de iOS sin transparencia, ícono adaptativo de Android y pantallas de lanzamiento. Se regeneran con `tool/render_icons.js`. Falta verlo en un dispositivo.
5. Probar en dispositivo: selector de imágenes y video, ubicación aproximada, Sign in with Apple, el aviso de ATT (App Tracking Transparency) y el enlace profundo.
6. App Store Connect: metadatos, capturas, cuestionario de privacidad, URL de Términos y de Privacidad reales, TestFlight.
7. Requisitos de revisión de Apple a comprobar en dispositivo: eliminar cuenta dentro de la app (5.1.1(v)), reportar y bloquear (1.2), Sign in with Apple junto a Google (4.8).
8. Detalle y checklist completo en `docs/IOS_RELEASE.md`.

## 6. Pendiente de producto (hueco respecto a la especificación)

- Galería opcional de resultados antes/después con consentimiento (§7.3 punto 10).
- Cambio de correo y de contraseña desde Cuenta (requiere soporte en `AuthRepository`).
- Publicidad real: hoy los anuncios son mock. La comparación de redes y la recomendación (AdMob nativo, luego mediación, más patrocinios directos) están en `docs/MONETIZACION_PUBLICIDAD.md`.
- Ubicación real y cálculo de distancia (hoy es mock), y precarga de imágenes con caché en disco.
- Notificaciones push reales (hoy es un servicio sin efecto).
- Plan "Sin anuncios" (existe la bandera `adFree`; la opción está deshabilitada como "Próximamente").
- Mapa estático de la zona de entrenamiento en el perfil del coach.
- Textos legales finales (Términos y Privacidad): los actuales son provisionales.
- Todos los datos son de demostración (≥20 coaches, 5 planes, 8 estudiantes interesados, 3 anuncios).

## 7. Decisiones que necesita el equipo

1. Backend: Supabase fue la recomendación; falta confirmarlo con el equipo.
2. Red publicitaria: la propuesta es AdMob nativo con mediación posterior (ver `docs/MONETIZACION_PUBLICIDAD.md`); falta confirmarla y definir la política de anuncios personalizados.
3. Bundle id y nombre comercial definitivos.
4. Quién provee el arte del ícono y las capturas.
5. Si se publica primero en iOS o también en Android (el proyecto Android está configurado en paridad mínima, sin verificar la firma de release).

## 8. Cómo ejecutar hoy

```bash
git checkout <rama integrada>
flutter pub get
flutter analyze
flutter test
flutter run            # simulador o emulador
```

Cuentas de demostración del login simulado: un correo que empiece con `coach` entra como coach; la contraseña `error` provoca el estado de error; el código de verificación válido es `123456`.
