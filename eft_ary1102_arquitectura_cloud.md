# Evaluación Final Transversal (EFT)
**Encargo con Presentación | Estudiante**  
*Duoc UC - Subdirección de Diseño Curricular e Instruccional | 2026*  
*Versión docente v3 | Exigencia 60% | 30-11-2026*

| Sigla | Nombre Asignatura | Tiempo Asignado | % Ponderación | Semana inicio EP |
| :--- | :--- | :--- | :--- | :--- |
| **ARY1102** | **Arquitectura Cloud** | 12 H | 40% | 17 |

---

## 1. Instrucciones generales

### Descripción
La presente Evaluación Final Transversal (EFT), de carácter sumativo e individual, consiste en desarrollar una propuesta integral de arquitectura cloud moderna utilizando servicios de AWS, permitiendo evaluar de forma global el dominio del estudiante respecto a los Resultados de Aprendizaje **RA1, RA2, RA3 y RA4** de la asignatura Arquitectura Cloud.

El estudiante deberá analizar, diseñar, justificar e implementar una solución cloud híbrida basada en servicios PaaS y Serverless, considerando aspectos de:
* Arquitectura empresarial
* Escalabilidad
* Alta disponibilidad
* Seguridad
* Optimización de costos
* Desacoplamiento
* Modernización tecnológica
* Gobierno cloud
* Buenas prácticas AWS Well-Architected

La evaluación contempla la elaboración de un **informe técnico consolidado** y una **presentación oral con demostración técnica en AWS Academy Learner Lab**.

* **Tiempo asignado:** 12 horas pedagógicas en laboratorio para el encargo y 10 minutos para la presentación oral por cada estudiante.
* **Modalidad:** Individual. *(Nota: Se sugiere al estudiante continuar en casa para avanzar en su encargo y posterior presentación).*
* **Fechas:** Las instrucciones se entregarán en la **semana 17** del módulo. La entrega del producto e instancia de presentación deberá realizarse en la **semana 18**.

### Indicadores de logro evaluados
* **IL1.1:** Identifica un escenario empresarial, proponiendo el rol del arquitecto cloud en la toma de decisiones tecnológicas relacionándolas con los objetivos del negocio.
* **IL1.2:** Describe el Well-Architected Framework como pilares fundamentales en el correcto diseño, implementación, seguridad y costos para una organización empresarial.
* **IL1.3:** Analiza los requerimientos funcionales y no funcionales de acuerdo a las necesidades y estrategias del negocio.
* **IL2.1:** Planifica el modelo de nube adecuado (pública, privada o híbrida), justificando su elección según requerimientos técnicos y del negocio.
* **IL2.2:** Diseña una solución cloud considerando escalabilidad, seguridad y alta disponibilidad (Multi-AZ), incorporando el uso de contenedores para el despliegue de aplicaciones, representándola mediante un diagrama de arquitectura.
* **IL2.3:** Implementa una arquitectura cloud configurando servicios de red, seguridad y alta disponibilidad, desplegando aplicaciones en contenedores, asegurando la conectividad, el correcto funcionamiento y el cumplimiento de buenas prácticas.
* **IL3.1:** Compara arquitecturas tradicionales con arquitecturas basadas en orquestación de contenedores y servicios PaaS, con la finalidad de maximizar el rendimiento, la disponibilidad y la eficiencia en la administración y operación.
* **IL3.2:** Diseña una arquitectura cloud basada en patrones de orquestación de contenedores y servicios PaaS, considerando escalabilidad, seguridad y alta disponibilidad.
* **IL3.3:** Implementa una solución cloud basada en orquestación de contenedores y servicios PaaS, desplegando aplicaciones, gestionando su operación y automatización, y validando su funcionamiento de acuerdo con las estrategias del negocio.
* **IL4.1:** Evalúa una arquitectura serverless en términos de costos, seguridad, rendimiento y alineación con los objetivos y estrategias del negocio, proponiendo mejoras en su funcionamiento.
* **IL4.2:** Diseña una arquitectura cloud basada en servicios serverless, considerando desacoplamiento y escalabilidad automática.
* **IL4.3:** Implementa una solución serverless funcional, integrando servicios como funciones, APIs y almacenamiento, validando su correcto funcionamiento.

---

## Tabla Resumen de Entregables

| Entregable Oficial | Porcentaje | Formato Requerido | Plazo y Espacio de Entrega |
| :--- | :---: | :--- | :--- |
| **Componente 1: Informe Técnico (Encargo)** | **30%** del ET | Archivo único en PDF o Word (Máx. 30 páginas). Debe seguir estructura formal (Portada, Índice, Introducción, Desarrollo 1.1 al 1.12, Conclusiones y Bibliografía APA v7). | **Semana 18:** Entrega digital individual a través de la plataforma Blackboard (AVA). |
| **Componente 2: Defensa Oral y Demostración** | **70%** del ET | Presentación ejecutiva en PowerPoint (Soporte visual) + Demostración técnica en vivo en la consola de AWS. | **Semana 18:** Instancia presencial individual en el laboratorio. Duración: 10 minutos. |

