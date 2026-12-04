# Revisión de Ola 2 (IaC, workflow, scripts, manifiestos y pruebas V3)

Fuente: revisión de solo lectura del agente `revisor-codigo` (2026-12-02). Estado de cada hallazgo después de las correcciones.

| ID | Sev. | Archivo | Problema | Estado |
|---|---|---|---|---|
| A1 | alta | `lambda/procesar-orden/index.js` | mysql2 usa `FOUND_ROWS` por defecto: el duplicado devolvía `affectedRows=1` y la prueba de idempotencia fallaba siempre | Corregido: `flags: ['-FOUND_ROWS']` |
| A2 | alta | `k8s/ingressclass.yaml` | `targetType` puede no existir en la CRD `IngressClassParams` de Auto Mode | Corregido: se quitó (va como anotación del Ingress) |
| A3 | alta | `infra/cleanmarket/main.tf`, `eks.tf` | La precondición exigía un `LabEksNodeRole`; lab.md solo nombra `LabEksClusterRole` | Corregido: si no hay rol de nodo, se usa el del cluster |
| A4 | alta | `k8s/ingress.yaml` | `conditions` (método + header) en Auto Mode | Pendiente de verificar en el Lab (EA3 usó condiciones por método con Auto Mode) |
| A5 | media-alta | `rds.tf` | Multi-AZ no documentado en lab.md | Corregido: variable `db_multi_az` (default true) |
| A6 | media | `variables.tf` | MySQL 8.0 fuera de soporte estándar en RDS | Corregido: 8.4 (verificar en la consola) |
| A7 | media | `script/publicar-frontend.sh` | Política pública bloqueada por la cuenta o SCP | Corregido: error explícito con diagnóstico |
| A8 | media | `k8s/init-db-job.yaml` | Límite de descargas de Docker Hub por la IP del NAT | Corregido: `public.ecr.aws/docker/library/mysql:8.4` |
| A9 | media | workflow | Inyección por `image_tag` y `hpa_workers` | Corregido: validación con regex y paso por `env` |
| A10 | media | workflow | `TF_VERSION 1.15.8` | Se mantiene (misma versión que EA3) |
| A11 | media | `lambda.tf` | ENI de Lambda en VPC retrasan el destroy | Documentado: reintentar `eliminar` |
| A12 | media | `apigateway.tf` | Throttling 200 rps contaminaba la prueba HPA con 429 | Corregido: 1000 rps / ráfaga 2000 |
| A13 | baja-media | workflow | `actualizar-app` no redespliega Lambdas ni API GW | Documentado: usar `desplegar` |
| A14 | baja | `script/aplicar-k8s.sh` | `.render/` no se borraba si fallaba | Corregido: `trap` |
| A15 | baja | `k8s/ingress.yaml` | Valor del header visible en anotaciones del Ingress | Aceptado en el Lab, documentado |
| A16 | baja | `pruebas-v3/prueba_idempotencia.py` | Respuestas no JSON rompían el script | Corregido |
| A17 | baja | `script/probar-flujo.sh` | `head -n -1` solo GNU | Corregido |
| A18-A20 | baja | varios | CHECK en tabla preexistente, ORDER# pendiente si SQS falla, versión EKS 1.34 | Sin acción; verificar versión EKS en el Lab |

## Cobertura de pruebas V3 tras las correcciones
- HPA: F1-F8 y F10 cubiertos (F4 CPU por pod ahora también en el CSV; F5 registra el tipo de error de red).
- Eliminación de pod: R1-R6 cubiertos (el CSV incluye el error de red de cada request).
- Idempotencia: I1-I7 cubiertos (evento original desde CloudWatch, SQL antes/después, cola y DLQ, horas UTC ISO, errores de `procesar-orden` desde el reenvío).

## Riesgos del primer despliegue
1. Ingress en Auto Mode (A4): falla tarde, después del apply de Terraform.
2. Roles EKS y políticas de Auto Mode en `LabEksClusterRole`.
3. RDS Multi-AZ y MySQL 8.4 en el Lab.
4. Duración del apply (35 a 50 min) frente a la vigencia de las credenciales: si vencen, usar `desbloquear` y luego `plan`.
5. Bucket público del sitio.
6. Costos: ejecutar `eliminar` al terminar cada sesión.
