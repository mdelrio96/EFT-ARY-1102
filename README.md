# CleanMarket Fintech SpA: arquitectura híbrida en AWS

Proyecto de la Evaluación Final Transversal de Arquitectura Cloud (ARY1102). Implementa el comercio electrónico de CleanMarket, una empresa de productos de higiene y limpieza, con una arquitectura híbrida desplegada en AWS Academy Learner Lab: el catálogo corre en Amazon EKS y el carrito y las órdenes corren en servicios serverless.

Toda la infraestructura se define con Terraform y se despliega con GitHub Actions. La región es `us-east-1`, en las zonas `us-east-1a` y `us-east-1b`.

## Resumen

| Carga | Servicio | Detalle |
|---|---|---|
| Sitio web | S3 Static Website | Frontend que llama a una única URL de API Gateway |
| Entrada | API Gateway REST (stage `prod`) | 10 operaciones con CORS; agrega un header secreto hacia el ALB |
| Productos | Amazon EKS | 4 microservicios CRUD (`get`, `create`, `update`, `delete`), de 2 a 5 réplicas con HPA |
| Carrito | Lambda `procesar-carrito` (Cart) + DynamoDB | Carrito por usuario con TTL |
| Órdenes | Lambda `crear-orden` (Create-Order) → SQS → Lambda `procesar-orden` (Process-Order) | La compra se acepta y se encola; el procesamiento es asíncrono |
| Persistencia | RDS MySQL 8.4 Multi-AZ, privada | Productos y órdenes confirmadas |
| Resiliencia | SQS DLQ + alarma de CloudWatch | Tras 3 recepciones fallidas el mensaje pasa a la DLQ |
| Imágenes | ECR | 4 repositorios con tags inmutables |

## Arquitectura

![Diagrama de arquitectura TO-BE](04-informe-diagrama/arquitectura-cleanmarket-tobe.png)

Red: VPC `10.36.0.0/22` con seis subredes `/25` en dos zonas.

| Capa | Subredes | Contenido | Salida |
|---|---|---|---|
| Pública | 10.36.0.0/25 y 10.36.0.128/25 | ALB, NAT Gateway (único) | Internet Gateway |
| Aplicación | 10.36.1.0/25 y 10.36.1.128/25 | Nodos EKS, pods, Lambda Process-Order | NAT; DynamoDB por VPC Endpoint |
| Datos | 10.36.2.0/25 y 10.36.2.128/25 | RDS Multi-AZ | Solo ruta local |

Seguridad: los Security Groups encadenan las capas (`SG-ALB` → `SG-EKS` → `SG-RDS`, y `SG-Lambda` → `SG-RDS`). El ALB solo acepta solicitudes que traigan el header que agrega API Gateway; el acceso directo responde 404. RDS no tiene acceso público.

Flujo síncrono (productos y carrito):

1. El usuario carga el sitio desde S3.
2. El sitio llama a API Gateway.
3. Para productos, API Gateway llama al ALB, que enruta al microservicio según el método HTTP.
4. El pod consulta o modifica RDS.
5. Para el carrito, API Gateway invoca la Lambda Cart, que usa DynamoDB.

Flujo asíncrono (compra):

1. Create-Order calcula el total, guarda la orden como `pendiente` en DynamoDB y la publica en SQS. Responde `202`.
2. Process-Order consume el mensaje, guarda la orden en RDS y marca el estado `procesado` en DynamoDB.
3. El sitio consulta el estado hasta que aparece `procesado`.
4. La restricción `UNIQUE` sobre `order_id` hace idempotente el reenvío del mismo mensaje.

## Estructura del repositorio

| Ruta | Contenido |
|---|---|
| `infra/cleanmarket/` | Terraform: red, seguridad, EKS, RDS, DynamoDB, SQS, Lambda, API Gateway, ECR |
| `desarrolloappEFT/` | Aplicación: microservicios, Lambdas, frontend, manifiestos de Kubernetes y pruebas (ver su [README](desarrolloappEFT/README.md)) |
| `.github/workflows/eft-cleanmarket.yaml` | Pipeline de validación, despliegue y pruebas |
| `script/` | Scripts de apoyo: estado de Terraform, manifiestos, sitio S3 y prueba de flujo |
| `docs/` | Contrato de arquitectura y restricciones del laboratorio |
| `04-informe-diagrama/` | Diagramas de arquitectura y su generador |

