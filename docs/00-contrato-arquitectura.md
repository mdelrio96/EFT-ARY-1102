# Contrato de arquitectura: CleanMarket Fintech SpA (EFT ARY1102)

Versión 1.0, 2026-12-02. Rutas relativas a `EFT/`. Código en `desarrolloappEFT/`, pauta en `eft_ary1102_arquitectura_cloud.md`. Región us-east-1, AZ us-east-1a y us-east-1b.

**Decisiones cerradas (no se reabren):**
- Lambdas: `procesar-carrito` = Cart, `crear-orden` = Create-Order, `procesar-orden` = Process-Order. El informe documenta la equivalencia.
- Credenciales fuera del código y de los manifiestos, manejadas como secretos. Proyecto en GitHub, despliegue con GitHub Actions.
- ALB con EKS Auto Mode e IngressClass `eks.amazonaws.com/alb` (`k8s/ingressclass.yaml` l.1-18).

**Hallazgos críticos antes de implementar:**
1. `infra.py` guarda el estado en `.lab-private/aws-state.json` (l.4-11). En un runner efímero de GitHub Actions se pierde y cada ejecución intentaría crear recursos duplicados.
2. API GW llama al ALB por HTTP plano (`create-api.py` l.36) y el ALB público es alcanzable directamente.
3. `procesar-orden` l.22 hace UpdateCommand sin ConditionExpression. Si el ítem `ORDER#` expiró, el reenvío crea un ítem huérfano sin TTL.

**Decisiones de implementación (2026-12-02):**
- NAT: el Lab permite un solo NAT y un solo EIP. Se mantiene un NAT en pub-0 como excepción documentada (ver 1.3 y sección 5). Restricciones completas del Lab en `lab.md`.
- Despliegue: toda la infraestructura se crea desde GitHub Actions; no hay recursos creados todavía. El manejo de estado sigue el patrón de las evaluaciones anteriores de `Arquitectura-Cloud/`.
- Correcciones en código: `procesar-orden` con `ConditionExpression` y validación de total con precios de RDS; semillas idempotentes en `init.sql`; sin credenciales por defecto (fallar si faltan variables); pool de conexiones y validaciones en los 4 servicios.
- Endurecimiento del ALB: API GW agrega un header secreto en la integración y el Ingress solo acepta requests con ese header (condición `http-header`). El valor del header lo genera Terraform (`random_password.origin_verify`) y vive solo en el estado cifrado.
- Base de datos: usuario maestro solo para el Job de esquema; usuario de aplicación con permisos DML sobre `cleanmarket.*` para EKS y Lambda.
- Lambda: sin concurrencia reservada (lab.md: 10 ejecuciones en la cuenta); trigger SQS con `batch_size 1` y `maximum_concurrency 2`.
- Nodos EKS `t3.medium` x86 (AL2023), RDS `db.t3.micro` gp2 (lab.md: RDS solo gp2).

## 1. Topología de red

### 1.1 Direccionamiento
VPC `10.36.0.0/22` (`scripts/lab/infra.py` l.32): 1.024 direcciones. DNS support y hostnames habilitados (l.33-34).

| Capa | Subred | AZ | CIDR | IPs usables | Uso | Evidencia |
|---|---|---|---|---|---|---|
| Pública | pub-0 | us-east-1a | 10.36.0.0/25 | 123 | ALB, NAT GW | infra.py l.37-41 |
| Pública | pub-1 | us-east-1b | 10.36.0.128/25 | 123 | ALB (y NAT-b si se aprueba) | infra.py l.37-41 |
| Privada APP | app-0 | us-east-1a | 10.36.1.0/25 | 123 | Nodos EKS, pods, ENI de Lambda `procesar-orden` | infra.py l.39, l.50; functions.py l.14 |
| Privada APP | app-1 | us-east-1b | 10.36.1.128/25 | 123 | igual | igual |
| Privada DATA | data-0 | us-east-1a | 10.36.2.0/25 | 123 | RDS | infra.py l.55 |
| Privada DATA | data-1 | us-east-1b | 10.36.2.128/25 | 123 | RDS | infra.py l.55 |
| Reserva | (sin crear) | n/a | 10.36.3.0/24 | n/a | Crecimiento futuro | n/a |

Validación: las seis /25 están contenidas en la /22 sin solapes. Las públicas llevan `kubernetes.io/role/elb=1` (infra.py l.41). Capacidad de IPs holgada, sin riesgo de agotarlas.

