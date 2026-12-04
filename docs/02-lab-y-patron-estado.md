# Restricciones del Lab y patrón de estado (Ola 2)

Fuente: inventario de solo lectura del agente `explorador` (2026-12-02).

## 1. Restricciones del Lab (`Arquitectura-Cloud/lab.md`)

| Tema | Restricción | Línea |
|---|---|---|
| IAM | No se crean usuarios, grupos ni roles (solo service-linked). Existe `LabRole` | l.194-199 |
| EKS | EKS asume `LabEksClusterRole` (cluster y nodo). Instancias nano a large | l.138-141 |
| EC2 | nano a large, solo On-Demand | l.50, l.79, l.81 |
| EC2 límite | Máx. 9 instancias concurrentes por región (incluye nodos EKS) | l.85-87 |
| EC2 vCPU | Máx. 32 vCPU concurrentes | l.89-91 |
| EC2 aviso | 20 o más instancias: desactivación inmediata de la cuenta | l.93 |
| AMI | Solo us-east-1 o us-west-2, sin Marketplace | l.73-75 |
| EBS | Máx. 100 GB; gp2, gp3, sc1, standard | l.64-66, l.97 |
| Sesión | Al terminar, instancias quedan `stopped`; al iniciar se reinician | l.107-111 |
| ECR | LabRole solo lectura; usuario de consola con escritura | l.121-122 |
| RDS | MySQL y otros; clases nano a medium (burstable); gp2 hasta 100 GB; sin Enhanced Monitoring | l.260-268 |
| RDS sesión | Puede no detenerse al terminar sesión; tras 7 días detenida, AWS la inicia | l.272 |
| Lambda | Máx. 10 ejecuciones concurrentes; rol `LabRole` | l.221-224 |
| Secrets Manager | Puede asumir LabRole | l.435-436 |
| S3 | Puede asumir LabRole; sin bloqueo público mencionado | l.450-451 |
| CloudTrail | No se puede enviar logging a CloudWatch | l.26 |
| Route 53 | No se puede registrar dominio | l.277-278 |
| NAT/EIP, Multi-AZ RDS, Auto Mode, versiones EKS, runtimes Lambda, duración de sesión | No documentado | n/a |

Restricción del usuario (no está en lab.md): el Lab permite un solo NAT y un solo EIP.

## 2. Patrón de estado y CI/CD de evaluaciones previas

- IaC: Terraform con backend S3 y bloqueo DynamoDB.
- Bucket `<proyecto>-tfstate-<ACCOUNT_ID>`, tabla `<proyecto>-tfstate-lock` (`LockID`, S), clave por etapa.
- Bootstrap: `EA3/ARY1102-MDELRIO/EV3/script/bootstrap-tfstate.sh`. Lee bucket, tabla y región del bloque `backend "s3"`, valida el sufijo contra `sts get-caller-identity`, crea bucket (versionado, bloqueo público) y tabla PAY_PER_REQUEST si no existen. El bucket no puede ser recurso de Terraform porque la SCP del Lab deniega `s3:GetBucketObjectLockConfiguration`.
- Credenciales: secretos `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` con `aws-actions/configure-aws-credentials@v4`; `AWS_REGION: us-east-1` fija. Sin environment ni OIDC.
- Workflow de referencia `EA3/ARY1102-MDELRIO/.github/workflows/ep3-freshbox.yaml`:
  - `workflow_dispatch` con input `accion` (desplegar, actualizar-app, infraestructura, plan, eliminar, desbloquear, validar); validación en push/PR.
  - Jobs: validaciones sin credenciales → `infra` (concurrency sin cancelar, bootstrap, init, plan, apply/destroy) → `desbloquear` → `tag` (SHA corto) → `build` (matriz 4 servicios, push ECR) → `deploy` (outputs de Terraform, `aplicar-k8s.sh`, `publicar-frontend.sh`, `probar-flujo.sh`).
  - Destroy: retira ALB y pods antes de Terraform, vacía bucket del sitio, `terraform destroy`, borra log groups.
- EKS de referencia `EA3/.../EV3/infra/freshbox-ep3/eks.tf`: endpoint público con IAM, `API_AND_CONFIG_MAP`, creador como admin, Auto Mode solo para balanceo (l.33-47), managed node group en subredes App.

## 3. Conflictos con el contrato

1. Concurrencia reservada 5 × 3 = 15 supera el máximo de 10 del Lab. Además AWS exige dejar sin reservar al menos 10, así que cualquier reserva falla. Se elimina la concurrencia reservada y se usa `MaximumConcurrency=2` en el ESM de SQS.
2. Límite de 9 EC2: nodos EKS (2, máx. 4) cuentan. RDS no cuenta como EC2 en lab.md.
3. Tipos Graviton (t4g) no aparecen en lab.md; EA3 los usó. Se mantienen tamaños small/medium.