## Cómo desplegarlo

### Requisitos

- Una cuenta de AWS Academy Learner Lab activa (el proyecto usa solo `LabRole`).
- Una cuenta de GitHub con un repositorio propio que contenga este código, ya sea un fork o un clon subido a esa cuenta. Los workflows se ejecutan con GitHub Actions desde esa cuenta.

### Pasos

1. Crear el repositorio propio con una de estas dos opciones:
   - **Fork:** en la página del repositorio, pulsar **Fork** y elegir la cuenta de destino. En el fork, abrir la pestaña **Actions** y habilitar los workflows, porque GitHub los desactiva por defecto.
   - **Clon:** clonar el repositorio, crear un repositorio vacío en la cuenta propia y subir el código allí:
     ```bash
     git clone <URL_DE_ESTE_REPOSITORIO>
     cd <CARPETA_CLONADA>
     git remote set-url origin <URL_DEL_REPOSITORIO_PROPIO>
     git push -u origin main
     ```
2. En el Learner Lab, abrir **AWS Details → AWS CLI → Show** y copiar las tres credenciales.
3. En el repositorio propio (el fork o el clon subido), ir a **Settings → Secrets and variables → Actions** y crear los secretos:
   - `AWS_ACCESS_KEY_ID`
   - `AWS_SECRET_ACCESS_KEY`
   - `AWS_SESSION_TOKEN`
4. Ir a **Actions → EFT · CleanMarket → Run workflow**, elegir la acción `desplegar` y ejecutar. Deja vacío el tag de imágenes para usar el commit actual.
5. Esperar el despliegue completo. El EKS y el RDS Multi-AZ son los recursos más lentos de crear; conviene dejar al menos 90 minutos de margen antes de una demostración.
6. Al terminar, abrir el resumen de la ejecución: trae la URL del sitio en S3, la URL de la API, el tag de las imágenes y el resultado de una prueba de punta a punta.

El pipeline crea solo el bucket de estado de Terraform (`cleanmarket-tfstate-<ID de cuenta>`), aplica la infraestructura, construye y publica las 4 imágenes en ECR, aplica los manifiestos en EKS, publica el sitio en S3 y ejecuta la prueba de flujo.

### Acciones del workflow

| Acción | Qué hace |
|---|---|
| `desplegar` | Infraestructura, imágenes, Kubernetes, sitio y prueba de punta a punta |
| `actualizar-app` | Solo reconstruye imágenes y vuelve a aplicar la aplicación |
| `infraestructura` | Solo aplica Terraform |
| `plan` | Muestra los cambios de Terraform sin aplicarlos |
| `prueba-hpa`, `prueba-pod`, `prueba-idempotencia` | Pruebas de escalado, recuperación de un pod e idempotencia, con evidencia descargable |
| `desbloquear` | Libera el candado del estado de Terraform si una ejecución quedó cortada |
| `eliminar` | Destruye toda la infraestructura |

Los pushes y los pull requests ejecutan solo la validación (Terraform, pruebas unitarias, manifiestos y scripts), sin credenciales de AWS.

### Eliminar la infraestructura

Ejecutar el workflow con la acción `eliminar`. Conviene hacerlo al terminar: el NAT Gateway, EKS y RDS tienen costo mientras estén activos.

## Restricciones del Learner Lab

- Solo existe `LabRole`: no se crean roles IAM propios, por lo que no hay privilegio mínimo por función.
- Un solo NAT Gateway y una sola IP elástica.
- Las credenciales vencen con la sesión del laboratorio: hay que actualizar los tres secretos antes de cada despliegue.
- Container Insights no está disponible; el HPA se observa con `kubectl`.
- Un reinicio del laboratorio borra la cuenta: el bucket de estado se vuelve a crear con el siguiente despliegue.

El detalle está en [`docs/00-contrato-arquitectura.md`](docs/00-contrato-arquitectura.md) y [`docs/02-lab-y-patron-estado.md`](docs/02-lab-y-patron-estado.md).