---

## Instrucciones de la Evaluación

### Estructura del Informe Técnico (Apartados 1.1 a 1.12)

#### 1.1 Análisis del Caso de Negocio (IE1.1.1)
* Diagnóstico empresarial, análisis del problema y propuesta cloud inicial.
* Beneficios esperados (técnicos, financieros, estratégicos).
* Objetivos del negocio y decisiones cloud alineadas.

#### 1.2 Evaluación AWS Well-Architected (IE1.2.2)
* Riesgos identificados y oportunidades de mejora por pilar.
* Análisis técnico de la arquitectura propuesta.
* Recomendaciones y mejoras específicas (seguridad, costos, confiabilidad, rendimiento, excelencia operativa, sostenibilidad).

#### 1.3 Requerimientos Funcionales y No Funcionales (IE1.3.1)
* **RF:** CRUD de productos, carrito, órdenes, identificación de sesión e integración de APIs.
* **RNF:** Escalabilidad, seguridad, disponibilidad, tolerancia a fallos, rendimiento, costos, monitoreo, mantenibilidad.
* Clasificación, prioridad y criterios de aceptación verificables vinculados al caso.

#### 1.4 Justificación del Modelo Cloud (IE2.1.2)
* Selección y justificación del modelo de nube pública.
* Beneficios técnicos, financieros y estratégicos.
* Reducción CAPEX por OPEX alineada a objetivos del negocio.

