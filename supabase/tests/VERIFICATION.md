# Verificación local del esquema

La entrega agrega las migraciones `20261130000005`–`20261130000015`, pruebas en `supabase/tests/`, la función `supabase/functions/delete-account/index.ts`, el seed ampliado y `docs/SUPABASE_CONTRACT.md`. Las migraciones aplicadas `20261129000001`–`20261129000004` no se editaron. Los cambios están limitados a `supabase/**` y el contrato.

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
supabase db push
supabase functions deploy delete-account
```

Estos comandos no cargan `supabase/seed.sql` en la nube. Se debe revisar el contrato y validar de extremo a extremo Auth, PostgREST, Realtime, Storage y la Edge Function en el entorno de destino antes de activar los adaptadores. No hay preguntas abiertas adicionales sobre el esquema; esas verificaciones siguen pendientes.
