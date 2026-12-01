# Cliente Flutter para AWS

## Configuración

Copia `env.example.json` a `env.json` y completa los valores del despliegue.

| Variable | Valor |
| --- | --- |
| `AWS_API_URL` | URL base de API Gateway, incluida la etapa si se usa una. |
| `AWS_REGION` | Región de Cognito, por ejemplo `us-east-1`. |
| `AWS_USER_POOL_ID` | Identificador del User Pool. |
| `AWS_USER_POOL_CLIENT_ID` | Identificador del App Client público, sin secreto. |
| `AWS_COGNITO_DOMAIN` | Valor de `HostedUiUrl` del stack. Es necesario para Google y Apple. |
| `AWS_AUTH_CALLBACK_URL` | Opcional. Por defecto `itsgymtastic://auth/callback`. Para OAuth web, apunta a un callback HTTPS autorizado que reenvíe `code` y `state` a `/#/auth/callback`. |

```sh
cp env.example.json env.json
flutter run --dart-define-from-file=env.json
flutter run -d chrome --web-port=3000 --dart-define-from-file=env.json
```

La app elige AWS si las cuatro variables obligatorias tienen valor. Si no, usa
Supabase cuando están presentes `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY`.
Sin esas configuraciones usa los mocks. Los identificadores públicos entran en
el binario. Las credenciales de AWS y los secretos de Google o Apple pertenecen
al despliegue del backend.

