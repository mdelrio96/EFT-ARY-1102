# Auditoría inicial del código base (Ola 1), EFT ARY1102 CleanMarket Fintech SpA

Fecha: 2026-12-02. Alcance: `desarrolloappEFT/` (lectura estática, sin ejecutar). Rutas relativas a `desarrolloappEFT/`.

**Leído completo:** los 4 `index.js` de EKS, las 3 lambdas, `init.sql`, `docker-compose.yml`, `k8s/secret.yaml`, `configmap.yaml`, `ingress.yaml`, `ingressclass.yaml`, `hpa.yaml`, `init-db-job.yaml`, `get-products-deployment.yaml`, `scripts/create-api.py`, `configure-frontend.py`, `scripts/lab/infra.py`, `compute.py`, `functions.py`, `tests/architecture.py`, `idempotency.py`, `flows.test.cjs`, `S3Frontend/js/app.js`, `.gitignore`, y pauta líneas 270-358.

**No leído (no verificado):** `scripts/lab/render.py`, `package-lambdas.sh`, `ecr-push.sh`, `README.md`, `deploy-guide.md`, `tests/e2e.py`, `tests/browser.test.cjs`, los otros 3 Deployments, `nginx.conf`, `index.html`. El contenido de `.lab-private/` y la existencia de `dist/` no se verificaron.

## 1. Hallazgos

