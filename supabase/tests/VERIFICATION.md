# Verificación local del esquema

La entrega agrega las migraciones `20261130000005`–`20261130000017`, pruebas en `supabase/tests/`, la función `supabase/functions/delete-account/index.ts`, el seed ampliado y `docs/SUPABASE_CONTRACT.md`. Las migraciones aplicadas `20261129000001`–`20261129000004` no se editaron. Los cambios están limitados a `supabase/**` y el contrato.

## Comandos ejecutados

- `bash supabase/tests/local_stack.sh`: última ejecución exitosa. Crea red y contenedores efímeros `_gymder` con `docker run --pull=never` y las imágenes locales Postgres 17.12.0.000, GoTrue v2.198.0 y Storage v1.96.0; aplica todas las migraciones desde cero con `psql -v ON_ERROR_STOP=1`, ejecuta seed dos veces y verifica que no se actualicen de nuevo los coaches, ejecuta `access_rules.sql`, `plan_review_invariants.sql` y `popular_plan.sql` y hace competir dos transacciones por el quinto plan activo. Salida final: `Local schema tests and concurrent plan limit passed.` El script elimina solo los contenedores y la red que creó y los volúmenes anónimos de esos contenedores.
- `git diff --check`: ejecutado para comprobar whitespace; la comprobación final debe incluir también archivos nuevos ya agregados al índice.
- `docker image ls --format '{{.Repository}}:{{.Tag}}'` y `supabase --version`: se verificó disponibilidad de imágenes y CLI 3.4.0; no se arrancó el stack del CLI.
- `docker exec supabase_db_gymder psql -U postgres -d postgres ...`: se inspeccionó el contenedor previo. La ejecución inicial del test de planes dentro de un rollback fue exitosa pero no demostraba una instalación desde cero; la prueba reproducible anterior la sustituye.
- Hubo ejecuciones intermedias fallidas por el reinicio inicial de Postgres, un CTE de prueba colocado en una subconsulta, una expectativa de prueba que trataba como privado el avatar de un autor de reseña pública, y un tipo `varchar` incompatible en el RPC de interesados; se corrigieron y la ejecución final anterior pasó.

No se ejecutaron pruebas Flutter: no existe `.dart_tool/package_config.json` en este worktree y generarlo escribiría fuera del alcance asignado. No se ejecutaron el stack del CLI, PostgREST, el servicio Realtime, el runtime de la Edge Function ni operaciones o validaciones en la nube; la publicación Realtime y las políticas de Storage se comprobaron en SQL, no de extremo a extremo. La eliminación de cuenta no es una transacción única con Storage, y las URL firmadas pueden seguir válidas hasta su expiración tras un bloqueo. El contrato documenta estas limitaciones y la semántica de errores. No se instalaron ni descargaron imágenes o dependencias, no se utilizaron credenciales del proyecto y no se realizó push de Git.

## Despliegue posterior por el usuario, no ejecutado

Con autorización para modificar el proyecto remoto, desde la raíz y sustituyendo el marcador por la referencia real:

```sh
supabase link --project-ref <PROJECT_REF>
supabase db push --remote
supabase functions deploy delete-account
```

Estos comandos no cargan `supabase/seed.sql` en la nube. Se debe revisar el contrato y validar de extremo a extremo Auth, PostgREST, Realtime, Storage y la Edge Function en el entorno de destino antes de activar los adaptadores. No hay preguntas abiertas adicionales sobre el esquema; esas verificaciones siguen pendientes.

## Revisión posterior

Comando ejecutado: `bash supabase/tests/local_stack.sh`. Resultado de la última ejecución: `Delete-account CORS checks passed.` y `Local schema tests and concurrent plan and super-interest limits passed.` El script usa imágenes existentes con `--pull=never`, ejecuta las migraciones desde cero, seed repetido y en límites, las pruebas SQL, el manejador de la función con solicitudes y servicios simulados en Node, y las dos pruebas de concurrencia; `node --version` informó v24.22.1. Los ensayos intermedios encontraron expectativas obsoletas de seed y el trigger propio de Storage que impide borrar metadatos directamente: las pruebas ajustadas simulan la configuración del servicio para comprobar la política de borrado.

La siguiente matriz confirma que cada tabla pública tiene al menos un caso permitido y uno denegado ejecutados en la suite. `access_rules.sql` es la fuente principal; los nombres abreviados indican pruebas adicionales.

