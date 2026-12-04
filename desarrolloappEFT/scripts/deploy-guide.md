# Guía de implementación - CleanMarket EFT ARY1102 v3

## 0. Contexto y preparación

Ejecutar desde la raíz `desarrolloappEFT/` con AWS CLI v2, Docker, kubectl compatible
con el clúster, Python 3, Node.js 22, npm y zip. Usar una sesión vigente de AWS
Academy Learner Lab. Los scripts de referencia utilizan `us-east-1` y las AZ 1a/1b.

```bash
export AWS_PROFILE=learner-lab AWS_REGION=us-east-1 AWS_DEFAULT_REGION=us-east-1
export ET_NAME=ary1102-et-v3
aws sts get-caller-identity
aws eks list-clusters
aws eks describe-cluster-versions --query 'clusterVersions[?versionStatus==`STANDARD_SUPPORT`].clusterVersion'
```

El nombre debe estar libre y reservarse para esta actividad. No ejecutar dos etapas
de `scripts/lab/` simultáneamente: comparten estado privado. Esta ruta utiliza EKS
1.35, sujeto a disponibilidad y permiso del laboratorio. No usa EKS 1.29 ni Node.js 18.
Las versiones y permisos deben comprobarse de nuevo al cambiar de laboratorio.

El estado `.lab-private/aws-state.json` incluye una contraseña aleatoria y los IDs
para continuar la creación. Conservarlo de manera privada; no imprimirlo ni subirlo
a Git. Los scripts son de creación por etapas, no un gestor declarativo: reanudan
operaciones guardadas, pero no actualizan automáticamente el código ni recursos
ya creados si después se cambian los archivos.

## 1. Red, seguridad, RDS y servicios de datos

```bash
python3 scripts/lab/infra.py
```

Esta etapa inicia los siguientes recursos y guarda sus IDs:

| Recurso | Configuración |
|---|---|
| VPC | 10.36.0.0/22, DNS habilitado. |
| Públicas | 10.36.0.0/25 y 10.36.0.128/25, dos AZ, tags para ALB. |
| APP | 10.36.1.0/25 y 10.36.1.128/25, dos AZ. |
| DATA | 10.36.2.0/25 y 10.36.2.128/25, dos AZ. |
| Internet | IGW y NAT en la primera subred pública. |
| RDS | MySQL, db.t3.micro, 20 GiB gp2 cifrados, privado, Multi-AZ, base cleanmarket. |
| SG-RDS | 3306 desde SG-Lambda y, al activarse el clúster, desde su SG. |
| SG-Lambda | Sin reglas de entrada; salida para RDS/DynamoDB. |
| DynamoDB | Tabla `<ET_NAME>-carrito`, PK userId y SK productId, on-demand, TTL expiresAt. |
| SQS | Cola `<ET_NAME>-ordenes`, DLQ, visibilidad 360 s, retención cuatro días, maxReceiveCount 3. |
| EKS | Clúster con los roles LabEksClusterRole/LabEksNodeRole preexistentes. |

Una sola NAT es una simplificación del laboratorio y un punto único de falla para
la salida de APP. Debe reconocerse en el análisis de alta disponibilidad y costos.
Los Security Groups del balanceo administrado y EKS se crean/gestionan al configurar
ese balanceo. No abrir MySQL a Internet.

## 2. Completar rutas y capacidad EKS

```bash
python3 scripts/lab/compute.py
aws eks describe-cluster --name "$ET_NAME" --query cluster.status
aws rds describe-db-instances --db-instance-identifier "$ET_NAME" --query 'DBInstances[0].DBInstanceStatus'
```

`compute.py` configura APP → NAT, DATA sin ruta a Internet y el endpoint Gateway de
DynamoDB asociado a la tabla de rutas APP. Cuando EKS esté ACTIVE, inicia dos nodos
privados t3.medium x86_64, mínimo 2/máximo 4, con discos cifrados de 20 GiB.
Habilita el balanceo administrado de EKS Auto Mode, sin node pools automáticos,
e instala la versión compatible del add-on Metrics Server.