| ID | Sev. | Archivo:línea | Descripción | Corrección propuesta |
|---|---|---|---|---|
| H01 | alta | `lambda/procesar-carrito/index.js:35-36`; `lambda/crear-orden/index.js:32` | El precio lo decide el cliente. El carrito acepta cualquier `precio`>0 y `crear-orden` suma ese valor. No se valida que `productId` exista ni que el precio coincida con RDS. | Recalcular total desde RDS en `procesar-orden` y rechazar si difiere, o declararlo como limitación en el informe (el README ya lo hace). |
| H02 | alta | `k8s/secret.yaml:9-12`; `docker-compose.yml:11,13,49,67,85,103` | Credenciales versionadas: `alumno123` (base64 y claro) y `root123`. | Quitar `secret.yaml`. Crear el Secret de K8s en el workflow de GitHub Actions desde secretos del repo. En compose usar `${DB_PASS}` desde `.env`. |
| H03 | alta | `microserviciosEKSBackend/*/index.js:8` (4 archivos) | Fallback `process.env.DB_PASS \|\| 'alumno123'`: si falta la variable, conecta con credenciales por defecto. | Eliminar fallbacks y fallar al arrancar si faltan variables. |
| H04 | alta | `scripts/create-api.py:27-31` | Sin autenticación en escritura (POST/PUT/DELETE productos y carrito, `authorizationType='NONE'`). `userId` lo elige el cliente. | API Key + usage plan en escrituras de productos. Documentar en la matriz de seguridad que no hay IdP. |
| H05 | alta | `scripts/create-api.py:36`; `k8s/ingress.yaml:9` | API GW llama al ALB por HTTP plano y el ALB es `internet-facing`: se puede saltar API GW. | Restringir SG del ALB o documentar riesgo y mitigación. |
| H06 | alta | `lambda/crear-orden/index.js:34-37` | Dos POST concurrentes con el mismo carrito generan dos `orderId` distintos y ambas órdenes se procesan. | Aceptar y documentar (la pauta trata un POST con otro `orderId` como otra compra), o marcar el carrito con escritura condicional antes de crear la orden. |
| H07 | media | `lambda/procesar-orden/index.js:22` | `UpdateCommand` sin `ConditionExpression`: si el ítem `ORDER#id` no existe, DynamoDB lo crea como ítem fantasma sin `expiresAt`. RDS no se ve afectado. | `ConditionExpression:'attribute_exists(productId)'` y capturar `ConditionalCheckFailedException` como no fatal. |
| H08 | media | `lambda/procesar-orden/index.js:9,14` | El mensaje SQS se confía: `total` solo se valida como número finito y no se contrasta con `items`. | Recalcular `total` desde `items`. Ver H01. |
| H09 | media | `lambda/crear-orden/index.js:14-15,20` | Sin autenticación: quien conozca un `userId` lee y crea órdenes de esa sesión. Fallback débil `Date.now()+Math.random()` en `app.js:6`. | Documentar como limitación del lab (el `userId` identifica sesión, no autentica). |
| H10 | media | `microserviciosEKSBackend/*/index.js` (catch) | Se filtra `error.message` al cliente (`detalle`). La conexión no se cierra si hay excepción. | Mensaje genérico al cliente, detalle al log, cerrar conexión en `finally`. |
| H11 | media | `microserviciosEKSBackend/*/index.js:12-17` | Una conexión nueva por request. Con `architecture.py load` (48 workers) puede agotar `max_connections` de db.t3.micro y generar 500 que distorsionan el HPA. | `mysql.createPool({connectionLimit:5})` por servicio. |
| H12 | media | `create-product/index.js:13-14`; `update-product/index.js:14-15` | `!precio` rechaza 0 con mensaje equivocado; `precio` y `stock` no se validan como número; `stock` negativo pasa; sin límite de largo. | Validar `Number.isFinite(precio)&&precio>0`, `Number.isInteger(stock)&&stock>=0`, `nombre` string ≤255; responder 400. |
| H13 | media | `update-product/index.js:17-19`; `delete-product/index.js:14-16` | SELECT y luego UPDATE/DELETE no atómicos. `id` sin validar. | Ejecutar UPDATE/DELETE y responder 404 si `affectedRows===0`. Validar `/^\d+$/`. |
| H14 | media | `lambda/procesar-orden/index.js`; `crear-orden/index.js:21`; `app.js:73-81` | Sin estado de fallo: si el mensaje cae en DLQ la orden queda `pendiente` indefinidamente. Stock no se descuenta (no verificado si la pauta lo exige). | Documentar el caso DLQ en la explicación de reintentos. |
| H15 | media | `scripts/lab/functions.py:26`; `scripts/lab/infra.py:57` | Usuario maestro `alumno` de RDS usado por EKS y Lambda (sin mínimo privilegio). `DB_PASS` en variables de entorno de la Lambda. | Usuarios de aplicación con `GRANT` limitado a `cleanmarket.*` desde el Job de init. |
| H16 | media | `tests/idempotency.py:5-24` | La rama `--order-id` es inutilizable: siempre termina en `SystemExit`. | Eliminar el argumento o implementar la reutilización. |
| H17 | media | `tests/idempotency.py:26-29` | El "evento original" se reconstruye desde `GET /api/cart`, no es el mensaje SQS real. La pauta (l.346) pide el evento original. | Guardar el payload exacto que `crear-orden` envía (log o copia en el producer). |
| H18 | baja | `k8s/ingress.yaml:12-15` | Cuatro reglas con mismo `path`, diferenciadas por anotaciones `conditions.*`. Compatibilidad con EKS Auto Mode no verificada. | Verificar al desplegar; si falla, enrutar por API GW hacia un único Service. |
| H19 | baja | `lambda/crear-orden/index.js:3`; `lambda/*/index.js` | Import sin uso. CORS `*` en Lambdas, servicios y API GW. | Restringir al origen del sitio S3. |
| H20 | baja | `init.sql:36-41` | Semillas no idempotentes: re-ejecutar el Job duplica 5 productos. | `INSERT ... SELECT ... WHERE NOT EXISTS` o `UNIQUE(nombre)` + `INSERT IGNORE`. |
| H21 | baja | `init.sql:14-15,22-33` | `stock INT` admite negativos; sin índices en `ordenes.user_id` ni `estado`; `TIMESTAMP` con límite 2038; charset del Job sin verificar. | `stock INT UNSIGNED`, `INDEX idx_user (user_id)`, `CHECK (precio>0)`, `--default-character-set=utf8mb4`. |
| H22 | baja | `k8s/get-products-deployment.yaml:56-61` | Solo `readinessProbe`; `/health` no consulta la BD; imagen `:latest`. | Agregar `livenessProbe` y tag por SHA del commit en el workflow. |