- Habilita registro por correo, verificación mediante **código** y
  `ALLOW_USER_PASSWORD_AUTH` en el App Client. El cliente necesita leer y
  escribir `email`, `name` y `custom:role`. Cognito debe enviar el OTP a través
  del proveedor de correo del User Pool. [Registro y confirmación de Cognito](https://docs.aws.amazon.com/cognito/latest/developerguide/signing-up-users-in-your-app.html)
- Para Google y Apple, configura los proveedores del User Pool y el flujo OAuth
  de código con PKCE con `openid email profile aws.cognito.signin.user.admin`.
  Registra exactamente el callback de la app en Cognito. Android y iOS ya
  registran el esquema móvil. [Authorization endpoint de Cognito](https://docs.aws.amazon.com/cognito/latest/developerguide/authorization-endpoint.html)
- Para recuperación con la pantalla actual, el correo debe enlazar hacia
  `itsgymtastic://auth/callback?type=recovery&email=<correo-codificado>&code=<OTP>`.
  Un puente HTTPS de la aplicación puede abrir ese enlace en móvil o dirigir
  a `/#/auth/callback` con los mismos parámetros en web. Configura un trigger
  `CustomMessage_ForgotPassword` con el correo de SES en modo `DEVELOPER` e
  inserta el `codeParameter` en el cuerpo del mensaje para que Cognito lo
  sustituya por el código. El template estándar del stack entrega un código a
  secas y la pantalla actual espera un enlace. El cliente comprueba la forma
  del enlace y Cognito valida el código al enviar la contraseña nueva.
  [Personalización de correo en Cognito](https://docs.aws.amazon.com/cognito/latest/developerguide/user-pool-lambda-custom-message.html)
- En web, autoriza el origen real de la app en API Gateway y en ambos buckets
  de S3. El API recibe POST con JSON y `Authorization`. S3 recibe PUT con
  bytes, `Content-Type` exacto y la longitud que genera la plataforma.
  Las imágenes de chat firmadas requieren acceso de lectura desde ese origen.
  [Subida prefirmada en S3](https://docs.aws.amazon.com/AmazonS3/latest/userguide/PresignedUrlUploadObject.html)

## Comportamiento de los adaptadores

- La API recibe la identidad mediante el ID token de Cognito. El `sub`
  corresponde al identificador del perfil, y `account/getProfile` aporta el
  rol y el onboarding vigentes. El access token autoriza cambios de cuenta
  en Cognito y `GlobalSignOut`. Un 401 de la API permite renovar la sesión y
  repetir la solicitud una vez. El cliente guarda la sesión por User Pool y
  App Client en `SharedPreferences` y la borra al salir o ante una revocación.
  `GetTokensFromRefreshToken` admite rotación si el pool la habilita.
  `GlobalSignOut` revoca tokens de Cognito. Las cookies del navegador de Hosted
  UI tienen su propia sesión. [Renovación de tokens](https://docs.aws.amazon.com/cognito/latest/developerguide/amazon-cognito-user-pools-using-the-refresh-token.html)
  [GlobalSignOut](https://docs.aws.amazon.com/cognito-user-identity-pools/latest/APIReference/API_GlobalSignOut.html)
- Registro envía un OTP y pasa por `ConfirmSignUp` antes de abrir sesión.
  Si se corrigen datos en ese paso, el cliente espera la confirmación para
  tocar los atributos y sincronizar el perfil. El cambio de email puede
  requerir una segunda verificación según la política del User Pool. El
  restablecimiento de contraseña intercambia el código del enlace con
  `ConfirmForgotPassword`. La entrega de correo y los proveedores externos se
  configuran en AWS.
- El chat sondea cada 3 segundos y los cambios de conversaciones, perfil de
  coach y bloqueos cada 15 segundos. Ambos intervalos se pueden ajustar en
  `AwsConfig`. Cancelar la escucha detiene el temporizador y descarta la
  respuesta pendiente. `RealtimeTransport` permite sustituir el sondeo.
- Los swipes nuevos viajan como `favorite` o `pass`. En esta rama Flutter,
  el enum todavía denomina `like` al valor que AWS recibe como `favorite`.
  Las estadísticas de favoritos de la API alimentan los campos vigentes de
  `CoachDashboardMetrics`.
- `AwsMediaStorage` pide una URL prefirmada por objeto, incluidos su ruta,
  MIME y tamaño. Para la galería obtiene el ID de la ficha del coach a
  partir del ID de perfil que entregan las pantallas. Avatares y galería
  devuelven la URL HTTPS de CloudFront. Chat y documentos devuelven una
  referencia privada resoluble por la API. JPEG, PNG y WebP tienen un límite
  de 5 MiB en fotos públicas y chat. Los documentos admiten PDF y esas
  imágenes hasta 20 MiB. La galería acepta videos MP4, MOV, WebM y 3GPP hasta
  50 MiB. El cliente usa los mismos bytes y clave si necesita reintentar.
  Reconoce JPEG, PNG y WebP por su firma cuando el selector entrega un nombre
  sin la extensión correspondiente.
  El callback opcional `onProgress` expone las fases, el intento y el tamaño.
  Las pantallas actuales muestran su propio estado de subida.

## Causas de los fallos actuales

### Autenticación con Supabase

- La pantalla de alta espera un código de **seis dígitos** y lo manda a
  `verifyOTP(..., type: signup)`. La configuración local desactiva la
  confirmación de correo, y el banco de pruebas E2E inicia GoTrue con
  autoconfirmación. Ambos caminos pueden iniciar sesión directamente y
  dejan el flujo OTP sin ejercitar. Con confirmaciones activadas, la
  plantilla de Supabase tiene que incluir el token numérico para que se
  pueda usar el campo de la pantalla.
  [Registro y OTP](../lib/app/auth/register_page.dart#L127)
  [Validación de seis dígitos](../lib/app/auth/register_page.dart#L165)
  [Adaptador Supabase](../lib/infrastructure/auth/supabase_auth_repository.dart#L109)
  [Confirmaciones locales](../supabase/config.jsonc#L261)
  [Arranque E2E](../supabase/tests/e2e_local.sh#L67)
- El SMTP local guarda el correo en su buzón de pruebas y el SMTP de
  producción está sin configurar en el archivo local. También falta el
  callback móvil en la lista de redirects de esa configuración, aunque el
  adaptador lo pasa al pedir la recuperación. Google y Apple en el
  adaptador Supabase devuelven un error directamente. La configuración
  del proyecto Supabase remoto requiere verificación independiente.
  [SMTP local](../supabase/config.jsonc#L122)
  [Redirects](../supabase/config.jsonc#L193)
  [SMTP de producción](../supabase/config.jsonc#L275)
  [OAuth y recuperación Supabase](../lib/infrastructure/auth/supabase_auth_repository.dart#L140)

### Fotos con Supabase

- Las pantallas sí pasan bytes y el identificador del perfil. El adaptador
  exige que el propietario coincida con el ID de Supabase Auth antes de subir.
  También filtra por extensión, MIME y tamaño. Una sesión incorrecta o un
  archivo cuyo nombre no conserva una extensión admitida falla antes de salir
  del dispositivo. La migración crea los buckets y las políticas de Storage.
  Su aplicación en el proyecto remoto y las respuestas HTTP de la subida
  reportada quedan pendientes de verificar. El E2E local usa una subida de
  avatar directa contra Storage y no ejecuta el selector del dispositivo.
  [Validación de Storage Supabase](../lib/infrastructure/services/supabase_media_storage.dart#L40)
  [Migración de buckets y permisos](../supabase/migrations/20261130000009_storage_realtime.sql#L2)
  [Subida E2E local](../test_e2e/smoke_test.dart#L185)
- En el onboarding y el perfil del coach, los controladores convierten
  cualquier excepción en un mensaje genérico. En estudiante, la subida y la
  escritura del perfil se ejecutan en el mismo bloque, por lo que un error
  al guardar puede presentarse después de una subida correcta. El selector
  de estudiante conserva `file.name` y pasa ese nombre al adaptador, al
  igual que el selector del coach. Esos puntos limitan el diagnóstico de una
  incidencia sin la respuesta HTTP o sin inspeccionar el archivo elegido.
  [Subida en onboarding coach](../lib/features/coach/controllers/coach_onboarding_controller.dart#L527)
  [Subida en perfil coach](../lib/features/coach/controllers/coach_profile_controller.dart#L262)
  [Subida y escritura de estudiante](../lib/features/student/profile/student_profile_form.dart#L176)
  [Selección de estudiante](../lib/features/student/profile/student_profile_form.dart#L248)
  [Selector compartido](../lib/features/messages/utils/media_picker_helper.dart#L84)
