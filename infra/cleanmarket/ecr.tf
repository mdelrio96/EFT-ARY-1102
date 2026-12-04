# ---------- ECR: 4 repositorios (microservicios del CRUD de productos) ----------

resource "aws_ecr_repository" "app" {
  for_each = toset(local.services)

  name                 = "${local.name}-${each.value}"
  image_tag_mutability = "IMMUTABLE" # cada imagen queda fijada al SHA del commit
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = { Name = "${local.name}-${each.value}", Layer = "app" }
}

resource "aws_ecr_lifecycle_policy" "app" {
  for_each   = aws_ecr_repository.app
  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Mantener las ultimas 10 imagenes"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