**Verificado sin hallazgo:**
- Sin inyección SQL: todas las consultas usan parámetros `?`.
- `.gitignore` excluye `.env`, `.lab-private/`, `dist/`, `node_modules/`, `.test-results/`.
- Códigos HTTP del CRUD coherentes (201, 400, 404, 500).
- Idempotencia en RDS: `ordenes.order_id` es UNIQUE (`init.sql:25`) y `procesar-orden:14` usa `ON DUPLICATE KEY UPDATE order_id=order_id`.
- Orden de efectos en `procesar-orden`: RDS, luego borrado condicional del carrito, luego `procesado` en DynamoDB. Si RDS falla, el mensaje se reintenta (`flows.test.cjs:51-58`).

## 2. Idempotencia y flujo asíncrono

- RDS correcto. H07 deja basura en DynamoDB pero no rompe unicidad.
- `POST /api/orders` devuelve 202 con `estado:'pendiente'`; `GET /api/orders/{orderId}?userId=` devuelve `pendiente` o `procesado`. `procesado` solo se escribe tras commit en RDS. Si falla SQS, 503 con `orderId` (`crear-orden:42`). Polling 30×2 s (`app.js:73`).
- Incoherencias menores:
  - El GET exige `userId` por query (no está en la pauta).
  - La orden en RDS nace `procesado`; `pendiente` vive solo en DynamoDB.
  - Visibilidad 360 s con timeout 60 s cumple la regla 6×: hay que explicarlo en la defensa.

## 3. Cumplimiento de pruebas V3

### 3.1 HPA en 3 fases (`tests/architecture.py load`): cubre parcialmente
Cubre: baseline, carga hasta ver aumento de `desired` y `available`, cooldown; muestras con `utc`, `hpa.status`, UIDs de pods, contadores.
Falta:
- F1: parámetros de la prueba (workers, duración, namespace) en el JSON (l.337).
- F2: `hpa.spec`, CPU solicitada/límite, objetivo, min/max (l.336).
- F3: campo `phase` por muestra (antes/durante/después).
- F4: CPU real por pod (`kubectl top pods`).
- F5: códigos HTTP y tipos de error; `except Exception: pass` (`architecture.py:26`) descarta la causa.
- F6: `if scaled: break` puede cortar la fase "durante" demasiado pronto.
- F7: falla si el baseline ya tiene `desired>2`.
- F8: no registra número de nodos (l.338).
- F9: no mide concurrencia Lambda (explicación, no registro).
- F10: HPA sin `behavior.scaleUp` explícito.

### 3.2 Eliminación de pod (`architecture.py recover`): cubre en buena parte
Cubre: `kubectl delete pod --wait=false`, sin `--force` ni borrar el Deployment (`architecture.py:34`); UID, nodo, UIDs de reemplazo, `recovery_seconds`; consultas cada 0,25 s a `/api/products`.
Falta:
- R1: marca UTC exacta de la eliminación.
- R2: comando literal ejecutado.
- R3: consultas separadas antes/durante/después con timestamp y código HTTP (l.342).
- R4: una hebra a 4 req/s puede no mostrar interrupciones breves.
- R5: no registra transición `Terminating` ni eventos de Kubernetes.
- R6: supone dos réplicas disponibles; falla si el HPA dejó más.

### 3.3 Idempotencia (`tests/idempotency.py`): cubre en buena parte
Cubre: `rows_before==1`, reenvío por SQS del mismo `orderId`, correlación por `messageId` en CloudWatch, verificación de una fila, `.event.json`.
Falta:
- I1: evento reconstruido, no original (H17).
- I2: consulta SQL y resultado completo antes/después (l.347).
- I3: estado de DLQ y profundidad de cola tras el reenvío.
- I4: marcas UTC y contenido de líneas de log.
- I5: rama `--order-id` inútil (H16).
- I6: requiere `kubectl exec` en el pod `get-products`.
- I7: espera 60 s por la línea de log sin verificar errores del Lambda.

