# ============================================
# CleanMarket - Variables (EFT)
# Valores por defecto alineados con docs/00-contrato-arquitectura.md y con las
# restricciones de lab.md (EC2/EKS nano a large, max. 9 instancias, RDS nano a
# medium con gp2, Lambda con 10 ejecuciones concurrentes en la cuenta).
# ============================================

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "project_name" {
  description = "Prefijo de nombres y etiquetas."
  type        = string
  default     = "cleanmarket"
}

variable "availability_zones" {
  type    = list(string)
  default = ["us-east-1a", "us-east-1b"]
}

# ---- Red: VPC /22 con 6 subredes /25 (queda libre 10.36.3.0/24) ----

variable "vpc_cidr" {
  type    = string
  default = "10.36.0.0/22"
}

variable "public_subnet_cidrs" {
  type    = list(string)
  default = ["10.36.0.0/25", "10.36.0.128/25"]
}

variable "app_subnet_cidrs" {
  type    = list(string)
  default = ["10.36.1.0/25", "10.36.1.128/25"]
}

variable "data_subnet_cidrs" {
  type    = list(string)
  default = ["10.36.2.0/25", "10.36.2.128/25"]
}

# ---- EKS ----

variable "cluster_version" {
  description = "Version de Kubernetes en soporte estandar (verificar en la consola del lab)."
  type        = string
  default     = "1.34"
}

variable "eks_public_access_cidrs" {
  description = "CIDR que llegan a la API publica de EKS (ademas exige IAM). Los runners de GitHub no tienen IP fija."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "node_instance_type" {
  description = "Tipo de los nodos (lab.md: tamanos nano a large)."
  type        = string
  default     = "t3.medium"
}

variable "node_ami_type" {
  type    = string
  default = "AL2023_x86_64_STANDARD"
}

variable "node_min_size" {
  type    = number
  default = 2
}

# Sin Cluster Autoscaler en el lab: el node group no agrega nodos por si solo.
# Llegar a 3 o 4 es un cambio manual del deseado.
variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_max_size" {
  description = "Tope manual. Con RDS fuera del conteo, 4 nodos dejan margen bajo el limite de 9 instancias del lab."
  type        = number
  default     = 4

  validation {
    condition     = var.node_max_size <= 6
    error_message = "lab.md limita a 9 instancias EC2 concurrentes; no se permiten mas de 6 nodos."
  }
}

variable "node_disk_size" {
  description = "GB del volumen raiz (gp3 cifrado) de cada nodo."
  type        = number
  default     = 20
}

variable "enable_container_insights" {
  description = "Add-on amazon-cloudwatch-observability. Desactivado: en el lab falla por permisos (excepcion documentada)."
  type        = bool
  default     = false
}

# ---- Base de datos ----

variable "db_instance_class" {
  description = "lab.md: clases nano a medium (burstable)."
  type        = string
  default     = "db.t3.micro"
}

variable "db_engine_version" {
  description = "MySQL 8.4 LTS: el soporte estandar de 8.0 en RDS termino y pasaria a Extended Support (con costo)."
  type        = string
  default     = "8.4"
}

variable "db_multi_az" {
  description = "Standby sincronico en la otra AZ. Si el lab lo rechaza, false (excepcion documentada en el informe)."
  type        = bool
  default     = true
}

variable "db_name" {
  type    = string
  default = "cleanmarket"
}

variable "db_admin_user" {
  description = "Usuario maestro de RDS: solo lo usa el Job de esquema."
  type        = string
  default     = "cmadmin"
}

variable "db_app_user" {
  description = "Usuario de aplicacion con permisos DML sobre cleanmarket.* (EKS y Lambda)."
  type        = string
  default     = "cleanmarket_app"
}

variable "db_backup_retention_days" {
  type    = number
  default = 7
}

# ---- Lambda / SQS ----

variable "process_order_timeout" {
  description = "Timeout de procesar-orden. La visibilidad de la cola es 6 veces este valor."
  type        = number
  default     = 60
}

# ---- API Gateway ----

variable "alb_dns_name" {
  description = "Valor inicial de la variable de stage albHost. El ALB nace con el Ingress y el workflow la actualiza."
  type        = string
  default     = "alb-pendiente"
}
