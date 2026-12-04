# Checklist de publicación en iOS (App Store) — Its Gymtastic

Este documento resume qué ya está configurado en el repositorio para distribuir **Its Gymtastic** en iOS (TestFlight y App Store), qué se verificó localmente y qué pasos dependen del equipo con acceso a Xcode completo, CocoaPods y la cuenta de Apple Developer.

---

## 1. Estado de verificación del entorno actual

Verificado con `xcodebuild -version`, `flutter doctor -v`, `plutil -lint` y `xmllint`:

| Comprobación | Estado | Detalle |
|---|---|---|
| `flutter analyze` | Verificado (OK) | 0 errores y 0 warnings |
| `flutter test` | Verificado (OK) | Suite completa en verde |
| `plutil -lint ios/Runner/Info.plist` | Verificado (OK) | Plist válido |
| `plutil -lint ios/Runner/Runner.entitlements` | Verificado (OK) | Entitlements válido |
| `plutil -lint ios/Runner/PrivacyInfo.xcprivacy` | Verificado (OK) | Manifiesto de privacidad válido |
| `plutil -lint ios/Runner.xcodeproj/project.pbxproj` | Verificado (OK) | Sintaxis de proyecto Xcode válida |
| `xmllint --noout ios/Runner/Base.lproj/LaunchScreen.storyboard` | Verificado (OK) | XML válido sin referencias a `LaunchImage` |
| `xcodebuild` / `flutter build ios` / `flutter build ipa` | **No verificable aquí** | Solo está instalado CommandLineTools (`/Library/Developer/CommandLineTools`); falta Xcode completo |
| `pod install` (`ios/Podfile`) | **No verificable aquí** | Falta CocoaPods (`pod`) en esta máquina; no existe `ios/Podfile` todavía |

---

## 2. Qué ya está listo en el repositorio vs. qué depende del usuario

### Ya hecho en el repositorio

- [x] **Nombre visible:** `CFBundleDisplayName` y `CFBundleName` establecidos en `Its Gymtastic` (`ios/Runner/Info.plist`) y `android:label="Its Gymtastic"` (`android/app/src/main/AndroidManifest.xml`).
- [x] **Bundle ID y paridad:** `com.gymder.gymder` conservado en `ios/Runner.xcodeproj/project.pbxproj` y `android/app/build.gradle.kts` (`applicationId`).
- [x] **Versionado coherente:** `pubspec.yaml` (`0.1.0+1`) conectado vía `$(FLUTTER_BUILD_NAME)` y `$(FLUTTER_BUILD_NUMBER)`.
- [x] **Despliegue mínimo iOS 13.0:** `IPHONEOS_DEPLOYMENT_TARGET = 13.0` en Debug, Release y Profile.
- [x] **Localización española:** `CFBundleDevelopmentRegion = es`, `CFBundleLocalizations = [es]`, `knownRegions` actualizado en `project.pbxproj`.
- [x] **Orientación en iPhone:** restringida a vertical (`UIInterfaceOrientationPortrait`).
- [x] **Textos de permisos en español:** `NSPhotoLibraryUsageDescription`, `NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription` (ubicación aproximada), `NSUserTrackingUsageDescription` (ATT).
- [x] **Esquema URL y enlaces externos:** `itsgymtastic://` configurado en `CFBundleURLTypes` (iOS) y `AndroidManifest.xml` (Android) para callback OAuth de Cognito; `LSApplicationQueriesSchemes` con `https` y `http`.
- [x] **Sign in with Apple:** `ios/Runner/Runner.entitlements` creado y enlazado (`CODE_SIGN_ENTITLEMENTS` en Debug/Release/Profile + capacidad en `TargetAttributes`); dependencia `sign_in_with_apple` agregada a `pubspec.yaml`.
- [x] **Manifiesto de privacidad:** `ios/Runner/PrivacyInfo.xcprivacy` creado y agregado a `Resources` del target `Runner` en `project.pbxproj`.
- [x] **Pantalla de carga (`LaunchScreen.storyboard`):** fondo Navy `#0B1F3A`, wordmark `"Its Gymtastic"` en blanco y subtítulo en Lima `#B6F23A`; eliminado el logo por defecto de Flutter.
- [x] **Cumplimiento de moderación y consentimiento en capa de datos:** `ModerationService` (reportar perfiles/anuncios y bloquear usuarios quitándolos del feed) y `ConsentService` (publicidad personalizada condicionada a consentimiento explícito + ATT autorizado).

### Pendiente (diseño, Fase 2 y cuenta de Apple)