### 3.4 Otras pruebas
- `flows.test.cjs` usa mocks: regresión de lógica, no evidencia en AWS. No cubre H06 ni H07.
- `e2e.py` y `browser.test.cjs`: no leídos.

## 4. Compatibilidad con Learner Lab

| Aspecto | Estado |
|---|---|
| Runtime `nodejs22.x` | Usado en `functions.py:15`. Disponibilidad en el lab: no verificado. |
| Rol `LabRole` | Usado en Lambdas (`functions.py:6`). Coherente. |
| Roles EKS | `infra.py:28-30` busca `LabEksClusterRole`/`LabEksNodeRole` por nombre; si no existen falla en `next()` sin mensaje claro. No verificado. |
| EKS Auto Mode | `compute.py:18` activa `computeConfig` con `nodePools:[]`, y `compute.py:17` crea además un managed nodegroup `t3.medium` (2-4). Mezcla dos modelos. Hay que aclarar en el informe qué hace cada uno. Permisos del rol del clúster no verificados. |
| Versión de clúster | `version='1.35'` (`infra.py:50`). Disponibilidad: no verificado. |
| Límite de 9 instancias | Nodos 2 (máx. 4) + RDS Multi-AZ (2) = 6 máx. Cumple si el límite es 9 (dato de otra asignatura, no verificado para EFT). |
| RDS | `db.t3.micro`, MySQL, gp2 20 GiB, cifrado, `MultiAZ=True`, backup 1 día (`infra.py:57`). Si el lab bloquea Multi-AZ, `create-db-instance` falla. No verificado. |
| Concurrencia Lambda | `ReservedConcurrentExecutions=5` en 3 funciones (`functions.py:26`). Si la cuota de cuenta es baja, puede fallar. No verificado. |
| Red | VPC `10.36.0.0/22` y seis `/25` sin solape (`infra.py:39`). Una sola NAT en `pub0` (SPOF). Endpoint gateway DynamoDB (`compute.py:8`). |
| Container Insights | Excepción declarada en la pauta (l.282). Documentar alternativa. |
| metrics-server | Addon EKS (`compute.py:21`), necesario para el HPA. Funcionamiento no verificado. |

## 5. Correcciones para Ola 2
1. Credenciales (H02, H03, H15): quitar `secret.yaml` y fallbacks; Secret desde GitHub Actions; usuarios de aplicación.
2. Idempotencia (H07): `ConditionExpression` en `procesar-orden:22`.
3. Precio y total (H01, H08): recalcular `total` o declarar la limitación.
4. Servicios EKS (H10-H13): pool, `finally`, errores genéricos, validaciones, `affectedRows`.
5. Seguridad API (H04, H05): API Key en escrituras y restricción del SG del ALB, o matriz que declare el riesgo.
6. `init.sql` (H20, H21): semillas idempotentes, `UNSIGNED`, índices, charset.
7. `architecture.py` (F1-F8, R1-R5): `phase`, parámetros, `hpa.spec`, recursos, nodos, HTTP por fase, UTC, comando, `kubectl top`, CSV.
8. `idempotency.py` (I1-I5, H16, H17): payload real, SQL antes/después, DLQ y cola, UTC, logs; arreglar o eliminar `--order-id`.
9. K8s (H18, H22): `livenessProbe`, tag por SHA, validar anotaciones con Auto Mode.
10. Learner Lab: verificar rol del clúster, versión EKS y cuota Lambda antes de desplegar. Aclarar si los pods corren en nodegroup o en Auto Mode.
11. Informe: equivalencia de nombres de Lambda, SPOF de NAT única, falta de estado de fallo (H14), distinción pods/nodos en HPA.
