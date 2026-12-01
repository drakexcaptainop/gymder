# Its Gymtastic · Lo que falta por hacer

Estado al 30 de noviembre de 2026.

## 1. Estado actual

| Pieza | Estado |
|---|---|
| Diseño y especificación (`design/PROMPT.md`, `design/prototipo/`) | Definitivo, en `main`. |
| Backend mock hexagonal (dominio, casos de uso, repositorios en memoria) | Hecho (`Backend_1st_version`) y ampliado: swipes, compatibilidad, anuncios cada 7, perfiles, planes, panel, moderación, consentimiento, analítica. |
| Tema, kit de componentes, navegación por rol, sesión | Hecho. |
| Autenticación (puerto + mock), registro de 3 pasos, onboarding de estudiante | Hecho. |
| App del estudiante (Descubrir, filtros, perfil de coach, planes, favoritos, match, ajustes) | Hecho. |
| App del coach (onboarding, Panel, Favoritos recibidos, Mi perfil con planes) y Mensajes | Hecho. |
| Preparación de iOS (`Info.plist`, entitlements, privacidad, lanzamiento) | Configurada, **sin compilar** (ver sección 5). |
| Capa de datos Supabase | Migraciones, adaptadores de todos los puertos y composición por configuración. Probada contra un servidor local; **no contra la nube**. |
| Integración, `flutter analyze` y tests | 438 tests en verde. El análisis reporta 49 avisos informativos preexistentes, con cero errores o advertencias. |
| Revisión cruzada de código | Hecha: 7 críticos, 30 importantes y 17 menores (`docs/REVISION_COACH.md`, `docs/REVISION_ESTUDIANTE.md`). **Todos los críticos están corregidos**; cada hallazgo lleva su estado y commit en esos informes. |

## 2. Qué quedó de la revisión

Cada hallazgo corregido tiene su test de regresión. Con la capa Supabase quedan resueltos I15 (migraciones Postgres), I17 (composición por entorno) y C2 en el servidor (RLS del chat). Sigue abierto:

- **Partes remotas de I10 e I13 (estudiante):** las preferencias de privacidad y notificaciones siguen solo en el dispositivo; el borrado de cuenta usa una función del servidor aún sin desplegar ni probar.
- **OAuth, recuperación de contraseña y push:** implementados en el cliente, sin verificar contra los proveedores. Push solo guarda el token: nada envía notificaciones.
- **ATT:** el puente existe, pero su diálogo solo se puede validar en un iPhone.
- **Publicación legal:** la app incluye Términos y Política de privacidad. Completar la razón social, correo, ley aplicable y detalles operativos de retención. Publicar las URLs HTTPS de privacidad, términos y soporte. Ver [IOS_RELEASE.md](IOS_RELEASE.md).

## 3. Deuda técnica conocida de la integración

1. **Dos caminos para abrir un chat directo:** el estudiante usa `openStudentConversation` y el dominio del coach expone `openDirectConversation`. En modo real ambos llegan a la misma función del servidor; conviene unificarlos.
2. **Identidad:** en modo real los identificadores fijos del seed lanzan error; todo sale de la sesión. Siguen como respaldo solo en demos y tests.
3. **Verificación manual pendiente:** **nadie ha recorrido la app completa a mano** contra Supabase (registro, onboarding, cambio de rol, swipe con anuncio, match, chat con imágenes pasados 60 segundos, bloqueo, reseña).
4. **PR:** la rama no se ha subido ni hay PR abierto.

## 4. Pendiente con Supabase

Pasos que modifican el proyecto en la nube y debe ejecutar el equipo:

```sh
supabase link --project-ref <PROJECT_REF>
supabase db push --remote --dry-run
supabase db push --remote
supabase functions deploy delete-account
supabase db query --remote --file supabase/seed.sql   # solo si quieren los datos demo
```

Además, en el panel: URLs de redirección (incluida `itsgymtastic://auth/callback`), plantillas de correo y SMTP, y los proveedores Google y Apple.

Huecos conocidos:

- Un coach puede borrar su ficha y crearla de nuevo, lo que elimina sus reseñas.
- Las visitas a perfiles se pueden inflar, incluso sin sesión.
- Los buckets `avatars` y `coach-gallery` son públicos (incluidas fotos de estudiantes), también tras un bloqueo.
- Quien envía una imagen de chat puede sobrescribirla después.
- Compatibilidad, distancia y filtrado del feed se calculan en el cliente; la distancia real no existe.

