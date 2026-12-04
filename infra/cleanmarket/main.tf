# ============================================
# CleanMarket Fintech SpA - Infraestructura EFT (ARY1102 Arquitectura Cloud)
# Arquitectura hibrida: CRUD de productos en EKS + carrito y ordenes serverless.
#
#   main.tf          backend, proveedores, roles del lab, nombres
#   network.tf       VPC /22, 6 subredes /25, IGW, NAT unico, route tables
#   security.tf      SG-ALB -> SG-EKS -> SG-RDS, SG-LAMBDA
#   ecr.tf           4 repositorios de imagenes backend
#   eks.tf           cluster (Auto Mode solo para el ALB), node group, add-ons
#   rds.tf           RDS MySQL Multi-AZ cifrada + claves de admin y de aplicacion
#   dynamodb.tf      tabla del carrito y de estado de ordenes (TTL)
#   sqs.tf           cola de ordenes + DLQ (maxReceiveCount 3) + alarma
#   lambda.tf        procesar-carrito (Cart), crear-orden (Create-Order),
#                    procesar-orden (Process-Order) con LabRole
#   apigateway.tf    API REST, stage prod, 10 operaciones + CORS
#   vpc_endpoint.tf  VPC Endpoint Gateway de DynamoDB en la capa App
#
# El bucket del sitio (S3 Static Website) lo crean script/publicar-frontend.sh y
# script/bajar-frontend.sh: la SCP del Learner Lab deniega
# s3:GetBucketObjectLockConfiguration, que el proveedor consulta al leer buckets.
# ============================================

terraform {
  required_version = ">= 1.10.0" # use_lockfile del backend S3

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0" # compute_config / storage_config de EKS Auto Mode
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }

  # Backend parcial: el bucket depende del ID de la cuenta del lab, que cambia
  # entre cuentas. script/bootstrap-tfstate.sh lo crea y el workflow lo pasa con
  #   terraform init -backend-config="bucket=cleanmarket-tfstate-<ACCOUNT_ID>"
  # El candado del estado es un archivo .tflock en el mismo bucket (use_lockfile).
  backend "s3" {
    key          = "cleanmarket/eft/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "CleanMarket"
      Env       = "EFT"
      ManagedBy = "terraform"
    }
  }
}

data "aws_caller_identity" "current" {}

# AWS Academy no permite crear roles IAM. El lab trae uno para el plano de
# control de EKS y otro para los nodos; sus nombres llevan prefijo y sufijo
# aleatorios por cuenta, asi que se buscan por la parte fija.
data "aws_iam_roles" "eks_cluster" {
  name_regex = "LabEksClusterRole"
}

data "aws_iam_roles" "eks_nodes" {
  name_regex = "LabEksNodeRole"
}

data "aws_iam_role" "lab" {
  name = "LabRole"
}

locals {
  name         = var.project_name
  cluster_name = "${var.project_name}-cluster"
  registry     = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
  az_suffix    = ["1a", "1b"]

  eks_cluster_role_arn = one(data.aws_iam_roles.eks_cluster.arns)
  # lab.md nombra LabEksClusterRole "for Cluster and Node": si la cuenta no trae
  # LabEksNodeRole, los nodos usan el mismo rol del cluster.
  eks_node_role_arn = coalesce(one(data.aws_iam_roles.eks_nodes.arns), local.eks_cluster_role_arn)

  services = [
    "get-products",
    "create-product",
    "update-product",
    "delete-product",
  ]
}
