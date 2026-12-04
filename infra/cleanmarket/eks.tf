# ---------- Amazon EKS: plano de control administrado en las subredes App ----------

resource "aws_eks_cluster" "main" {
  name     = local.cluster_name
  version  = var.cluster_version
  role_arn = local.eks_cluster_role_arn

  # vpc-cni, kube-proxy y CoreDNS van abajo como add-ons administrados.
  bootstrap_self_managed_addons = false

  # API publica con autenticacion IAM (kubectl desde GitHub Actions) y privada
  # para los nodos, que la usan sin salir de la VPC ni depender del NAT.
  vpc_config {
    subnet_ids              = aws_subnet.app[*].id
    endpoint_private_access = true
    endpoint_public_access  = true
    public_access_cidrs     = var.eks_public_access_cidrs
  }

  # El rol voclabs que crea el cluster (el mismo en local y en la pipeline)
  # queda como administrador.
  access_config {
    authentication_mode                         = "API_AND_CONFIG_MAP"
    bootstrap_cluster_creator_admin_permissions = true
  }

  # EKS Auto Mode solo por su controlador de balanceo: el Ingress crea el ALB sin
  # instalar el AWS Load Balancer Controller, que pide un rol IRSA que el lab no
  # deja crear. AWS exige activar los tres bloques juntos; node_pools vacio =
  # Auto Mode no lanza nodos, el computo es el Managed Node Group.
  compute_config {
    enabled    = true
    node_pools = []
  }

  kubernetes_network_config {
    elastic_load_balancing {
      enabled = true
    }
  }

  storage_config {
    block_storage {
      enabled = true
    }
  }

  upgrade_policy {
    support_type = "STANDARD"
  }

  tags = { Name = local.cluster_name, Layer = "app" }

  lifecycle {
    precondition {
      condition     = length(data.aws_iam_roles.eks_cluster.arns) == 1 && length(data.aws_iam_roles.eks_nodes.arns) <= 1
      error_message = "Se esperaba exactamente un rol LabEksClusterRole (y como maximo un LabEksNodeRole) en la cuenta del lab."
    }
  }
}

# ---------- Add-ons de red: antes de los nodos ----------

resource "aws_eks_addon" "vpc_cni" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "vpc-cni"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}

resource "aws_eks_addon" "kube_proxy" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "kube-proxy"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}

# ---------- Nodos: Managed Node Group t3.medium en las 2 subredes App ----------
# El launch template agrega lo que el node group no expone: disco gp3 cifrado,
# IMDSv2 y SG-EKS junto al SG del cluster.

resource "aws_launch_template" "eks_nodes" {
  name                   = "${local.name}-lt-eks-nodes"
  update_default_version = true

  vpc_security_group_ids = [
    aws_eks_cluster.main.vpc_config[0].cluster_security_group_id,
    aws_security_group.eks.id,
  ]

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_type           = "gp3"
      volume_size           = var.node_disk_size
      encrypted             = true
      delete_on_termination = true
    }
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${local.name}-eks-node", Layer = "app" }
  }

  tag_specifications {
    resource_type = "volume"
    tags          = { Name = "${local.name}-ebs-eks-node", Layer = "app" }
  }

  tags = { Name = "${local.name}-lt-eks-nodes" }
}

resource "aws_eks_node_group" "main" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${local.name}-ng"
  node_role_arn   = local.eks_node_role_arn
  subnet_ids      = aws_subnet.app[*].id
  ami_type        = var.node_ami_type
  instance_types  = [var.node_instance_type]
  capacity_type   = "ON_DEMAND"

  launch_template {
    id      = aws_launch_template.eks_nodes.id
    version = aws_launch_template.eks_nodes.latest_version
  }

  # Auto Scaling Group de EC2 repartido entre 1a y 1b. Sin Cluster Autoscaler:
  # max_size es un tope, no escala solo.
  scaling_config {
    min_size     = var.node_min_size
    desired_size = var.node_desired_size
    max_size     = var.node_max_size
  }

  update_config {
    max_unavailable = 1
  }

  labels = { project = local.name, layer = "app" }

  tags = { Name = "${local.name}-ng", Layer = "app" }

  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]
  }

  depends_on = [
    aws_eks_addon.vpc_cni,
    aws_eks_addon.kube_proxy,
    aws_route_table_association.app, # salida por el NAT para descargar imagenes
  ]
}

# ---------- Add-ons que corren como pods: despues de los nodos ----------

resource "aws_eks_addon" "coredns" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "coredns"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  depends_on                  = [aws_eks_node_group.main]
}

# Fuente de metricas de CPU para el HPA (kubectl top).
resource "aws_eks_addon" "metrics_server" {
  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "metrics-server"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  depends_on                  = [aws_eks_node_group.main]
}

resource "aws_eks_addon" "cloudwatch_observability" {
  count = var.enable_container_insights ? 1 : 0

  cluster_name                = aws_eks_cluster.main.name
  addon_name                  = "amazon-cloudwatch-observability"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  depends_on                  = [aws_eks_node_group.main, aws_eks_addon.coredns]
}