Referencias: `docs/SUPABASE_CONTRACT.md`, `supabase/tests/VERIFICATION.md` y `DATA.md`.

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
- Publicidad real: los anuncios salen de la tabla `ads`, sin red publicitaria. La comparación de redes y la recomendación (AdMob nativo, luego mediación, más patrocinios directos) están en `docs/MONETIZACION_PUBLICIDAD.md`.
- Ubicación real y cálculo de distancia (hoy es mock), y precarga de imágenes con caché en disco.
- Notificaciones push reales (solo se guarda el token).
- Plan "Sin anuncios" (existe la bandera `adFree`; la opción está deshabilitada como "Próximamente").
- Mapa estático de la zona de entrenamiento en el perfil del coach.
- El catálogo de demostración incluye ≥20 coaches, 5 planes, 8 favoritos recibidos y 3 anuncios. Cargar los datos reales del entorno de publicación.

El cambio de correo y contraseña ya está disponible desde Cuenta en ambos roles. Falta probar el envío y la confirmación del cambio de correo con el entorno de publicación.

### Registro, redirecciones y fotos

- **Autenticación:** el cliente solicita un OTP de seis dígitos, admite el reenvío y conserva el formulario ante un código inválido. Si el proveedor abre una sesión durante el registro, el cliente guarda la versión de los documentos con `ConsentService` antes de abrir el onboarding. Si falla ese guardado, la pantalla permite reintentarlo con la sesión ya confirmada.
- **Configuración remota:** comprobar entrega SMTP, remitente y plantilla de código. En Supabase la plantilla de confirmación debe incluir `{{ .Token }}`; alinear el largo y vencimiento con la UI. El adaptador Supabase de Google y Apple devuelve un fallo deliberado hasta que se configuren los proveedores. Validar con el adaptador de lanzamiento el registro, el cambio de correo, la recuperación y los callbacks HTTPS web y de esquema móvil. Asegurar que la creación de identidad y perfil se pueda reconciliar si se verifica el OTP pero falla el guardado del perfil.
- **Consentimiento y edad:** el registro por correo exige declarar 18 años o más y aceptar ambos documentos. Verificar la persistencia autenticada de la aceptación y su fecha con el backend. El alta desde un proveedor federado y la reanudación después de cerrar la app durante la confirmación deben preservar esa aceptación en el flujo del proveedor antes de habilitar la cuenta.
- **Fotos:** los formularios usan bytes y el puerto `MediaStorage`, incluida la selección web. iOS declara el uso de la fototeca y la cámara. En Android, queda pendiente recuperar la selección si el sistema termina la actividad del selector. Probar permisos, cancelación, subida y vista previa en iOS, Android y navegador.
- **Almacenamiento remoto:** comprobar que el sujeto autenticado puede escribir en su avatar y galería, que el adaptador guarda el tipo y tamaño correctos, que las URLs se pueden cargar en navegador con CORS y que el perfil conserva las referencias tras reiniciar. Configurar la entrega de imágenes de los perfiles, la eliminación de objetos huérfanos y la privacidad de los avatares en el backend de lanzamiento. Probar formatos HEIC/HEIF y sus vistas previas en los dispositivos soportados.

## 7. Decisiones que necesita el equipo

1. Datos: decidir si las fotos públicas son aceptables y si se impide borrar una ficha con reseñas.
2. Red publicitaria: la propuesta es AdMob nativo con mediación posterior (ver `docs/MONETIZACION_PUBLICIDAD.md`); falta confirmarla y definir la política de anuncios personalizados.
3. Bundle id y nombre comercial definitivos.
4. Quién provee el arte del ícono y las capturas.
5. Si se publica primero en iOS o también en Android (el proyecto Android está configurado en paridad mínima, sin verificar la firma de release).

## 8. Cómo ejecutar hoy

```bash
flutter pub get
flutter analyze
flutter test
flutter run                                          # mocks
flutter run --dart-define-from-file=env.json         # Supabase
bash supabase/tests/local_stack.sh                   # esquema desde cero (Docker)
bash supabase/tests/e2e_local.sh                     # adaptadores contra servidor local (Docker)
```

Con mocks: un correo que empiece con `coach` entra como coach; la contraseña `error` provoca el estado de error; el código de verificación válido es `123456`.
