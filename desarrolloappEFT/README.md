# CleanMarket Fintech SpA - EFT ARY1102

Material de apoyo docente de mayor exigencia v3. Mantiene cuatro microservicios CRUD,
tres funciones Lambda y los formatos de archivos del paquete original.

## Flujo

El frontend S3 utiliza una única URL base de API Gateway. Las operaciones de
productos pasan por ALB hacia el microservicio EKS correspondiente al método HTTP.
Cart opera sobre DynamoDB. Create-Order calcula el total, registra un estado
pendiente y envía la orden a SQS. Process-Order persiste en RDS y publica su estado
procesado en DynamoDB. El frontend consulta ese estado con Create-Order.

Una respuesta 202 significa recepción pendiente. La confirmación final se muestra
solo cuando la consulta devuelve `procesado`. El retorno de Process-Order a SQS
no constituye una respuesta HTTP al navegador.

## Alcance de la aplicación base

- Productos: consultar, crear, modificar y eliminar.
- Carrito: agregar/establecer cantidad, quitar, consultar y calcular total.
- Órdenes: crear, procesar asíncronamente y consultar estado por `orderId` y `userId`.
- Tres funciones Node.js 22; contenedores Node.js 22.
- `userId` es un identificador de sesión del laboratorio, almacenado en el navegador.
  No es autenticación. Este prototipo utiliza precios proporcionados por el catálogo
  a través del cliente; una aplicación comercial debe validar precios, identidad,
  autorización y stock en el servidor. No se incluye pago ni gestión de clientes.

## Organización

| Ruta | Contenido |
|---|---|
| `S3Frontend/` | Sitio HTML, CSS, JS y configuración efectiva de API. |
| `microserviciosEKSBackend/` | Cuatro servicios Node.js y sus Dockerfiles. |
| `lambda/` | Cart, Create-Order y Process-Order, con dependencias y locks. |
| `k8s/` | Cuatro Deployments con dos réplicas cada uno, Services, HPA, Ingress, clase e inicialización SQL. |
| `scripts/deploy-guide.md` | Procedimiento de despliegue y comprobaciones. |
| `scripts/lab/` | Aprovisionamiento por etapas con AWS CLI y roles existentes del laboratorio. |
| `tests/flows.test.cjs` | Pruebas aisladas de handlers, reintentos, estados y URL del frontend. |
| `init.sql` | Esquema inicial y cinco productos de prueba. |

## Prueba local del CRUD

```bash
docker compose up --build -d
```

Abrir http://localhost:8080. El proxy Nginx distribuye los métodos hacia los cuatro
servicios. La configuración local deshabilita carrito y órdenes: Compose no emula
DynamoDB, Lambda ni SQS. Para el flujo completo, seguir la guía AWS.

```bash
node tests/flows.test.cjs
docker compose down
```

Prueba de la interfaz real con Playwright, después de desplegar en AWS:

```bash
npm ci
npx playwright install chromium
SITE_URL="https://<BUCKET>.s3.us-east-1.amazonaws.com/index.html" npm run test:browser
```

La prueba usa una sesión aislada, crea y elimina su propio producto temporal,
compra, comprueba la confirmación y vuelve a consultar el pedido al recargar.
Guarda resultado, captura y trace en `.test-results/`. La orden de prueba queda
como evidencia en RDS. Puede utilizarse `CHROME_BIN` para un Chrome ya instalado.

`docker compose down` conserva el volumen MySQL. Un volumen previo con el esquema
original necesita migración: `init.sql` solo se ejecuta al inicializar un volumen
nuevo. La v2 agrega `ordenes.order_id` único. No borrar datos existentes para
migrar sin revisarlos; para datos anteriores puede agregarse una columna nullable
única y completar los identificadores antes de hacerla obligatoria.

## Contratos de persistencia

DynamoDB mantiene PK `userId` y SK `productId`. Los ítems de carrito utilizan
`PRODUCT#<id>` y TTL de 24 horas. Los estados de órdenes utilizan `ORDER#<orderId>`
y TTL de 30 días. Las consultas del carrito excluyen los estados y los ítems
vencidos, aunque DynamoDB todavía no los haya eliminado físicamente.

Process-Order usa una restricción UNIQUE en RDS para que un mensaje repetido con
el mismo `orderId` no cree otra fila. La limpieza del carrito verifica la versión
de cada ítem para conservar cambios realizados después de la compra. Este manejo
no impide que dos solicitudes POST distintas creen dos órdenes: cada una genera
un identificador nuevo. La interfaz bloquea la compra mientras espera, pero no
ofrece idempotencia entre solicitudes independientes.

Si SQS no confirma un envío, la API devuelve 503 con el `orderId`. La interfaz
conserva ese identificador y pide consultar su estado antes de repetir la compra;
no anuncia éxito. Un envío no confirmado requiere revisar logs/cola y conciliar
el estado, porque un fallo de red puede ocurrir después de que SQS recibió el mensaje.

## Despliegue AWS

Seguir [la guía](scripts/deploy-guide.md). Utilizar las credenciales temporales del
Learner Lab, publicar imágenes con el usuario del laboratorio y reutilizar los
roles EKS existentes y LabRole para Lambda. Los scripts no crean roles IAM.

La carpeta `.lab-private/` contiene estado y configuración privada generada. No
debe publicarse ni incluirse en entregas. Los archivos originales PDF/ZIP se
conservan por separado; esta versión es una adaptación docente del material.

Autoría original del material: Ignacio A. Pastenet M., diseñador de asignatura.
Adaptación docente v3: correcciones de consistencia para ARY1102, 2026.

## Pruebas de arquitectura v3

Seguir la sección 11 de [la guía](scripts/deploy-guide.md#11-evidencias-adicionales-del-et-v3) para recuperación, carga HPA e idempotencia. Los registros generados corresponden al entorno de cada estudiante. La versión v3 se acompaña del encargo y la rúbrica de evaluación ajustados.
