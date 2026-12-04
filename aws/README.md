# Its Gymtastic · Backend serverless en AWS

Backend de la app. El contrato de la API está en `API.md`.

## Arquitectura
- **Autenticación:** Cognito User Pool (correo + contraseña, código OTP, recuperación, Google y Apple como IdP federados).
- **API:** API Gateway HTTP API con authorizer JWT de Cognito, `POST /v1/{puerto}/{método}`.
- **Cómputo:** Lambda Python 3.12 (arm64), solo `boto3` del runtime.
- **Datos:** Aurora Serverless v2 PostgreSQL con RDS Data API (sin VPC en las Lambdas) y pausa automática.
- **Archivos:** S3 + CloudFront (OAC), subida con URL prefirmada (`/v1/media/presign`).

## Estructura
- `iac/`: plantillas CloudFormation `storage`, `data`, `auth`, `api`.
- `lambda/`: código de las funciones. `db/migrations`: esquema PostgreSQL. `db/tests`: reglas de negocio en SQL.
- `scripts/`: `package.sh` (empaqueta y sube el zip), `migrate.py` (aplica migraciones por Data API), `smoke.sh` (prueba de extremo a extremo en un stack desplegado).
- `tests/`: pruebas unitarias de las Lambdas con un doble de Data API.

## Orden de despliegue (dev)
1. `storage.yaml` → salidas `ArtifactBucket`, `PublicBucket`, `CloudFrontUrl`.
2. `scripts/package.sh <ArtifactBucket>` → imprime la clave del zip (`ArtifactKey`).
3. `data.yaml` → `ClusterArn`, `DbSecretArn`, `DatabaseName`. Luego `scripts/migrate.py` aplica `db/migrations/*.sql`.
4. `auth.yaml` (parámetros del paso 2 y 3) → `UserPoolId`, `UserPoolClientId`, `HostedUiUrl`.
5. `api.yaml` → `ApiUrl`.
6. `scripts/smoke.sh` valida registro, login, presign, subida y lectura.

Valores que necesita la app: `AWS_API_URL`, `AWS_REGION`, `AWS_USER_POOL_ID`, `AWS_USER_POOL_CLIENT_ID`, `AWS_COGNITO_DOMAIN`.

## Verificado
- `python3 -m unittest discover -s aws/tests`: 18 pruebas en verde.
- `db/tests/run.sh` contra Postgres local en Docker: todas las reglas en OK (planes, popular, bloqueos, cascada de cuenta, favoritos y swipes, registro de coach, eventos anónimos).

## Despliegue de dev (comprobado el 4 de diciembre de 2026)
- Los stacks `gymder-dev-storage`, `gymder-dev-data`, `gymder-dev-auth` y `gymder-dev-api` están en `CREATE_COMPLETE` en `us-east-1`.
- La API responde 401 a una petición sin token.

## Datos de demostración (solo dev)
`DEMO_PASSWORD='...' python3 aws/scripts/seed_demo.py --profile gymder-deployer` crea 6 coaches y 4 estudiantes ficticios con fotos de Unsplash, planes, favoritos, solicitudes, chats y reseñas. Los correos usan el simulador de Amazon SES (`success+<alias>@simulator.amazonses.com`). La contraseña no se guarda en el repositorio. No ejecutar en prod.

## No verificado
- `scripts/smoke.sh` y los recorridos de la app contra el despliegue.
- WebSocket de tiempo real: pendiente; el cliente usa polling.
- Google y Apple como IdP (requieren credenciales reales), dominio propio y SES para el correo.
- Estimación de costo en reposo: S3, CloudFront y Cognito casi sin costo; Aurora con pausa automática no cobra cómputo mientras está pausada, solo almacenamiento.
