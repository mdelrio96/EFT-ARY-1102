# ---------- Security Groups encadenados por capa ----------
#   SG-ALB    : 80 desde 0.0.0.0/0 (API Gateway llega por Internet). Las reglas del
#               listener solo atienden requests con el header X-Origin-Verify.
#   SG-EKS    : 3001-3004 solo desde SG-ALB (target-type ip: el ALB va a la IP del pod)
#   SG-RDS    : 3306 solo desde SG-EKS y SG-LAMBDA; sin salida
#   SG-LAMBDA : sin entrada; sale solo a RDS 3306 y a DynamoDB 443
# SG-EKS va en el launch template de los nodos junto al SG del cluster, que cubre
# el trafico nodo <-> nodo y plano de control <-> nodo.

resource "aws_security_group" "alb" {
  name        = "${local.name}-sg-alb"
  description = "HTTP desde Internet hacia el ALB del Ingress"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "Internet a ALB 80 (API Gateway HTTP_PROXY)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "ALB a pods en subredes App"
    from_port   = 3001
    to_port     = 3004
    protocol    = "tcp"
    cidr_blocks = var.app_subnet_cidrs
  }

  tags = { Name = "${local.name}-sg-alb", Layer = "public" }
}

# Sin la etiqueta kubernetes.io/cluster/<cluster>: el controlador del ALB espera
# exactamente un SG etiquetado en la ENI del pod (el del cluster).
resource "aws_security_group" "eks" {
  name        = "${local.name}-sg-eks"
  description = "Nodos y pods EKS: solo el ALB llega a 3001-3004"
  vpc_id      = aws_vpc.main.id

  # Con la anotacion security-groups en el Ingress, Auto Mode no agrega reglas de
  # backend: sin esta regla los targets quedan unhealthy y el ALB responde 503.
  ingress {
    description     = "SG-ALB a pods 3001-3004 (trafico y health check /health)"
    from_port       = 3001
    to_port         = 3004
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    description = "Salida: ECR/STS por NAT, RDS 3306, DNS"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.name}-sg-eks", Layer = "app" }
}

# Sin reglas de salida: RDS responde por la misma conexion y la replicacion
# Multi-AZ la gestiona AWS fuera de este grupo.
resource "aws_security_group" "rds" {
  name        = "${local.name}-sg-rds"
  description = "Solo EKS y Lambda procesar-orden llegan a MySQL 3306"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "SG-EKS a MySQL 3306"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.eks.id]
  }

  ingress {
    description     = "SG-LAMBDA a MySQL 3306"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.lambda.id]
  }

  tags = { Name = "${local.name}-sg-rds", Layer = "data" }
}

# Reglas de salida separadas porque SG-RDS referencia a este grupo (en linea
# seria un ciclo). Terraform quita la salida "todo permitido" por defecto.
resource "aws_security_group" "lambda" {
  name        = "${local.name}-sg-lambda"
  description = "Lambda procesar-orden: sin entrada, sale a RDS y DynamoDB"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${local.name}-sg-lambda", Layer = "app" }
}

resource "aws_vpc_security_group_egress_rule" "lambda_rds" {
  security_group_id            = aws_security_group.lambda.id
  description                  = "SG-LAMBDA a MySQL 3306"
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
  referenced_security_group_id = aws_security_group.rds.id
}

data "aws_ec2_managed_prefix_list" "dynamodb" {
  name = "com.amazonaws.${var.aws_region}.dynamodb"
}

resource "aws_vpc_security_group_egress_rule" "lambda_dynamodb" {
  security_group_id = aws_security_group.lambda.id
  description       = "SG-LAMBDA a DynamoDB 443 (VPC Endpoint Gateway)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  prefix_list_id    = data.aws_ec2_managed_prefix_list.dynamodb.id
}
