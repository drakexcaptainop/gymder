# Its Gymtastic · Pendientes de integración

Estado al 30 de noviembre de 2026. El contrato remoto está en `docs/SUPABASE_CONTRACT.md`.

Con ambas variables de configuración Supabase, la aplicación compone los adaptadores remotos; sin ambas utiliza los mocks. La sesión identifica a la persona mediante `profiles.id`; las pantallas del coach resuelven su `coaches.id` distinto. El catálogo público se puede consultar sin iniciar sesión. Los formularios de incorporación guardan el perfil antes de marcar el onboarding como completado. Las imágenes del chat se vuelven a consultar mientras está abierto y al reanudar la aplicación.

## Pendiente de comprobar

- No se ha probado esta integración de pantallas contra un servidor real ni se ha recorrido manualmente en un dispositivo. Probar registro, sesión, onboarding, catálogo anónimo, cambio de rol y cambio de cuenta; crear y editar perfiles, subir imágenes, solicitar contacto, aceptar, conversar, reabrir un chat tras 60 segundos, bloquear y reseñar. Verificar errores de red, permisos y estados vacíos.
- El indicador de onboarding de autenticación usa metadatos generales del usuario; al cambiar por primera vez de rol no determina de forma independiente si se completó el onboarding del nuevo rol. Revisar ese flujo antes de producción.
- Verificar en el servidor el máximo de cinco planes activos, chat directo solo con mensajes abiertos, reseñas tras solicitud aceptada y bloqueos en ambas direcciones, además de RLS y Realtime. Las URLs públicas de avatares y galería no son privadas.
- Validar provisión de tokens y entrega real de push, OAuth, enlaces de recuperación y borrado de cuenta; el adaptador de tokens por sí solo no demuestra entrega a dispositivos.
- Revisar en todas las pantallas los errores de red y las operaciones rechazadas; la cobertura automatizada no demuestra todos los recorridos de interfaz.
- Faltan ubicación y distancia reales, red publicitaria externa, textos legales finales y comprobaciones de publicación en dispositivos. La comparación de publicidad está en `docs/MONETIZACION_PUBLICIDAD.md`; la lista de iOS está en `docs/IOS_RELEASE.md`.

Para trabajar sin descargas usar `flutter pub get --offline`, `flutter analyze --no-pub` y `flutter test --no-pub`. No se ha ejecutado una compilación en esta integración.