- [ ] **Arte de `AppIcon.appiconset`:** actualmente contiene los íconos por defecto de Flutter (`ios/Runner/Assets.xcassets/AppIcon.appiconset/`). **Pendiente de diseño:** exportar el ícono definitivo en **1024×1024 px PNG sin canal alfa (sin transparencia)** y generar los tamaños del set (o migrar al slot único de Xcode 15+).
- [ ] **Confirmar Bundle ID:** verificar en Apple Developer que `com.gymder.gymder` está disponible y registrado en la cuenta de la organización (o cambiarlo antes del primer envío a App Store Connect).
- [ ] **Eliminación de cuenta in-app (Guideline 5.1.1(v)):** confirmar en dispositivo el flujo de Perfil del estudiante y conectar `AuthRepository.deleteAccount` al endpoint de eliminación de la API de AWS.
- [ ] **Moderación y consentimiento (Guideline 1.2 y ATT):** validar los flujos de reportar, bloquear y desbloquear en la app del estudiante y conectar la moderación al backend. Verificar que el prompt de `app_tracking_transparency` aparece tras activar publicidad personalizada y que el rechazo mantiene el inventario contextual. `NSUserTrackingUsageDescription` ya está en `ios/Runner/Info.plist`.
- [ ] **UI y backend de Sign in with Apple (Guideline 4.8):** conectar `sign_in_with_apple` dentro de la implementación real de `AuthRepository` / Cognito siempre que se muestre acceso con Google.
- [ ] **URLs públicas legales y soporte:** completar la razón social, el correo y la ley aplicable y publicar el contenido de `lib/features/legal/legal_content.dart`. Las pantallas integradas ya están disponibles en `/legal/privacidad` y `/legal/terminos`.
  - URL de privacidad en App Store Connect: `[URL-PÚBLICA-DE-PRIVACIDAD]`
  - URL de soporte en App Store Connect: `[URL-PÚBLICA-DE-SOPORTE]`
  - URL pública de términos: `[URL-PÚBLICA-DE-TÉRMINOS]`
  - Validar que las tres URLs HTTPS se abren sin sesión y que el soporte muestra datos de contacto vigentes. Revisar los requisitos de privacidad y moderación en las [directrices de revisión de Apple](https://developer.apple.com/app-store/review/guidelines/).
- [ ] **Dominios de rastreo en `PrivacyInfo.xcprivacy`:** cuando se integre AdMob o un servidor de campañas externo, completar `NSPrivacyTrackingDomains` y verificar los `PrivacyInfo.xcprivacy` de cada SDK tercero.

---

## 3. Checklist paso a paso para publicar en App Store

### Paso 1 · Preparar entorno macOS con Xcode y CocoaPods

1. Instalar Xcode completo desde el App Store y seleccionar su ruta activa:
   ```sh
   sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
   sudo xcodebuild -runFirstLaunch
   ```
2. Instalar CocoaPods (por ejemplo, vía Homebrew: `brew install cocoapods`).
3. Ejecutar `flutter doctor -v` y confirmar `[✓] Xcode` y CocoaPods instalados.
4. Generar/verificar `ios/Podfile` ejecutando `flutter build ios --config-only` y asegurarse de descomentar:
   ```ruby
   platform :ios, '13.0'
   ```
5. Instalar dependencias nativas:
   ```sh
   cd ios && pod install --repo-update && cd ..
   ```

### Paso 2 · Cuenta Apple Developer, App ID y capacidades

1. Ingresar a [Apple Developer Portal](https://developer.apple.com/account/) con la cuenta de publicación (membresía Apple Developer Program activa).
2. En **Certificates, Identifiers & Profiles → Identifiers**, registrar o confirmar el App ID explícito `com.gymder.gymder` (ajustar en `project.pbxproj`, `Info.plist` y `android/app/build.gradle.kts` si cambia).
3. Habilitar en el App ID las capacidades requeridas:
   - **Sign in with Apple** (obligatorio por Guideline 4.8 al ofrecer Google Sign-In; ya declarado en `ios/Runner/Runner.entitlements`).
   - **Push Notifications** (cuando se active APNs para matches y mensajes).
4. Configurar **Automatic Signing** en `ios/Runner.xcworkspace` (target `Runner` → *Signing & Capabilities* → seleccionar *Team*) o crear certificados de distribución y provisioning profiles manuales si se usará CI/CD.
5. Añadir `itsgymtastic://auth/callback` (`AppRoutes.oauthCallbackUri`) a las URL de redirección permitidas del App Client de Cognito. Usar esa URI como retorno a la app para OAuth y recuperación de contraseña.

Para probar el adaptador de autenticación local, ejecutar `flutter run --dart-define=SHOW_MOCK_AUTH_HINTS=true`.

### Paso 3 · Reemplazar AppIcon y validar compilación iOS

1. Reemplazar los archivos en `ios/Runner/Assets.xcassets/AppIcon.appiconset/` con el arte oficial (**1024×1024 px PNG, sRGB, sin transparencia**).
2. Verificar `LaunchScreen.storyboard` en simulador iPhone (iOS 13+ y último iOS) confirmando el fondo Navy `#0B1F3A` y el wordmark centrado.
3. Confirmar `version` en `pubspec.yaml` (p. ej. `1.0.0+1` para el primer release).
4. Compilar y archivar el `.ipa`:
   ```sh
   flutter clean
   flutter pub get
   flutter analyze
   flutter test
   flutter build ipa --release
   ```

### Paso 4 · Subir a TestFlight

1. Crear la ficha de la app en [App Store Connect](https://appstoreconnect.apple.com/) con el Bundle ID `com.gymder.gymder`, idioma principal **Español** y SKU único.
2. Subir el archivo `build/ios/ipa/*.ipa` mediante **Transporter** o `xcrun altool` / `xcrun notarytool` / Xcode Organizer.
3. Confirmar la declaración de cumplimiento de exportación (`ITSAppUsesNonExemptEncryption = false` ya evita el cuestionario manual si la app solo usa HTTPS/TLS estándar del SO; revisar si se añade cifrado propio).
4. Distribuir a testers internos y externos en **TestFlight** y probar en dispositivo físico:
   - Registro/login (correo, Google, Apple).
   - Flujo completo Estudiante (Descubrir con anuncio cada 7 coaches, Favoritos, Mensajes, Perfil) y Coach (Panel, Interesados, Planes, Editor).
   - Permisos de cámara, fototeca, ubicación aproximada y diálogo ATT.
   - Reportar y bloquear usuarios.
   - Eliminación de cuenta dentro de la app.

### Paso 5 · Cumplimiento de App Store Review Guidelines

| Guía | Requisito | Estado |
|---|---|---|
| **5.1.1(v)** | Eliminación de cuenta dentro de la app | Confirmación y limpieza local en Perfil del estudiante. Pendiente verificar el endpoint de eliminación en AWS. |
| **1.2** | Reportar contenido, bloquear usuarios abusivos y filtrar contenido bloqueado | Reporte, bloqueo y desbloqueo disponibles en la app del estudiante. Pendiente la moderación en el backend. |
| **4.8** | Sign in with Apple si se ofrece login con terceros (Google) | Entitlement + dependencia `sign_in_with_apple` listos; falta wiring OAuth y UI Fase 2 |
| **5.1.1 / 5.1.2** | Textos de propósito claros y honestos para cada permiso | Listo en `ios/Runner/Info.plist` |
| **ATT (5.1.2)** | Pedir permiso ATT antes de publicidad personalizada y respetar el rechazo | Puente iOS y selección de inventario condicionada a `ConsentService`. Pendiente prueba nativa y proveedor publicitario. |
| **3.1.1** | Sin pagos in-app en v1; dejar claro que el pago de planes se acuerda fuera de la app | Sin pasarelas ni cobros in-app; copy requerido en detalle de plan (§7.4) |
| **Metadatos legales** | Enlaces visibles a Términos y Política de privacidad | Pantallas accesibles desde la app. Pendientes las URL públicas definitivas. |

### Paso 6 · Cuestionario de privacidad en App Store Connect

Alinear las respuestas en **App Privacy** con `ios/Runner/PrivacyInfo.xcprivacy`:

- **Correo electrónico y Nombre:** recopilados, vinculados a la identidad del usuario, propósito *App Functionality*, no usados para tracking.
- **Fotos o Videos:** recopilados (perfil, galería, chat, verificación), vinculados a la identidad, propósito *App Functionality*, no usados para tracking.
- **Ubicación aproximada (*Coarse Location*):** recopilada, vinculada a la identidad, propósito *App Functionality* (cálculo de distancia y compatibilidad), nunca ubicación precisa.
- **Interacción con el producto (*Product Interaction*):** recopilada, vinculada, propósitos *Analytics* y *App Functionality*.
- **Datos publicitarios e Identificador de dispositivo (*Advertising Data*, *Device ID*):** recopilados y marcados como *Tracking* solo cuando el usuario autoriza ATT, propósito *Third-Party Advertising*.

### Paso 7 · Metadatos, capturas y envío a revisión

1. Preparar capturas en español sin placeholders ni marcas de agua:
   - iPhone 6.9" (1320×2868 o 1290×2796) — obligatorias.
   - iPhone 6.5" (1284×2778 o 1242×2688) — si aplica como respaldo.
2. Completar descripción, subtítulo, palabras clave, categoría (*Salud y bienestar* / *Health & Fitness*), clasificación por edad y URLs de soporte/privacidad.
3. En **App Review Information**, proveer **dos cuentas de prueba activas** (una de rol Estudiante y otra de rol Coach) y notas explicando que la versión 1 es un buscador de coaches sin pagos in-app.
4. Enviar a **App Review**.
