# Inventario Ola 0: EFT ARY1102 CleanMarket Fintech SpA

Fuente: inventario de solo lectura del agente `explorador` (2026-12-02). Rutas relativas a `EFT/`.

## 1. Estructura y ZIP
- En la raíz está `desarrolloappEFT_v3.zip` y una carpeta `desarrolloappEFT/` (sin sufijo `_v3`). No se verificó que la carpeta corresponda al ZIP v3.
- `EFT_ARY1102_ARQUITECTURA_CLOUD_Estudiante_v3.pdf`: solo PDF, no leído.
- `eft_ary1102_arquitectura_cloud.md`: pauta docente v3, leída.
- Contenido de `desarrolloappEFT/`: `README.md`, `init.sql`, `docker-compose.yml`, `package.json`, `package-lock.json`, `.gitignore`, `microserviciosEKSBackend/`, `lambda/`, `S3Frontend/`, `k8s/`, `scripts/`, `tests/`.
- No existen: diagramas previos, informe previo, Terraform/CloudFormation, `.github`, `docs/00-contrato-arquitectura.md`.

## 2. Pauta docente (`eft_ary1102_arquitectura_cloud.md`, versión docente v3, 30-11-2026)
- Rúbrica (l.302-320):
  - Encargo, 30 % (5 % c/u): IE1.1.1, IE1.2.2, IE1.3.1, IE2.1.2, IE3.1.2, IE4.1.2.
  - Presentación, 70 %: IE2.2.1 10 %, IE2.3.1 15 %, IE3.2.2 10 %, IE3.3.1 15 %, IE4.2.1 10 %, IE4.3.1 10 %.
  - 60 pts = nota 4,0 (l.193-196).
- Informe: PDF o Word, máx. 30 páginas (l.54, 136). Portada, Índice, Introducción, Desarrollo 1.1–1.12, Conclusiones, Bibliografía APA v7 (l.137).
- Apartados: 1.1 IE1.1.1 (l.63), 1.2 IE1.2.2 (l.68), 1.3 IE1.3.1 (l.73), 1.4 IE2.1.2 (l.78), 1.5 IE2.2.1 (l.83), 1.6 IE2.3.1 (l.89), 1.7 IE3.1.2 (l.94), 1.8 IE3.2.2 (l.99), 1.9 IE3.3.1 (l.104), 1.10 IE4.1.2 (l.109), 1.11 IE4.2.1 (l.114), 1.12 IE4.3.1 (l.119).
- Checklist: l.172-183 y l.355-358.
- Defensa de 10 min (l.166): 2 arquitectura, 3 aplicación, 3 recuperación e idempotencia en vivo, 2 dos preguntas (l.352, l.281).
- Pruebas V3:
  - HPA en 3 fases (antes/durante/después) con registro fechado (l.278, l.335-338).
  - Eliminación de un pod sin borrar el Deployment ni `--force`, con UID, tiempos y HTTP (l.279, l.340-343).
  - Idempotencia por `orderId` en SQS con una sola fila en RDS (l.280, l.345-348).

## 3. Microservicios (EKS)
| Nombre | Ruta | Puerto | Endpoints | Env vars |
|---|---|---|---|---|
| get-products | `microserviciosEKSBackend/get-products/` | 3001 | GET `/api/products`, GET `/api/products/:id`, GET `/health` | DB_HOST, DB_USER, DB_PASS, DB_NAME, DB_PORT, PORT |
| create-product | `.../create-product/` | 3002 | POST `/api/products`, `/health` | igual |
| update-product | `.../update-product/` | 3003 | PUT `/api/products/:id`, `/health` | igual |
| delete-product | `.../delete-product/` | 3004 | DELETE `/api/products/:id`, `/health` | igual |

- Node.js (express, mysql2, cors). Dockerfile: `node:22-alpine`, `EXPOSE` 3001-3004, `CMD ["node","index.js"]`.
- k8s: replicas 2, imagen `<ACCOUNT_ID>.dkr.ecr.us-east-1.amazonaws.com/cleanmarket-<svc>:latest`, probes en el puerto del servicio. Bloque `resources` sin verificar.