### 1.2 Gateways y tablas de rutas

| Elemento | Estado actual | Contrato |
|---|---|---|
| IGW | Creado y adjunto (infra.py l.35-36) | Se mantiene |
| RT pública | `0.0.0.0/0 -> IGW` en pub-0 y pub-1 (infra.py l.42-46) | Se mantiene |
| NAT GW | Uno, en pub-0, con EIP (infra.py l.47-48) | Ver 1.3 y sección 5 |
| RT APP | Una sola, `0.0.0.0/0 -> NAT` (compute.py l.3-7) | Con 2 NAT: RT-APP-a y RT-APP-b |
| RT DATA | Solo ruta local (compute.py l.4-7) | Se mantiene: RDS privada por diseño |
| Endpoint Gateway DynamoDB | Asociado a la RT APP (compute.py l.8) | Asociar a ambas RT si se crean dos. Política limitada al ARN de la tabla |

Solo `procesar-orden` usa el endpoint (es la única Lambda en la VPC, functions.py l.14). `procesar-carrito` y `crear-orden` corren fuera de la VPC y llegan a DynamoDB y SQS por endpoints públicos en HTTPS 443.

### 1.3 NAT
- **Preferido, si el Lab lo permite:** dos NAT zonales (pub-0 y pub-1), cada uno con EIP, y una RT de APP por AZ. Cambios en compute.py l.3-8 e infra.py l.47-48. Condición: cuota de EIP y política del Lab (no verificado).
- **Descartado:** NAT regional. Puede tardar hasta 60 min en expandirse a una AZ nueva, y la pauta (l.84) espera el NAT en la capa pública. Mejora futura.
- **Si el Lab no lo permite:** un solo NAT como excepción documentada (deploy-guide.md l.50-52), con impacto acotado (sección 5).

## 2. Matriz de Security Groups

| SG | Creación | Entrada | Salida | Justificación | Evidencia |
|---|---|---|---|---|---|
| SG-ALB | EKS Auto Mode al aplicar el Ingress | TCP 80 desde 0.0.0.0/0 (por defecto, verificar) | TCP 3001-3004 a pods | ALB internet-facing porque API GW lo llama por HTTP público | ingress.yaml l.7-9; create-api.py l.36 |
| SG-EKS (cluster SG) | `clusterSecurityGroupId` | Todo desde sí mismo; TCP 3001-3004 desde SG-ALB (verificar) | Todo por defecto; 443 a ECR/EKS/STS vía NAT; 3306 a SG-RDS | Pods en APP sin exposición directa | compute.py l.13; infra.py l.50 |
| SG-Lambda (`lambdasg`) | infra.py l.51-52 | Ninguna | Contrato: TCP 3306 a SG-RDS y TCP 443 a prefix list de DynamoDB | Solo `procesar-orden` | functions.py l.14 |
| SG-RDS (`dbsg`) | infra.py l.51-52 | TCP 3306 desde SG-Lambda (l.53-54) y desde SG-EKS (compute.py l.14-15). Nada desde 0.0.0.0/0 | Contrato: quitar salida, RDS no inicia conexiones | Acceso solo por SG encadenado. `PubliclyAccessible=False` (infra.py l.57) | infra.py l.57 |
| Endpoint DynamoDB | Gateway | n/a | n/a | Control por política del endpoint | compute.py l.8 |

Cadena: Internet → (80) SG-ALB → (3001-3004) SG-EKS → (3306) SG-RDS. SQS/ESM → Lambda en SG-Lambda → (3306) SG-RDS. NACL por defecto.

Pendiente: IDs reales `<SG_ALB_ID>`, `<SG_EKS_ID>`, `<SG_LAMBDA_ID>`, `<SG_RDS_ID>` se obtienen con `describe-security-groups`.

## 3. Componentes por indicador