Si el clúster todavía aparece CREATING, volver a ejecutar la etapa cuando esté
ACTIVE. Si la tabla aún se estaba creando al iniciar la etapa 1, volver a ejecutar
`infra.py` para habilitar TTL al estar ACTIVE. Verificar NAT available, node group
ACTIVE, add-on ACTIVE y actualización de Auto Mode Successful. No repetir una
creación con otro nombre solo porque su estado siga en transición.

```bash
aws eks describe-nodegroup --cluster-name "$ET_NAME" --nodegroup-name "$ET_NAME" --query nodegroup.status
aws eks describe-addon --cluster-name "$ET_NAME" --addon-name metrics-server --query addon.status
export KUBECONFIG="$PWD/.lab-private/kubeconfig"
aws eks update-kubeconfig --name "$ET_NAME" --kubeconfig "$KUBECONFIG"
kubectl get nodes -L topology.kubernetes.io/zone
kubectl top nodes
```

La clase `k8s/ingressclass.yaml` utiliza `eks.amazonaws.com/alb`: Auto Mode administra
el ALB. Esta ruta reemplaza la instalación de un controlador ALB dentro del clúster.
En un EKS sin esa capacidad se necesita AWS Load Balancer Controller con permisos
adecuados y una clase distinta; no mezclar ambos mecanismos para el mismo Ingress.

El rango del node group limita capacidad y permite cambios administrados; por sí
solo no instala un autoscaler de nodos. El HPA escala réplicas de los servicios.
Para acreditar escalamiento automático de nodos se requiere un mecanismo adicional
y evidencia específica. No atribuir ese resultado a minSize/maxSize.

## 3. Construir y publicar imágenes

```bash
export PLATFORM=linux/amd64
bash scripts/ecr-push.sh
```

Se crean cuatro repositorios `cleanmarket-<servicio>` y se publican imágenes para
los nodos x86_64. El usuario temporal del laboratorio hace push; el rol de nodo
permite pull. No usar una imagen ARM64 con estos nodos.

## 4. Configurar la aplicación y cargar el esquema desde la VPC

Esperar RDS `available`. Renderizar sin editar ni exponer el secreto de ejemplo:

```bash
python3 scripts/lab/render.py
kubectl apply -f .lab-private/k8s/namespace.yaml
kubectl apply -f .lab-private/k8s/configmap.yaml -f .lab-private/k8s/secret.json
kubectl create configmap cleanmarket-init-sql -n cleanmarket --from-file=init.sql
kubectl apply -f .lab-private/k8s/init-db-job.yaml
kubectl wait --for=condition=complete job/init-db -n cleanmarket --timeout=180s
kubectl logs job/init-db -n cleanmarket
```

El Job ejecuta MySQL dentro de APP, con acceso autorizado a la RDS privada. No se
asume acceso desde cualquier computador a la RDS. La contraseña viaja mediante
un Secret y MYSQL_PWD; no ponerla en capturas. El SQL inicial incorpora una clave
única `ordenes.order_id` necesaria para idempotencia. Ejecutar una sola vez en una
base nueva: cada ejecución del INSERT de datos semilla agrega cinco productos.

## 5. Deployments, Services, balanceo y HPA

```bash
kubectl apply -f .lab-private/k8s/ingressclass.yaml
for svc in get-products create-product update-product delete-product; do
  kubectl apply -f ".lab-private/k8s/$svc-deployment.yaml"
  kubectl rollout status "deployment/$svc" -n cleanmarket --timeout=180s
done
kubectl apply -f .lab-private/k8s/ingress.yaml -f .lab-private/k8s/hpa.yaml
kubectl get pods,svc,ingress,hpa -n cleanmarket
kubectl top pods -n cleanmarket
```