## 4. Lambdas
| Código (pauta) | Ruta | Runtime | Trigger | Env vars | Recursos |
|---|---|---|---|---|---|
| procesar-carrito (Cart) | `lambda/procesar-carrito/index.js` | nodejs22.x | API GW `/api/cart` GET/POST, `/api/cart/{productId}` DELETE | TABLE_NAME (`carrito-cleanmarket`) | DynamoDB PK `userId`, SK `PRODUCT#id`, TTL 86400 s |
| crear-orden (Create-Order) | `lambda/crear-orden/index.js` | nodejs22.x | POST `/api/orders` (202), GET `/api/orders/{orderId}` | TABLE_NAME, QUEUE_URL | DynamoDB `ORDER#<id>` pendiente, TTL 30 días; SQS send; 503 si falla el envío; nuevo `ORD-`+UUID por POST |
| procesar-orden (Process-Order) | `lambda/procesar-orden/index.js` | nodejs22.x, timeout 60 s | SQS, batchSize 1, visibilidad 360 s, maxReceiveCount 3 | DB_HOST, DB_USER, DB_PASS, DB_NAME, DB_PORT, TABLE_NAME | RDS `INSERT ... ON DUPLICATE KEY UPDATE`; DynamoDB delete condicional por `version`; update a `procesado` |

- Idempotencia: UNIQUE `ordenes.order_id` + ON DUPLICATE KEY; log con messageId.

## 5. SQL (`init.sql`)
- BD `cleanmarket`.
- `productos`: id, nombre, descripcion, precio DECIMAL(10,2), stock, categoria, imagen_url, created_at, updated_at.
- `ordenes`: id, order_id UNIQUE, user_id, total, estado ENUM('pendiente','procesado','enviado','entregado'), items JSON, created_at, processed_at, updated_at.
- 5 productos semilla; el INSERT no es idempotente.

## 6. Frontend (`S3Frontend/`)
- `index.html`, `css/styles.css`, `js/app.js`, `js/config.js` (+ `Dockerfile`/`nginx.conf` solo para uso local).
- `scripts/configure-frontend.py` reescribe `config.js` con la URL del stage (`https://`, sin `/api`).
- Polling de estado de orden: 30 intentos.

## 7. Otros artefactos
- `k8s/`: namespace `cleanmarket`, configmap (`<RDS_ENDPOINT>`), secret de ejemplo, `init-db-job.yaml`, ingressclass `eks.amazonaws.com/alb` (EKS Auto Mode), ingress ALB internet-facing, 4 HPA (min 2, max 5, CPU 70 %, scaleDown 60 s).
- `scripts/`: `create-api.py`, `configure-frontend.py`, `ecr-push.sh`, `package-lambdas.sh`, `deploy-guide.md`, `lab/infra.py` (VPC 10.36.0.0/22; públicas .0.0/25 y .0.128/25; APP .1.0/25 y .1.128/25; DATA .2.0/25 y .2.128/25; RDS db.t3.micro MultiAZ gp2 20 GiB cifrado; DynamoDB; SQS + DLQ), `lab/compute.py`, `lab/functions.py`, `lab/render.py`.
- `tests/`: `architecture.py` (recover/load), `idempotency.py`, `flows.test.cjs`, `e2e.py`, `browser.test.cjs`.

## 8. Inconsistencias y riesgos
1. Nombres de Lambda distintos entre pauta y código.
2. Credenciales por defecto en el repo (`alumno123`, `root123`) en `index.js`, `docker-compose.yml` y `k8s/secret.yaml`.
3. Semillas de `init.sql` no idempotentes.
4. `procesar-orden` l.22: UpdateCommand sin ConditionExpression.
5. El precio viene del cliente (limitación declarada en README).
6. Sin idempotencia entre POST distintos (coincide con la pauta).
7. Puertos y tablas coherentes en todas las capas.
8. Una sola NAT Gateway (SPOF); el máximo del node group no implica autoscaling de nodos.

## Decisiones del usuario (2026-12-02)
1. Lambdas: se mantienen los nombres del código y el informe documenta la equivalencia con la pauta (procesar-carrito = Cart, crear-orden = Create-Order, procesar-orden = Process-Order).
2. Credenciales: se quitan del código y se manejan como secretos. Todo el proyecto queda en un repositorio de GitHub y se despliega con un workflow de GitHub Actions.
3. ALB: EKS Auto Mode con IngressClass `eks.amazonaws.com/alb`.
4. Fuentes: `desarrolloappEFT/` corresponde al ZIP v3 y la pauta `.md` es suficiente (no hace falta el PDF).

## Pendientes
- PDF sin convertir.
- Verificar que `desarrolloappEFT/` corresponde al ZIP v3.
- Sin revisar en detalle: `deploy-guide.md` l.200-330, `README.md`, `tests/e2e.py`, `tests/browser.test.cjs`, `ecr-push.sh`, `package-lambdas.sh`, `scripts/lab/*.py`, `package.json`, `resources` de los Deployments.