| IE | Apartado | Qué lo cubre | Evidencia |
|---|---|---|---|
| IE1.1.1 | 1.1 | Diagnóstico, decisiones cloud, beneficios medibles | Pauta l.204-214; sección 8 |
| IE1.2.2 | 1.2 | Seis pilares, riesgos, SPOF | Secciones 5 y 6 |
| IE1.3.1 | 1.3 | RF: CRUD, carrito, órdenes, `userId`, APIs. RNF verificables | Pauta l.74-76, l.189; create-api.py l.27 |
| IE2.1.2 | 1.4 | Nube pública, OPEX, restricciones Lab vs producción | Sección 7 |
| IE2.2.1 | 1.5 | Diagrama TO-BE: 6 subredes, RT, IGW, NAT, SG, endpoint, flujos sync/async | Secciones 1, 2 y 4; skill aws-diagrama-tobe |
| IE2.3.1 | 1.6 | VPC /22, rutas, matriz SG, RDS privado | infra.py l.32-57; compute.py l.3-15 |
| IE3.1.2 | 1.7 | Microservicios EKS, ECR, desacoplamiento SQS | microserviciosEKSBackend/*; k8s/*-deployment.yaml; ecr-push.sh |
| IE3.2.2 | 1.8 | HPA 2-5 al 70 % CPU; requests 100m, limits 250m; nodegroup 2-4 sin autoscaler; concurrencia reservada 5, ESM máx. 2; RDS Multi-AZ; EBS y RDS cifrados | hpa.yaml l.11-22; get-products-deployment.yaml l.62-68; compute.py l.16-17; functions.py l.24-30; infra.py l.57 |
| IE3.3.1 | 1.9 | 4 Deployments con 2 réplicas, Services ClusterIP, imágenes ECR, prueba de recuperación | get-products-deployment.yaml l.7, l.25, l.56-89; `tests/architecture.py recover` |
| IE4.1.2 | 1.10 | Dos alternativas serverless con costos | Sección 8 |
| IE4.2.1 | 1.11 | SQS + DLQ (visibilidad 360 s, maxReceiveCount 3), idempotencia por UNIQUE order_id | infra.py l.68-70; procesar-orden l.14; init.sql l.25; `tests/idempotency.py` |
| IE4.3.1 | 1.12 | S3 website, API GW REST, 3 Lambdas, DynamoDB con TTL, flujo e2e pendiente/procesado | create-api.py; crear-orden l.35-44; procesar-orden l.22; infra.py l.58-67; `tests/e2e.py` |

Hallazgos que afectan los indicadores:
- compute.py l.17-18 crea un managed nodegroup t3.medium (min 2, max 4) y activa Auto Mode con `nodePools: []`. Los pods corren en el nodegroup; Auto Mode solo administra ALB y almacenamiento en bloque. Explicar en IE3.2.2 que los nodos no escalan solos y que el máximo de 4 es manual (pauta l.278).
- Imágenes con `:latest` (deployment l.25). Contrato: tag por SHA de git.

## 4. Flujos

(a) **Productos (síncrono)**
1. Navegador → S3 Static Website (HTTP 80; HTTPS 443 en endpoint REST de S3, deploy-guide l.216-219).
2. Navegador → API GW REST (REGIONAL, stage `prod`), HTTPS 443, `/api/products` y `/api/products/{id}` (create-api.py l.20, l.27).
3. API GW → ALB: HTTP_PROXY a `http://<ALB_DNS>/api/...`, HTTP 80 por Internet (create-api.py l.36). Ver sección 6.
4. ALB → pod: HTTP sobre TCP 3001 (GET), 3002 (POST), 3003 (PUT), 3004 (DELETE), ruteo por método (ingress.yaml l.12-15), target-type ip (l.8), health `/health` (l.10).
5. Pod → RDS `<RDS_ENDPOINT>`: MySQL TCP 3306, sin TLS forzado. Conexión nueva por request (get-products/index.js l.12, l.21).
6. Respuesta por el mismo camino.

(b) **Carrito (síncrono, serverless)**
1. Navegador → API GW, HTTPS 443: `GET/POST /api/cart`, `DELETE /api/cart/{productId}?userId=`.
2. API GW → `procesar-carrito`: AWS_PROXY (create-api.py l.34).
3. Lambda (fuera de VPC) → DynamoDB `<ET_NAME>-carrito`, HTTPS 443. PK `userId`, SK `PRODUCT#<id>`, `expiresAt` = ahora + 86.400 s (procesar-carrito l.28, l.36).

(c) **Crear orden (síncrono hasta el encolado)**
1. `POST /api/orders` → API GW → `crear-orden` (AWS_PROXY).
2. Query consistente a DynamoDB de ítems `PRODUCT#` (crear-orden l.27). Total con el `precio` guardado en el carrito (l.32).
3. PutItem `ORDER#<orderId>`, estado `pendiente`, TTL 30 días (l.35-36).
4. SQS SendMessage a `<QUEUE_URL>` (l.37).
5. Respuesta 202 `{orderId, total, estado:"pendiente"}` (l.44). Si falla SQS, 503 con `orderId` (l.42).

(d) **Procesar orden (asíncrono) y consulta de estado**
1. ESM de Lambda hace polling a SQS (batchSize 1, MaximumConcurrency 2) e invoca `procesar-orden` (functions.py l.20, l.27-30).
2. Lambda (ENI en APP, SG-Lambda) → RDS TCP 3306: `INSERT ... ON DUPLICATE KEY UPDATE` (procesar-orden l.14).
3. Lambda → DynamoDB por endpoint gateway: borra ítems del carrito con condición de `version` (l.18) y actualiza `ORDER#` a `procesado` (l.22). Log con `orderId` y `messageId` (l.23).
4. Éxito: ESM borra el mensaje. Error: reaparece tras visibilidad 360 s (6 × timeout de 60 s); tras 3 recepciones va a DLQ (infra.py l.70).
5. `GET /api/orders/{orderId}?userId=` → API GW → `crear-orden` → GetItem consistente (l.20). El frontend muestra "Su pedido fue procesado" solo con estado `procesado` (pauta l.191). Polling de hasta 30 intentos.

Placeholders: `ALB_DNS`, `RDS_ENDPOINT`, `QUEUE_URL`, `API_ID`, `ACCOUNT_ID`. Ningún valor real está en los archivos.

## 5. Puntos únicos de falla (por severidad)

| # | Riesgo | Impacto | Mitigación |
|---|---|---|---|
| 1 | NAT GW único en pub-0 (infra.py l.48) | Si cae AZ-a o el NAT, APP-b pierde salida: fallan pulls de ECR para pods nuevos, bootstrap de nodos y el Job `init-db` (imagen de Docker Hub). No afectan ALB→pod→RDS en curso, `procesar-orden` (ESM, endpoint DynamoDB y RDS no usan NAT) ni kubelet→API (endpoint privado, infra.py l.50) | NAT por AZ con RT por AZ (1.3). Si el Lab lo impide, documentar excepción. En producción, endpoints de interfaz ECR y S3 gateway |
| 2 | API GW → ALB por Internet en HTTP plano; ALB alcanzable directo | Exposición y bypass de API GW | Corto plazo: header secreto agregado por API GW y validado en el Ingress. Alternativa: ALB interno + VPC Link (sección 8, A) |
| 3 | `topologySpreadConstraints` con `DoNotSchedule` (deployment l.16-22) | Nodo NotReady registrado: pods de reemplazo en Pending | `ScheduleAnyway` o `nodeTaintsPolicy: Honor`, y PodDisruptionBudget |
| 4 | Capacidad de nodos fija (2 nodos, sin autoscaler) | Con HPA al máximo: 20 pods × 100m = 2.000m en 2 nodos, justo (no verificado con pods de sistema) | Explicar el límite; escalar manualmente a 4 nodos |
| 5 | DLQ sin alarma | Órdenes en `pendiente` sin aviso | Alarma CloudWatch sobre `ApproximateNumberOfMessagesVisible > 0` y procedimiento de redrive |
| 6 | RDS Multi-AZ (infra.py l.57) | No es SPOF: failover automático (60-120 s aprox., no verificado). Conexiones se cortan durante el cambio | Sin pool, cada request reconecta. El standby no es legible |
| 7 | Una sola región | Caída regional detiene todo | Riesgo aceptado |
| 8 | Credenciales del Lab vencen | CI/CD no despliega fuera de sesión activa | Sección 9 |

La prueba de borrar un pod no acredita la caída de una AZ (pauta l.279).

## 6. Well-Architected

| Pilar | Riesgo concreto | Mejora |
|---|---|---|
| Excelencia operativa | Scripts con estado local (infra.py l.4-11). `create-api.py` crea API nueva en cada ejecución. Semillas no idempotentes (init.sql l.36-41). Container Insights bloqueado (deploy-guide l.243-247). `:latest` | GitHub Actions con pasos idempotentes (descubrir por tag), `INSERT ... WHERE NOT EXISTS`, tags por SHA, alarmas básicas |
| Seguridad | Credenciales por defecto (`*/index.js` l.8; docker-compose.yml; k8s/secret.yaml l.9-12). HTTP plano API GW→ALB. `DB_PASS` en variables de Lambda (functions.py l.13). MySQL sin TLS. Endpoint público de EKS sin restricción de CIDR (infra.py l.50). CORS `*`. Precio del cliente (procesar-carrito l.36). Sin autenticación (aceptado por pauta l.189) | Quitar defaults y fallar si falta variable. Secret de k8s desde GitHub Secrets. Secrets Manager si el Lab lo permite. `ssl` en mysql2. Header secreto o VPC Link. Leer precio desde RDS. A favor: RDS privada y cifrada, EBS cifrado (compute.py l.16), SG encadenados |
| Fiabilidad | NAT único, DLQ sin alarma, Update sin condición (procesar-orden l.22), sin PDB | 2 NAT, alarma DLQ, `ConditionExpression`, PDB. A favor: ESM con reintentos, DLQ, UNIQUE (init.sql l.25), RDS Multi-AZ, réplicas en 2 AZ |
| Eficiencia de rendimiento | Una conexión MySQL por request. Salto API GW→ALB por Internet. HPA solo por CPU | Pool `mysql2`; conexión reutilizada fuera del handler en Lambda; VPC Link; medir p95 |
| Optimización de costos | EKS ($0,10/h ≈ $73/mes) domina. NAT ≈ $33/mes. RDS Multi-AZ duplica instancia. IPv4 públicas | Apagar o eliminar entre sesiones; alternativa B; tags `Project` para costos |
| Sostenibilidad | 2 t3.medium 24/7 para carga baja. x86 | Graviton (arm64); TTL que ya limpia datos (infra.py l.66); alternativa B (escala a cero) |

## 7. Límites del Learner Lab

| Restricción | Estado | Efecto |
|---|---|---|
| IAM: sin roles propios. Se usan `LabRole`, `LabEksClusterRole`, `LabEksNodeRole` | Visto en código (infra.py l.28-30; functions.py l.6) | No hay mínimo privilegio por función; explicarlo en IE2.3.1 |
| Federación OIDC GitHub→AWS y llaves IAM | No verificado (probablemente denegado) | Obliga a credenciales temporales de sesión |
| Credenciales temporales | Duración exacta no verificada | Secretos de GitHub vencen en cada sesión |
| Región us-east-1 | No verificado en fuente oficial | Se usa us-east-1 |
| Container Insights | AccessDenied en `logs:PutLogEvents` (deploy-guide l.243-247) | Excepción aceptada (pauta l.197); CloudWatch general |
| Autoescalado de nodos | Sin autoscaler. Karpenter o nodepools no verificados | Pauta lo reconoce (l.278); no atribuirlo a min/max |
| EKS Auto Mode con LabEksClusterRole | Usado en compute.py l.18; no verificado en el Lab | Si falla, hace falta AWS Load Balancer Controller (requiere IRSA, probablemente no disponible). Pregunta abierta |
| EKS 1.35 | No verificado (deploy-guide l.14) | Ajustar a versión en soporte estándar |
| Concurrencia Lambda reservada 5 × 3 | Aceptada en validación docente (deploy-guide l.313-317) | Si la cuota es baja, falla `put-function-concurrency` |
| Segundo NAT / EIP | No verificado | Condiciona 1.3 |
| RDS Multi-AZ, failover forzado | `MultiAZ=True` (infra.py l.57). Permiso de reboot con failover no verificado | No prometer demostración de failover |
| ACM / dominio propio | No disponible en la práctica | Choca con buenas prácticas, no con la pauta |
| Bloqueo público de S3 a nivel cuenta | Puede existir (deploy-guide l.202-206) | Riesgo para el sitio estático |
| Secrets Manager | No verificado | Determina opción de secretos para RDS y Lambda |

## 8. Alternativas serverless

Precios on-demand us-east-1 consultados el 2026-12-02 en páginas oficiales de AWS. "No verificado" se completa con AWS Pricing Calculator.

| Concepto | Precio | Estado |
|---|---|---|
| API GW REST | $3,50 por millón (primeros 333 M) | Verificado (ejemplo us-east-1) |
| API GW HTTP API | $1,00 por millón (primeros 300 M) | Parcial: ejemplo sin región |
| Lambda | $0,20 por millón de requests; $0,0000166667 GB-s x86; $0,0000133334 GB-s Arm; free tier 1 M req y 400.000 GB-s | Verificado (Arm solo en ejemplo) |
| EKS | $0,10 por cluster-hora | Verificado |
| ALB | $0,0225/h + $0,008 por LCU-h | Verificado |
| NAT GW | $0,045/h + $0,045/GB | Parcial (fuentes secundarias para us-east-1) |
| IPv4 pública | $0,005/h | Verificado |
| VPC Endpoint Gateway | Sin cargo | Verificado |
| DynamoDB on-demand | $0,625 por millón escrituras; $0,125 por millón lecturas; $0,25 GB-mes | Verificado |
| SQS | 1 M requests gratis al mes | Verificado; precio por millón no verificado |
| EC2 t3.medium, RDS db.t3.micro Multi-AZ, EBS | n/a | No verificado |

Supuesto de carga (no viene en la pauta): 1 M requests a la API, 50 k órdenes, Lambdas de 256 MB con 200 ms promedio, 10 GB por NAT, 1 LCU promedio, 730 h/mes.

**Línea base (actual):**
- EKS: $73,00
- NAT (1): $33,30
- ALB: $22,27
- IPv4 (3): $10,95
- API GW REST: $3,50
- Lambda: $0 con free tier ($0,52 sin él)
- DynamoDB: ≈ $0,36
- Subtotal ≈ $143,4/mes, más 2 × t3.medium, RDS Multi-AZ y EBS (no verificados).

**Alternativa A: HTTP API + VPC Link hacia ALB interno** (mantiene EKS, cumple la pauta)
- Cambios: `scheme: internal` en Ingress, VPC Link con su SG, rutas en HTTP API, reescribir `create-api.py` con `apigatewayv2`.
- Costo: −$2,50 en API y −$7,30 en IPv4 ≈ −$9,8/mes. Costo del VPC Link no verificado.
- Beneficio principal: seguridad. El ALB sale de Internet.
- Riesgos: HTTP API sin caché ni validación REST. No verificado que el Lab permita el VPC Link (rol vinculado a servicio).
- Variante A': REST + VPC Link v2 al ALB (soportado desde 2025-11-21). Misma seguridad, sin ahorro de API.

**Alternativa B: CRUD de productos en Lambda** (todo serverless)
- Cambios: 4 funciones (o una con ruteo) en VPC con SG-Lambda → RDS. Elimina EKS, ALB, nodos y NAT para cómputo.
- Costo: −$73,00 − $22,27 − $33,30 − $10,95 = −$139,5/mes, más nodos y EBS (no verificado).
- Riesgos: cold start en VPC; agotamiento de conexiones en db.t3.micro (mitigar con concurrencia reservada o RDS Proxy, precio no verificado); menor control del runtime.
- Choque con la pauta: EKS es obligatorio (l.223, l.258). Se presenta como recomendación de evolución, no se implementa en el EFT.

**Mejora complementaria:** Lambdas en arm64 (−20 % GB-s) y SQS batchSize 10 con ReportBatchItemFailures. Vale más por eficiencia que por costo.

## 9. GitHub Actions en Learner Lab

Estructura:
- `.github/workflows/ci.yml`: en push y PR, sin credenciales AWS. Dependencias, `node tests/flows.test.cjs`, `docker build` sin push, validar manifiestos.
- `.github/workflows/deploy.yml`: solo `workflow_dispatch`, input `etapa` (`infra | images | k8s | lambdas | api | frontend | all`). Environment `learner-lab` con aprobación manual.

Pasos de `deploy.yml`:
1. Checkout y `aws-actions/configure-aws-credentials` (fijado por SHA) con los tres secretos.
2. Preflight: `aws sts get-caller-identity`. Si falla: "credenciales del Lab vencidas".
3. Infra (scripts existentes o IaC).
4. ECR login, build y push con tag `${GITHUB_SHA}`.
5. `aws eks update-kubeconfig`. Renderizar manifiestos (`<ACCOUNT_ID>`, `<RDS_ENDPOINT>`, tag). Crear Secret con `kubectl create secret generic ... --dry-run=client -o yaml | kubectl apply -f -`. `kubectl apply` y `kubectl rollout status`.
6. Empaquetar Lambdas; `update-function-code` / `update-function-configuration`.
7. API GW: crear solo si no existe `<ET_NAME>-api`.
8. `aws s3 sync` del frontend.
9. Smoke test `curl <API_URL>/api/products`.

Secretos (environment `learner-lab`):

| Nombre | Tipo | Vigencia |
|---|---|---|
| AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_SESSION_TOKEN | Secret | Una sesión del Lab; se reemplazan en cada sesión |
| DB_PASSWORD | Secret | Del curso; reemplaza `secrets.token_hex` (infra.py l.56) |
| AWS_REGION=us-east-1, ET_NAME | Variable | Fija |

Riesgos (por severidad):
1. Estado local perdido en el runner (infra.py l.4-11): la siguiente ejecución duplica recursos. Mitigación: descubrir por tag `Project`, estado cifrado en S3 privado, o CloudFormation/Terraform con backend S3. Nunca commitear `.lab-private/`.
2. Credenciales vencidas a mitad del despliegue. Separar por etapas reanudables.
3. Endpoint público de EKS abierto; runners hospedados no tienen IP fija. Aceptado en el Lab.
4. Fuga de secretos en logs: `::add-mask::`, sin `set -x`, sin imprimir `aws-state.json`.
5. `DB_PASS` visible en consola de Lambda. Mejora: Secrets Manager (no verificado).

Plan de rotación:
- Cada sesión: Start Lab → AWS Details → actualizar los tres secretos en el environment (lo ejecuta el usuario) → lanzar el workflow.
- Contraseña de BD: rotar tras la defensa con `aws rds modify-db-instance --master-user-password` y actualizar Secret de k8s y variable de Lambda con el workflow.
- Al terminar: borrar secretos del environment y eliminar recursos.

No se puede automatizar:
- Iniciar la sesión del Lab y obtener credenciales (solo desde AWS Academy).
- Federación OIDC y llaves IAM de larga duración (no verificado).
- Despliegues automáticos en push (no hay credenciales vigentes).
- Pruebas en vivo de la defensa (borrar pod, reenviar evento SQS): manuales.
- Bloqueo público de S3 a nivel cuenta; Container Insights.

## 10. Supuestos y preguntas abiertas

Supuestos:
1. `desarrolloappEFT/` corresponde al ZIP v3 (confirmado por el usuario).
2. Volumen de carga de la sección 8: estimado.
3. NACL por defecto.
4. Auto Mode administra solo ALB; los pods corren en el managed nodegroup (compute.py l.17-18).

Preguntas:
1. ¿`infra.py` y `compute.py` ya se ejecutaron en el Lab? ¿La actualización a Auto Mode terminó en `Successful`?
2. ¿El Lab permite un segundo NAT y EIP?
3. ¿Se mantienen los scripts Python o se migra a CloudFormation o Terraform? Define el manejo de estado en GitHub Actions.
4. ¿Secrets Manager está disponible?
5. ¿Se aplica el endurecimiento del ALB (header secreto o VPC Link) o queda como mejora documentada?
6. ¿Se corrigen en código `procesar-orden` l.22, las semillas de `init.sql`, el precio del cliente y los defaults `alumno123`, o solo se documentan?
7. ¿Qué versión de EKS está en soporte estándar en el Lab (deploy-guide l.14)?
8. ¿Qué presupuesto en USD tiene la cuenta del Lab?
9. ¿Hay volúmenes reales de CleanMarket para reemplazar el supuesto de carga?

## Fuentes (consultadas el 2026-12-02)
- API Gateway pricing: https://aws.amazon.com/api-gateway/pricing/
- Lambda pricing: https://aws.amazon.com/lambda/pricing/
- EKS pricing: https://aws.amazon.com/eks/pricing/
- VPC pricing: https://aws.amazon.com/vpc/pricing/
- ELB pricing: https://aws.amazon.com/elasticloadbalancing/pricing/
- DynamoDB on-demand: https://aws.amazon.com/dynamodb/pricing/on-demand/
- SQS pricing: https://aws.amazon.com/sqs/pricing/
- RDS for MySQL pricing (tabla no legible): https://aws.amazon.com/rds/mysql/pricing/
- NAT gateway pricing: https://docs.aws.amazon.com/vpc/latest/userguide/nat-gateway-pricing.html
- Regional NAT gateways: https://docs.aws.amazon.com/vpc/latest/userguide/nat-gateways-regional.html
- API Gateway REST con integración a ALB (2025-11-21): https://aws.amazon.com/about-aws/whats-new/2025/11/api-gateway-rest-apis-integration-load-balancer
- Lambda quotas: https://docs.aws.amazon.com/lambda/latest/dg/gettingstarted-limits.html