| Tabla | Permitido | Denegado |
| --- | --- | --- |
| `profiles` | editar rol propio | insertar o editar otro perfil |
| `coaches` | leer catálogo y editar ficha propia | escritura anónima o verificación propia |
| `plans` | crear planes propios | crear planes ajenos, exceder cinco |
| `coach_media` | agregar galería propia | agregar galería ajena |
| `favorites` | crear propio mediante swipe | insertar como otro usuario |
| `contact_requests` | crear propia, incluido super | crear como otro o superar cuota (`review_super_interest.sql`) |
| `conversations` | crear mediante RPC para participante | inserción directa o lectura de ajeno |
| `messages` | participante envía y lee | lectura de no participante o bloqueado |
| `reviews` | insertar con solicitud aceptada | insertar sin aceptación o duplicado |
| `notifications` | destinatario lee | inserción directa del cliente |
| `ads` | lectura anónima de anuncio activo | escritura anónima |
| `ad_events` | insertar impresión anónima | suplantar perfil |
| `student_profiles` | escribir propio | escribir ajeno o `ad_free` |
| `swipes` | crear mediante RPC | inserción directa o exceder límites |
| `coach_certifications` | escribir propias | escribir certificaciones ajenas |
| `coach_verifications` | enviar documentos propios mediante RPC | escribir estado verificado directamente |
| `coach_quick_replies` | escribir propias | escribir plantillas ajenas |
| `coach_profile_views` | insertar visita propia | suplantar visitante |
| `moderation_reports` | crear reporte propio | suplantación u objetivo inválido |
| `blocked_users` | insertar bloqueo propio | insertar por otro usuario |
| `device_push_tokens` | upsert propio | escribir token de otro |
| `user_consents` | upsert propio | escribir consentimiento de otro |
| `analytics_events` | insertar evento propio | suplantar usuario |

La vista `coach_stats` se lee anónimamente y se comprueba la revocación de INSERT, UPDATE y DELETE. `review_chat_media.sql` cubre carga, referencia falsificada, lectura del participante, no participante y bloqueo, y borrado del propietario; `review_account_cascade.sql` comprueba el borrado de Auth con las relaciones solicitadas; `review_seed.sql` verifica las cuatro fichas públicas, sus datos de elegibilidad, planes, anuncios y configuración de buckets.

Verificaciones que siguen pendientes: Flutter no se ejecutó porque no hay `package_config.json` en este worktree; tampoco se probaron PostgREST, el servicio Realtime, el runtime Edge ni el transporte HTTP real de Storage. Las pruebas de CORS usan Node con `fetch` simulado, no son un despliegue. Las URL públicas de avatares y galería siguen accesibles a quien las conozca incluso después de un bloqueo, y las URL firmadas privadas siguen vigentes hasta su expiración. No hay preguntas abiertas adicionales.

Después de que el usuario revise y autorice el destino, el comando exacto para aplicar el seed al proyecto remoto enlazado es `supabase db query --remote --file supabase/seed.sql`; no se ejecutó. El seed crea usuarios demo sin contraseña y actualiza las cuatro fichas demo, por lo que debe revisarse antes de utilizarlo en producción.

Se ejecutó `supabase db query --help` en modo de ayuda para confirmar la sintaxis del comando de seed remoto; no se ejecutó la consulta ni ningún comando de cambio contra la nube. `git diff --cached --check` se usa antes de cada commit para verificar whitespace.

## Eventos anónimos con sesión

La migración `20261130000017` actualiza las políticas de inserción de `ad_events` y `analytics_events` para aceptar null o el identificador del usuario autenticado sin permitir suplantación. `anonymous_events.sql` prueba ambos valores permitidos con sesión, null sin sesión, deniega IDs de otras personas en ambos roles y conserva la validación del anuncio. La ejecución de `bash supabase/tests/local_stack.sh` pasó desde cero, incluida `anonymous_events.sql`, con salida final `Local schema tests and concurrent plan and super-interest limits passed.`; no se ejecutó ningún comando remoto ni se descargó ninguna imagen.

## Integración contra el servidor local

`bash supabase/tests/e2e_local.sh` levanta Postgres, GoTrue, PostgREST, Storage, Realtime y Kong con las imágenes ya presentes (`--pull=never`), aplica todas las migraciones y el seed, y ejecuta `test_e2e/` con los adaptadores reales a través de HTTP y WebSocket. Las claves se generan en cada ejecución y no se guardan. Última ejecución: 4 pruebas aprobadas, como visitante, estudiante y coach.

Defectos que solo aparecieron contra el servidor real, ya corregidos:

- Ningún coach nuevo podía crear su ficha (`20261130000018`).
- Tras bloquear a un coach no se podía consultar ni deshacer el bloqueo por su id (`20261130000019`).
- Guardar un precio en una ficha nueva violaba la restricción de moneda.
- Algunos rechazos llegaban a las pantallas como errores sin traducir.
- Un mensaje enviado mientras se abría el chat podía perderse hasta el siguiente.

No se ejercitaron: la Edge Function `delete-account` (arrancarla podría descargar módulos), correo (confirmación, código y recuperación), OAuth de Google y Apple, entrega de push, ni la reconexión de Realtime tras una caída.