Son cuatro Deployments, inicialmente ocho pods de aplicación. Las condiciones
HTTP del Ingress entregan GET a get-products:3001, POST a create-product:3002,
PUT a update-product:3003 y DELETE a delete-product:3004. Los health checks usan
`/health`. Esperar hostname del Ingress y targets sanos antes de continuar.

## 6. Empaquetar y crear las tres Lambdas

```bash
bash scripts/package-lambdas.sh
python3 scripts/lab/functions.py
```

Se instalan dependencias, incluidos mysql2 y SDK v3, y se generan ZIP con index.js,
package.json, package-lock.json y node_modules en la raíz. No copiar solo index.js.

| Función | Red y configuración |
|---|---|
| procesar-carrito | Node.js 22, LabRole, 256 MB, 30 s, TABLE_NAME. Sin VPC. |
| crear-orden | Node.js 22, LabRole, 256 MB, 30 s, TABLE_NAME y QUEUE_URL. Sin VPC. |
| procesar-orden | Node.js 22, LabRole, 256 MB, 60 s, APP y SG-Lambda, credenciales RDS y TABLE_NAME. |

Esperar que las funciones estén Active. Volver a ejecutar `functions.py` si faltaba
el endpoint RDS o Process-Order estaba Pending: así se termina de crear el mapping
SQS con batchSize 1. Verificar mapping Enabled, DLQ y timeout 360 s de visibilidad.
Un error del procesador se propaga a Lambda para permitir reintentos; no se oculta
con una respuesta HTTP de éxito.

## 7. API Gateway REST

```bash
ALB_DNS=$(kubectl get ingress cleanmarket-ingress -n cleanmarket -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
python3 scripts/create-api.py --alb-dns "$ALB_DNS" \
  --cart-function "$ET_NAME-procesar-carrito" \
  --order-function "$ET_NAME-crear-orden" --name "$ET_NAME-api"
```

Guardar API_ID y API_URL que imprime el script. **Ejecutar una sola vez**: crea una
API nueva, integra diez operaciones y OPTIONS, habilita CORS y permisos de
invocación Lambda, y publica el stage prod. Si falla, conservar el API_ID para
diagnosticar o retirar esa API antes de crear otra.

| Ruta | Método | Backend |
|---|---|---|
| /api/products | GET, POST | HTTP proxy al ALB; Ingress distribuye por método. |
| /api/products/{id} | GET, PUT, DELETE | HTTP proxy al ALB, con mapeo de path.id. |
| /api/cart | GET, POST | Lambda procesar-carrito. |
| /api/cart/{productId} | DELETE | Lambda procesar-carrito; userId por query string. |
| /api/orders | POST | Lambda crear-orden; devuelve 202 y orderId. |
| /api/orders/{orderId} | GET | Lambda crear-orden; userId por query string. |

Para este prototipo las rutas no autentican usuarios; `userId` identifica una sesión.
Explicar esta limitación de seguridad en el análisis del caso.

## 8. Publicar frontend S3

```bash
API_URL="https://<API_ID>.execute-api.us-east-1.amazonaws.com/prod"
python3 scripts/configure-frontend.py "$API_URL"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET="$ET_NAME-frontend-$ACCOUNT_ID"
aws s3api create-bucket --bucket "$BUCKET"
aws s3api put-bucket-website --bucket "$BUCKET" --website-configuration '{"IndexDocument":{"Suffix":"index.html"}}'
```

En S3, permitir lectura pública del sitio según las políticas del laboratorio:
desactivar el bloqueo público del bucket para la política del sitio y asignar
una política `s3:GetObject` con Principal `*` sobre `arn:aws:s3:::<BUCKET>/*`.
Si existe bloqueo a nivel de cuenta, comprobar la restricción con el docente;
no cambiar configuraciones globales sin revisar su impacto. No subir secretos.