#### 1.5 Diagrama de Arquitectura Cloud (IE2.2.1)
* Diagrama con VPC, Route Tables, IGW, NAT GW, Security Groups, 2 subredes públicas + 2 privadas App + 2 privadas Data.
* Componentes cloud: ALB, API Gateway, Lambda, EKS, ECR, RDS MySQL Multi-AZ, DynamoDB, SQS, CloudWatch, S3 Static Website.
* Diagrama coherente con lo desplegado: conectividad, seguridad, alta disponibilidad y flujos.
* *Herramienta sugerida:* Draw.io (https://app.diagrams.net/).

#### 1.6 Configuración de Red, Seguridad y Alta Disponibilidad (IE2.3.1)
* Servicios de red configurados (VPC, subredes, IGW, NAT GW, Route Tables).
* Matriz origen/destino/puerto y Security Groups segmentados por capa (ALB, EKS, RDS, Lambda).
* Alta disponibilidad (Multi-AZ, ALB, redundancia) y conectividad funcional.

#### 1.7 Estrategia de Modernización Tecnológica (IE3.1.2)
* Modernización basada en microservicios, orquestación de contenedores y desacoplamiento.
* Ventajas operacionales, técnicas y automatización.
* Impacto en el negocio y alineación estratégica.

#### 1.8 Escalabilidad, Seguridad y Alta Disponibilidad en el diseño (IE3.2.2)
* **Escalabilidad:** HPA bajo carga registrada, límites del Node Group y concurrencia Lambda configurada.
* **Seguridad:** IAM, Security Groups, cifrado (EBS, RDS), segmentación de red.
* **Alta disponibilidad:** Multi-AZ, RDS Multi-AZ, redundancia arquitectónica.

#### 1.9 Despliegue en Orquestación de Contenedores y PaaS (IE3.3.1)
* Imágenes Docker construidas y almacenadas en repositorios ECR.
* Despliegue en EKS: Pods, Deployments, Services funcionales.
* Funcionamiento y prueba de recuperación de un pod, con consultas antes, durante y después.

#### 1.10 Mejoras de Optimización Serverless (IE4.1.2)
* Mejoras técnicas: desacoplamiento, escalabilidad, resiliencia.
* Comparar dos alternativas de optimización serverless: costo estimado, supuestos y riesgos.
* Mejoras operacionales: menos administración, auto-scaling nativo.

#### 1.11 Servicios Serverless y Desacoplamiento (IE4.2.1)
* Desacoplamiento y comunicación asincrónica (SQS).
* Separación de responsabilidades: Lambda (carrito y órdenes) vs EKS (CRUD productos).
* Prueba de orden repetida: mismo `orderId`, una fila RDS; explicar reintentos, visibilidad y DLQ.

#### 1.12 Implementación de Funciones, APIs y Almacenamiento (IE4.3.1)
* **EKS Pods y su Código:**
  * Pod `get-products`: consultar productos (MySQL)
  * Pod `create-product`: crear productos (MySQL)
  * Pod `update-product`: modificar productos (MySQL)
  * Pod `delete-product`: eliminar productos (MySQL)
* **Funciones Lambda y su Código:**
  * Lambda `Cart`: CRUD carrito (DynamoDB)
  * Lambda `Create-Order`: calcula total, publica en SQS y permite consultar el estado por `orderId`
  * Lambda `Process-Order`: consume SQS, guarda en MySQL y actualiza el estado consultable
* **API Gateway:** APIs REST funcionales, ruteo hacia Lambda y EKS.
* **SQS:** Cola de procesamiento asíncrono de órdenes.
* **DynamoDB:** Tabla carrito, persistencia temporal con TTL.
* **S3 Static Website:** Archivos HTML, CSS, JS.
* Pruebas APIs end-to-end, integración serverless + EKS y validación funcional completa de la aplicación (CRUD + carrito + orden + confirmación).

### Aspectos Formales del Informe
* **Formato:** PDF o Word (máx. 30 páginas).
* **Estructura obligatoria:** Portada (con nombre, sección, fecha), Índice, Introducción, Desarrollo (puntos 1.1 al 1.12), Conclusiones y Bibliografía (APA v7).
* Evidencias gráficas y diagramas con nomenclatura legible.
* Entrega individual a través de Blackboard (AVA) en los plazos indicados por su docente.

### Materiales, Herramientas e Insumos Requeridos
* Acceso a AWS Academy Learner Lab (Nuevo curso habilitado para EFT).
* Aplicación web de prueba (recurso AVA).
* Script SQL para poblar la base de datos RDS MySQL (recurso AVA).
* Códigos fuentes Lambdas y microservicios Node.js (recurso AVA).
* Consola AWS / CloudShell.
* Herramientas para diagramas (Draw.io).

> *Nota: Los estudiantes pueden usar un proyecto de innovación personal o portafolio como caso de estudio siempre que cumpla los objetivos e indicadores de esta evaluación.*

---

## Consideraciones para la Presentación

La presentación debe incluir los siguientes elementos:

* **2.1 Diseño Arquitectura TO-BE Completa (IE2.2.1):** Diagrama completo con VPC Multi-AZ, subredes, ALB, API Gateway, EKS, Lambda, RDS, DynamoDB, SQS, S3; separación en capas (pública, privada App, privada Data) con segmentación y seguridad; flujo de comunicación ($\text{frontend} \rightarrow \text{APIGW} \rightarrow \text{EKS/Lambda} \rightarrow \text{BD}$).
* **2.2 Explicación Arquitectura Cloud TO-BE (IE2.3.1):** Configuración de servicios de red (VPC, subredes, IGW, NAT GW, Route Tables), Security Groups segmentados por capa, componentes de alta disponibilidad y conectividad funcional demostrada en consola AWS.
* **2.3 Uso de Servicios PaaS - Orquestación de Contenedores (IE3.3.1):** Cluster EKS funcional con pods desplegados (`get-products`, `create-product`, `update-product`, `delete-product`), imágenes Docker en ECR y manifiestos K8s aplicados (Deployments, Services), CRUD operativo vía $\text{ALB} \rightarrow \text{EKS} \rightarrow \text{RDS}$, recuperar un pod y explicar los resultados observados.
* **2.4 Escalabilidad, Seguridad y HA (IE3.2.2):** HPA activo (mostrar registro de carga y cambio de réplicas; explicar concurrencia Lambda y Multi-AZ), seguridad (IAM roles, Security Groups, cifrado, segmentación) y alta disponibilidad (Multi-AZ, RDS Multi-AZ, redundancia demostrada).
* **2.5 Uso de Servicios Serverless (IE4.2.1):** Arquitectura serverless desacoplada (Lambda, API Gateway, DynamoDB, SQS), separación de responsabilidades (EKS vs Lambda), demostrar idempotencia del mismo `orderId` en RDS y explicar asincronía, reintentos y DLQ.
* **2.6 Aplicación Funcional - Demo en vivo (IE4.3.1):** Frontend S3, API Gateway, EKS pods y Lambdas operativos; flujo completo ($\text{CRUD productos} + \text{carrito} + \text{crear orden} \rightarrow \text{SQS} \rightarrow \text{procesar orden} \rightarrow \text{confirmación}$) y validación funcional end-to-end.
* **2.7 Conclusiones:** Síntesis de la solución implementada y principales logros, relación entre decisiones de arquitectura y objetivos del negocio, aprendizajes y oportunidades de mejora futura.

### Aspectos formales de la presentación
* **Duración:** 10 minutos por estudiante.
* **Apoyo visual:** PowerPoint y demostración en vivo en consola AWS (AWS Academy).
* **Metodología:** Presentación ejecutiva técnica.

---

## Checklist de Antecedentes Mínimos Requeridos

### Para el Informe (Encargo)
- [ ] Matriz de Requerimientos Funcionales y No Funcionales del caso "CleanMarket Fintech SpA".
- [ ] Análisis de brechas y riesgos basado en los pilares de AWS Well-Architected.
- [ ] Diagrama de Arquitectura TO-BE exportado de Draw.io con nomenclatura legible.
- [ ] Capturas de pantalla con las evidencias gráficas de las configuraciones macro realizadas.

### Para la Presentación y Demo
- [ ] Entorno de AWS Academy Learner Lab activo y con los servicios encendidos para revisión.
- [ ] Diapositivas con el Diagrama de Arquitectura TO-BE completo (capas Pública, APP y DATA).
- [ ] Código fuente desplegado y operativo (Pods en EKS, Lambdas, tablas en DynamoDB y colas SQS).

---

## Aclaraciones de Alcance y Calificación (Versión Docente Corregida)

1. **Alcance funcional:** Se identifica la sesión de compra mediante `userId`. No se exige desarrollar registro, autenticación ni administración de clientes. El identificador de sesión no equivale a autenticación.
2. **Arquitectura híbrida:** Combina contenedores/PaaS y servicios serverless en AWS pública. No se exige infraestructura privada ni on-premises. Se mantienen los servicios y el diseño de red requeridos.
3. **Confirmación:** `POST /api/orders` devuelve recepción pendiente con `orderId`. `GET /api/orders/{orderId}?userId=...` permite consultar el estado. Solo se informa *"Su pedido fue procesado"* cuando `Process-Order` persistió la orden en RDS y actualizó su estado en DynamoDB.
4. **Evidencias:** El informe técnico es obligatorio y no se sustituye por PowerPoint. El informe cubre los apartados 1.1 a 1.12; la pauta asigna 30 puntos al encargo y 70 a presentación/demostración, sin duplicar ponderaciones. Se conservan los 12 indicadores y sus niveles de logro.
5. **Calificación:** Exigencia del 60% en escala de 1,0 a 7,0. Con $P$ puntos totales ($0$ a $100$):
   * De $0$ a $60$: $\text{nota} = 1 + 3 \times \frac{P}{60}$
   * De $60$ a $100$: $\text{nota} = 4 + 3 \times \frac{P - 60}{40}$
   * Se redondea la nota final a un decimal. $60$ puntos equivalen a nota $4,0$.
6. **Material de apoyo:** Utilizar `desarrolloappEFT_v3.zip`. Las restricciones del Learner Lab del ET deben comprobarse antes de la demostración. Se mantiene la excepción de Container Insights si faltan permisos; esto no elimina el monitoreo general requerido con CloudWatch.

---

## 2. Caso / Antecedentes

### Caso: "CleanMarket Fintech SpA - Plataforma Cloud Híbrida para Comercio Electrónico"
CleanMarket Fintech SpA es una startup orientada a la comercialización online de productos de higiene y limpieza para hogares, oficinas e industrias. Debido al crecimiento proyectado y a la necesidad de posicionarse rápidamente en el mercado nacional, la empresa requiere implementar una plataforma tecnológica moderna, escalable, segura y altamente disponible utilizando AWS Cloud.

#### 1. Necesidades de la organización
* Visualización de productos y administración de productos
* Gestión de carrito de compras y registro de órdenes
* Escalabilidad automática y alta disponibilidad
* Integración de microservicios y arquitectura desacoplada
* Optimización operacional y financiera

#### 2. Objetivo del Proyecto
Diseñar e implementar una arquitectura cloud híbrida moderna en AWS que permita soportar una plataforma e-commerce escalable, segura y altamente disponible para la venta online de productos de higiene y limpieza, integrando frontend estático, APIs desacopladas, microservicios, contenedores, base de datos relacional, servicios serverless, mensajería desacoplada, alta disponibilidad Multi-AZ, seguridad/segmentación de red y buenas prácticas AWS Well-Architected.

#### 3. Arquitectura Esperada (TO-BE) - Servicios AWS Obligatorios

| Capa | Servicio AWS |
| :--- | :--- |
| **Frontend** | Amazon S3 Static Website Hosting |
| **API Layer** | Amazon API Gateway |
| **Servicios Serverless** | AWS Lambda |
| **Contenedores y PaaS** | Amazon EKS + Amazon ECR |
| **Base de Datos Relacional** | Amazon RDS MySQL Multi-AZ |
| **Base de Datos NoSQL** | Amazon DynamoDB |
| **Mensajería** | Amazon SQS |
| **Red y Conectividad** | Amazon VPC, Internet Gateway, NAT Gateway, Route Tables, Security Groups |
| **Alta Disponibilidad** | Application Load Balancer (ALB) |
| **Observabilidad** | Amazon CloudWatch |

#### 4. Diseño de Red Obligatorio

| Componente de Red | Descripción |
| :--- | :--- |
| **VPC Multi-AZ CIDR /22** | Amazon VPC configurada en alta disponibilidad Multi-AZ con bloque CIDR `/22` |
| **2 Subredes Públicas** | Destinadas a Application Load Balancer |
| **2 Subredes Privadas APP** | Destinadas a Amazon EKS, microservicios y backend |
| **2 Subredes Privadas DATA** | Destinadas a Amazon RDS MySQL |
| **Endpoint Gateway** | Acceso privado a Amazon DynamoDB mediante VPC Endpoint Gateway |

#### 5. Funcionalidades Esperadas
* Consultar productos (`EKS Pod GET` $\rightarrow$ MySQL)
* Crear productos (`EKS Pod POST` $\rightarrow$ MySQL)
* Modificar productos (`EKS Pod PUT` $\rightarrow$ MySQL)
* Eliminar productos (`EKS Pod DELETE` $\rightarrow$ MySQL)
* Agregar/quitar productos del carrito (`Lambda Cart` $\rightarrow$ DynamoDB)
* Calcular total de compra (`Lambda Create-Order` $\rightarrow$ lee DynamoDB)
* Crear orden y publicar en SQS (`Lambda Create-Order` $\rightarrow$ SQS)
* Procesar orden (`Lambda Process-Order` consumer SQS $\rightarrow$ guarda en MySQL)
* Confirmar al usuario solo tras persistir la orden: el frontend consulta su estado por `orderId`

#### 6. Componentes esperados de la arquitectura

| Componente / Servicio | Funcionalidad |
| :--- | :--- |
| **Amazon S3** | Hosting del frontend estático: HTML, CSS y JavaScript. |
| **Amazon API Gateway** | Exposición de APIs REST y ruteo hacia Lambda y EKS. |
| **Amazon EKS** | Microservicios (4 Deployments Node.js, con réplicas): `get-products`, `create-product`, `update-product`, `delete-product` (MySQL). |
| **AWS Lambda** | Funciones serverless (3 Node.js): `Cart` (CRUD carrito en DynamoDB), `Create-Order` (calcula total, publica en SQS, consulta estado), `Process-Order` (consume SQS, guarda en MySQL, actualiza estado). |
| **Amazon RDS MySQL** | Almacenamiento relacional de productos y órdenes. |
| **Amazon DynamoDB** | Carrito y estado de órdenes por sesión y `orderId`, con TTL de expiración. |
| **Amazon SQS** | Procesamiento desacoplado de órdenes (`Create-Order` publica, `Process-Order` consume y procesa). |

#### Desafíos técnicos y estratégicos
1. Diseñar una arquitectura cloud moderna basada en servicios híbridos PaaS y Serverless.
2. Implementar una arquitectura desacoplada utilizando API Gateway, Lambda y SQS.
3. Diseñar e implementar alta disponibilidad Multi-AZ.
4. Incorporar microservicios mediante Amazon EKS.
5. Aplicar segmentación y seguridad mediante VPC y Security Groups.
6. Implementar almacenamiento relacional y NoSQL.
7. Incorporar mecanismos de monitoreo y observabilidad.
8. Aplicar principios AWS Well-Architected.
9. Justificar técnica, financiera y estratégicamente las decisiones cloud.
10. Proponer mejoras de optimización y modernización tecnológica.

### Requisitos de Evidencia y Defensa Individual (V3)
1. **Informe (máx. 30 páginas):** Criterios de aceptación RF/RNF; matriz origen/destino/puerto; RDS privado y acceso autorizado; dos alternativas de optimización serverless con costos, supuestos y riesgos. Identificar puntos únicos de falla.
2. **HPA (IE3.2.2):** Registro previo fechado con carga, CPU y réplicas antes/durante/después; evidenciar aumento y estabilización. Mostrar HPA activo y explicar concurrencia Lambda y capacidad de nodos. El máximo del Node Group no demuestra autoescalamiento de nodos.
3. **Recuperación (IE3.3.1):** En vivo, eliminar un pod, comprobar reemplazo y registrar consultas antes/durante/después. Explicar tiempos y errores observados. La prueba no representa caída de una AZ.
4. **Idempotencia (IE4.2.1):** En vivo, repetir un evento con igual `orderId` y comprobar una fila RDS. Explicar reintentos, visibilidad y DLQ. Un POST con otro `orderId` corresponde a otra compra.
5. **Defensa (10 min):** Arquitectura/decisiones (2 min); aplicación (3 min); pruebas (3 min); dos preguntas individuales (2 min). Cada deficiencia se evalúa en su indicador; evitar descuentos globales duplicados.
6. **Checklist:** Registros HPA; guion de recuperación; evento y consulta SQL; costos/supuestos; matriz de seguridad y diagrama. Se mantiene la excepción de Container Insights por permisos del laboratorio.

---

## 3. Pauta de Evaluación

### Niveles de logro

| Categoría | % logro | Descripción niveles de logro |
| :--- | :---: | :--- |
| **Muy buen desempeño** | 100% | Demuestra un desempeño destacado, evidenciando el logro de todos los aspectos evaluados en el indicador. |
| **Buen desempeño** | 80% | Demuestra un alto desempeño del indicador, presentando pequeñas omisiones, dificultades y/o errores. |
| **Desempeño aceptable** | 60% | Demuestra un desempeño competente, evidenciando el logro de los elementos básicos del indicador, pero con omisiones, dificultades o errores. |
| **Desempeño incipiente** | 30% | Presenta importantes omisiones, dificultades o errores en el desempeño, que no permiten evidenciar los elementos básicos del logro del indicador, por lo que no puede ser considerado competente. |
| **Desempeño no logrado** | 0% | No aporta evidencia pertinente para acreditar el indicador evaluado. |

### Rúbrica de Evaluación

#### Dimensión: Encargo (30%)

| Indicador de Evaluación | Muy buen desempeño (100%) | Buen desempeño (80%) | Desempeño aceptable (60%) | Desempeño incipiente (30%) | Desempeño no logrado (0%) | Pond. |
| :--- | :--- | :--- | :--- | :--- | :--- | :---: |
| **IE1.1.1:** Analiza un caso empresarial identificando necesidades tecnológicas y proponiendo decisiones cloud alineadas al negocio. | Analiza necesidades técnicas, financieras y estratégicas. Vincula decisiones y beneficios medibles con objetivos concretos del negocio. | Analiza las necesidades principales y alinea decisiones con el negocio; presenta omisiones menores en beneficios o justificación. | Identifica necesidades generales y decisiones pertinentes, con análisis o beneficios poco desarrollados. | Presenta análisis superficial o decisiones con escasa relación con las necesidades del caso. | No aporta evidencia de análisis del caso ni decisiones cloud vinculadas al negocio. | **5%** |
| **IE1.2.2:** Analiza una arquitectura propuesta identificando mejoras en seguridad, costos, confiabilidad y eficiencia del rendimiento, excelencia operativa y sostenibilidad según AWS Well-Architected. | Analiza los seis pilares, identifica riesgos del diseño y propone mitigaciones justificadas, incluyendo puntos únicos de falla. | Analiza los pilares y propone mejoras pertinentes; presenta pequeñas omisiones en riesgos o mitigaciones. | Reconoce los pilares y mejoras básicas, con análisis limitado de riesgos y medidas concretas. | Menciona pilares o mejoras genéricas, con errores conceptuales y escasa relación con el diseño. | No aporta análisis de pilares ni mejoras pertinentes a la arquitectura. | **5%** |
| **IE1.3.1:** Levanta requerimientos funcionales y no funcionales a partir de un caso de negocio. | Clasifica y prioriza RF/RNF del caso; formula criterios de aceptación verificables, coherentes con el alcance funcional y técnico. | Clasifica y prioriza los requerimientos principales; algunos criterios de aceptación presentan omisiones menores. | Identifica RF/RNF pertinentes; la priorización o los criterios de aceptación son incompletos. | Lista requerimientos incompletos, mal clasificados o escasamente vinculados al caso. | No aporta requerimientos funcionales y no funcionales pertinentes al caso. | **5%** |
| **IE2.1.2:** Justifica la selección del modelo cloud más adecuado para un escenario empresarial específico. | Justifica nube pública con criterios técnicos, financieros y estratégicos; explicita supuestos, beneficios y restricciones del laboratorio frente a producción. | Justifica el modelo con criterios técnicos y de negocio; presenta omisiones menores en costos o supuestos. | Selecciona nube pública y explica beneficios básicos; la justificación financiera o estratégica es limitada. | Selecciona un modelo con justificación genérica o insuficiente para las necesidades del negocio. | No justifica el modelo cloud seleccionado para el caso. | **5%** |
| **IE3.1.2:** Recomienda una estrategia de modernización tecnológica basada en orquestación de contenedores y servicios PaaS según necesidades del negocio. | Propone modernización viable con contenedores, PaaS y desacoplamiento; explica beneficios operacionales, riesgos y alineación con objetivos del caso. | Propone modernización viable con pequeñas omisiones en riesgos, operación o alineación al negocio. | Propone estrategia pertinente, pero analiza superficialmente sus componentes, beneficios o viabilidad. | Menciona tecnologías sin integrarlas en una estrategia coherente de modernización. | No aporta una estrategia de modernización pertinente al caso. | **5%** |
| **IE4.1.2:** Propone mejoras de optimización técnica y financiera para una arquitectura serverless. | Compara dos optimizaciones serverless; estima costos con supuestos y justifica beneficios, riesgos y efectos operacionales. | Compara alternativas pertinentes; presenta pequeñas omisiones en costos, supuestos o riesgos. | Propone mejoras pertinentes, pero la comparación o su sustento técnico y financiero es incompleto. | Menciona mejoras genéricas sin comparación ni sustento técnico y financiero suficiente. | No aporta mejoras de optimización serverless pertinentes al caso. | **5%** |

#### Dimensión: Presentación (70%)

| Indicador de Evaluación | Muy buen desempeño (100%) | Buen desempeño (80%) | Desempeño aceptable (60%) | Desempeño incipiente (30%) | Desempeño no logrado (0%) | Pond. |
| :--- | :--- | :--- | :--- | :--- | :--- | :---: |
| **IE2.2.1:** Diseña un diagrama de arquitectura cloud representando la topología TO-BE con sus componentes lógicos y flujos de comunicación. | Presenta y explica un diagrama completo, legible y coherente con lo desplegado: seis subredes, servicios, límites de red, seguridad y flujos síncronos y asíncronos. | Presenta un diagrama coherente y explica los flujos; existen omisiones menores de nomenclatura o componentes. | Representa la arquitectura básica y sus flujos principales, con omisiones relevantes o explicación parcial. | Presenta un diagrama incompleto o con errores conceptuales que dificultan comprender los flujos. | No presenta un diagrama pertinente que represente la solución del caso. | **10%** |
| **IE2.3.1:** Configura la infraestructura base de red y aislamiento de seguridad en el entorno cloud. | Demuestra red `/22` funcional, seis subredes y rutas; justifica matriz de tráfico, RDS privado y acceso autorizado. Explica las restricciones de IAM del laboratorio. | Demuestra red y seguridad funcionales; presenta pequeñas omisiones en matriz de tráfico, evidencias o justificación. | Configura red y seguridad parcialmente; la conectividad básica funciona, pero el aislamiento o su justificación son incompletos. | Presenta errores críticos de direccionamiento, rutas o seguridad que impiden la conectividad prevista. | No aporta evidencia de implementación de la red y seguridad requeridas. | **15%** |
| **IE3.2.2:** Integra de forma activa políticas de escalabilidad automática y alta disponibilidad en las capas de cómputo y servicios. | Muestra HPA activo y registro real de carga, CPU y réplicas antes, durante y después. Explica Multi-AZ, concurrencia Lambda y límites de capacidad, sin confundir réplicas y nodos. | Demuestra escalamiento de réplicas y alta disponibilidad; presenta pequeñas omisiones en registros, concurrencia o explicación de límites. | Configura mecanismos de escalamiento y alta disponibilidad, pero no demuestra completamente el cambio de réplicas bajo carga o sus límites. | Presenta configuración incompleta o errores conceptuales; no acredita funcionamiento del escalamiento ni redundancia suficiente. | No aporta evidencia de mecanismos de escalabilidad y alta disponibilidad implementados. | **10%** |
| **IE3.3.1:** Despliega la Infraestructura de orquestación de contenedores y servicios PaaS. | Demuestra los cuatro servicios EKS operativos y sus imágenes ECR. Recupera un pod en vivo y explica el reemplazo, los tiempos y los resultados de las consultas. | Demuestra despliegue funcional y recuperación; presenta pequeñas omisiones en registros o explicación operacional. | Demuestra despliegue parcialmente funcional o una recuperación incompletamente acreditada, con explicación limitada. | Registra intentos de despliegue con errores críticos que impiden operar los servicios requeridos. | No aporta evidencia de despliegue de contenedores y servicios PaaS. | **15%** |
| **IE4.2.1:** Implementa flujos de comunicación desacoplados utilizando arquitecturas orientadas a eventos. | Demuestra asincronía con SQS y separación de responsabilidades. Repite un evento con el mismo `orderId`, verifica una fila RDS y explica reintentos, visibilidad y DLQ. | Demuestra desacoplamiento e idempotencia; presenta omisiones menores al explicar reintentos, visibilidad o DLQ. | Demuestra mensajería y desacoplamiento, pero la prueba de idempotencia o su explicación es incompleta. | Presenta componentes aislados, comunicación defectuosa o errores conceptuales que impiden acreditar el desacoplamiento. | No aporta evidencia de un flujo serverless desacoplado. | **10%** |
| **IE4.3.1:** Implementa funciones, APIs y servicios de almacenamiento para construir una solución serverless funcional. | Demuestra el flujo integrado desde S3: CRUD, carrito, compra y confirmación. Correlaciona `orderId` con persistencia real en RDS y explica los estados pendiente y procesado. | Demuestra el flujo completo; presenta pequeñas omisiones en trazabilidad o explicación de la integración. | Demuestra una integración parcial; algunos servicios funcionan, pero falta acreditar etapas o trazabilidad del flujo completo. | Presenta errores críticos de integración que impiden completar la compra y su confirmación. | No aporta evidencia de una solución integrada funcional. | **10%** |

**Total Ponderación:** **100%**

---

## Anexo: Qué se espera de cada estudiante

Las siguientes instrucciones precisan los seis requisitos del caso. Cada estudiante debe realizar, documentar y explicar su propia implementación.

### 1. Informe técnico individual
* **Qué debes realizar:** Desarrollar los apartados 1.1 a 1.12 y relacionar las decisiones de arquitectura con las necesidades del caso.
* **Qué debes incorporar:** RF/RNF priorizados con criterios de aceptación verificables; matriz origen/destino/puerto; evidencia de RDS privado y acceso autorizado; diagrama coherente con lo implementado.
* **Qué debes justificar:** Comparar dos alternativas de optimización serverless con fuentes, costos estimados y supuestos. Explicar beneficios, riesgos, puntos únicos de falla y mitigaciones. El informe completo no debe superar 30 páginas.

### 2. Escalamiento HPA: registro previo y explicación (IE3.2.2)
* **Qué debes realizar:** Aplicar carga a consultas reales de la aplicación y observar el HPA. Registrar CPU solicitada/límite, objetivo del HPA y mínimo/máximo de réplicas.
* **Qué debes incorporar al informe:** Un registro propio y fechado con entorno, carga/concurrencia, duración, respuestas y errores; CPU, réplicas deseadas y disponibles antes, durante y después. Debe evidenciar aumento bajo carga y reducción/estabilización al retirarla.
* **Qué debes explicar en la defensa:** Mostrar HPA activo, interpretar el cambio de réplicas y distinguir pods de nodos. Explicar límites del Node Group y concurrencia Lambda. La carga se prepara antes; no debes esperar todo el ensayo durante los diez minutos.

### 3. Recuperación de un pod: demostración en vivo (IE3.3.1)
* **Qué debes realizar:** Consultar la aplicación, eliminar un solo pod de tu Deployment sin borrar el Deployment ni usar `--force`, y comprobar que aparece un reemplazo `Ready` y se recuperan las réplicas previstas.
* **Qué debes registrar:** Comandos, pod/UID original y nuevo, tiempo de recuperación y consultas antes, durante y después, incluyendo los errores si los hubo. Resume los resultados en el informe y conserva el registro original.
* **Qué debes explicar:** Qué componentes recuperan el pod y qué papel cumplen readiness y balanceo. Interpretar continuidad o interrupciones observadas y posibles mejoras. Esta prueba no acredita caída de una AZ completa.

### 4. Idempotencia de órdenes: demostración en vivo (IE4.2.1)
* **Qué debes realizar:** Partir de una orden procesada, conservar su evento original y reenviarlo por SQS manteniendo el mismo `orderId` y contenido.
* **Qué debes incorporar al informe:** Evento utilizado, consulta SQL y resultado antes/después que compruebe una sola fila para ese `orderId`. Correlacionar el nuevo `messageId` con CloudWatch; confirmar que el total se mantiene y el estado sigue procesado.
* **Qué debes explicar:** Por qué una reentrega no crea otra fila, cómo actúan reintentos, visibilidad y DLQ. Un nuevo POST que genera otro `orderId` representa otra compra; no es esta prueba de idempotencia.

### 5. Defensa individual: qué debes presentar y explicar
* **Qué debes preparar:** PowerPoint, consola AWS con el entorno activo, diagrama actualizado y comandos/evento de las dos pruebas listos para ejecutar.
* **Cómo debes usar los diez minutos:** Arquitectura y decisiones (2 min); aplicación integrada (3 min); recuperación e idempotencia en vivo (3 min); dos preguntas individuales (2 min). Mostrar el recorrido desde S3/API hacia los servicios y distinguir pedido pendiente de confirmación tras persistencia.
* **Qué se espera de tus respuestas:** Explicar y operar tu implementación con conceptos correctos, interpretar resultados y justificar decisiones. Las preguntas se vinculan a los indicadores defendidos; cada deficiencia se evalúa en su indicador, sin descuentos globales duplicados.

### 6. Checklist personal antes de entregar y presentar
* **Entrega formal:** Un único informe individual PDF o Word de máximo 30 páginas, con estructura, desarrollo 1.1 a 1.12 y bibliografía. Integra dentro de ese límite las tablas, capturas, comandos y resultados necesarios para evaluar tu trabajo.
* **Comprueba que incluya:** Criterios RF/RNF; matriz de seguridad; costos, fuentes y supuestos; diagrama; registro HPA de tres fases; recuperación con UID/tiempos/HTTP; evento de orden y consulta SQL de idempotencia.
* **Conserva disponibles para la defensa:** JSON/CSV, guiones, evento original y presentación. Toda evidencia debe identificar fecha y recursos de tu propio entorno; los resultados del material docente son ejemplos. Para Container Insights, documentar la restricción de permisos y explicar la alternativa, manteniendo el monitoreo general requerido.