```bash
aws s3 sync S3Frontend/ "s3://$BUCKET/" --exclude Dockerfile --exclude nginx.conf
```

Abrir `http://<BUCKET>.s3-website-us-east-1.amazonaws.com`. Revisar Network del
navegador: todas las llamadas deben ir al stage HTTPS de API Gateway. El archivo
efectivo es `S3Frontend/js/config.js`, no una constante comentada en app.js.

También se puede abrir el mismo sitio mediante el acceso HTTPS a sus objetos:
`https://<BUCKET>.s3.us-east-1.amazonaws.com/index.html`. Se recomienda este enlace
si el navegador intenta convertir automáticamente el endpoint web HTTP a HTTPS.
S3 Static Website sigue habilitado; el endpoint web no ofrece HTTPS propio.

## 9. Observabilidad

Comprobar logs de las tres Lambdas en CloudWatch y métricas de invocaciones,
errores y duración; métricas SQS de mensajes visibles y antigüedad; métricas RDS y
targets ALB. Registrar un orderId de prueba y su trazabilidad.

Los logs del plano de control de EKS se habilitan con `update-cluster-config
--logging`: eso no instala Container Insights. Para métricas/logs de contenedores,
instalar el add-on compatible `amazon-cloudwatch-observability` y verificar que
sus agentes operen y que lleguen datos a CloudWatch Container Insights.

```bash
aws eks describe-addon-versions --addon-name amazon-cloudwatch-observability --kubernetes-version 1.35
aws eks create-addon --cluster-name "$ET_NAME" --addon-name amazon-cloudwatch-observability
aws eks describe-addon --cluster-name "$ET_NAME" --addon-name amazon-cloudwatch-observability
kubectl get pods -n amazon-cloudwatch
```

Si los permisos de Learner Lab impiden Container Insights, registrar el error y
describir cómo se habilitaría en producción. Esta excepción conserva el alcance
del material original; no elimina el monitoreo general con CloudWatch.

En la validación docente se confirmó un caso concreto: add-on ACTIVE y agentes
Running, pero `AccessDeniedException` en `logs:PutLogEvents` con LabEksNodeRole,
sin métricas ContainerInsights publicadas. Por eso se debe comprobar recepción
de datos y revisar logs del agente, además del estado del add-on. HPA y logs de
Lambda operaron correctamente en ese mismo entorno.

## 10. Validación funcional y evidencias

1. Ejecutar GET, POST, GET por ID, PUT y DELETE de un producto de prueba a través
   de API Gateway y verificar los cambios en el catálogo.
2. Agregar dos productos al carrito; comprobar cantidades, total y eliminación
   de un ítem. Verificar que cambiar userId no mezcla las sesiones.
3. Confirmar pedido: registrar orderId y respuesta 202 pendiente. Consultar
   `GET /api/orders/<orderId>?userId=<sesión>` hasta obtener procesado.
4. Comprobar en RDS la fila con ese mismo order_id, total e ítems; comprobar la
   limpieza del carrito y el mensaje final del frontend. No basta un log de envío.
5. Comprobar nodos en dos AZ, pods Ready, health checks, HPA con métricas y RDS
   Multi-AZ privado. Distinguir configuración de escalamiento y prueba bajo carga.
6. Conservar capturas legibles y resultados de comandos sin credenciales.

```bash
curl --fail-with-body "$API_URL/api/products"
curl --fail-with-body "$API_URL/api/cart?userId=sesion-prueba"
node tests/flows.test.cjs
```

Para probar el flujo desde un navegador real, ejecutar la prueba Playwright
descrita en el README. Permite detectar problemas de validación HTML y CORS que
una comprobación de API con curl no reproduce.

## 11. Evidencias adicionales del ET v3

Se validó el reenvío SQS con AWS CLI oficial 2.42.7. Si aparece `badly formed help string`,
actualizar el cliente según la [instalación oficial](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html).
Ese error fue observado en el cliente del sistema; el perfil learner-lab se conserva.



Ejecutar estas pruebas en el entorno propio y activo, después de validar el flujo
integrado. Preparar HPA antes de la defensa; conservar su JSON y explicación.
`API_URL` es la URL del stage de API Gateway. Las pruebas usan AWS CLI y kubectl
con las credenciales y el kubeconfig ya configurados.

```bash
python3 tests/architecture.py recover --api-url "$API_URL" --output evidencias/recuperacion.json
python3 tests/architecture.py load --api-url "$API_URL" --workers 48 --duration 240 --cooldown 240 --output evidencias/hpa.json
python3 tests/idempotency.py --api-url "$API_URL" --queue-url "<QUEUE_URL>" --processor-function "$ET_NAME-procesar-orden" --output evidencias/idempotencia.json
```

La carga está acotada: hasta 64 workers y seis minutos; se detiene si más de 25%
de las solicitudes fallan. La prueba registra CPU/HPA, réplicas y respuestas HTTP.
No modifica el objetivo CPU de 70%, ni fuerza el número de réplicas. Espera aumento
real y retorno al nivel inicial. Si no ocurre, revisar métricas, requests, carga,
salud de servicios y capacidad; no presentar una configuración como prueba de escalamiento.

La recuperación elimina un pod propio y comprueba un nuevo UID Ready. Registra
tiempo y errores HTTP observados. No usar `--force` ni interpretar la prueba como
caída de una AZ. La configuración v3 utiliza preStop de 15 s, gracia de terminación
de 45 s y deregistration delay ALB de 15 s para permitir retirar tráfico antes
de cerrar el contenedor. El HPA reduce con una ventana de estabilización de 60 s
para esta práctica; esto no constituye un valor recomendado para toda producción.

La prueba de idempotencia crea una orden de sesión propia, guarda el evento original
en `idempotencia.event.json`, lo reenvía por SQS y correlaciona el nuevo messageId
en CloudWatch con una sola fila RDS. Para repetir en la defensa el evento ya preparado:

```bash
python3 tests/idempotency.py --api-url "$API_URL" --queue-url "<QUEUE_URL>" --processor-function "$ET_NAME-procesar-orden" --event-file evidencias/idempotencia.event.json --output evidencias/idempotencia-defensa.json
```

Las tres funciones usan concurrencia reservada 5, y el mapping SQS máximo 2
consumidores concurrentes. No es concurrencia provisionada. Comprobar permisos y
cuota regional; en la validación se aceptaron esos valores. Si el mapping recién
creado aún no está Enabled, volver a ejecutar functions.py cuando lo esté para
aplicar el límite SQS. Verificar con get-function-concurrency y get-event-source-mapping.

Referencias: [HPA](https://kubernetes.io/docs/concepts/workloads/autoscaling/horizontal-pod-autoscale/)
y [retiro de targets ALB](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/edit-target-group-attributes.html).

## Referencias técnicas

- [Versiones EKS](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html).
- [ALB con EKS Auto Mode y condiciones](https://docs.aws.amazon.com/eks/latest/userguide/auto-configure-alb.html).
- [Condiciones del Ingress ALB](https://kubernetes-sigs.github.io/aws-load-balancer-controller/latest/guide/ingress/annotations/).
- [Runtimes Lambda](https://docs.aws.amazon.com/lambda/latest/dg/lambda-runtimes.html).
- [Lambda y SQS](https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html).
- [Visibilidad y timeout SQS](https://docs.aws.amazon.com/lambda/latest/dg/services-sqs-configure.html).
- [Dependencias de funciones Node.js](https://docs.aws.amazon.com/lambda/latest/dg/nodejs-package.html).
- [Logs del plano de control EKS](https://docs.aws.amazon.com/eks/latest/userguide/control-plane-logs.html).

Autoría original: Ignacio A. Pastenet M. Adaptación docente v3, ARY1102 2026.
