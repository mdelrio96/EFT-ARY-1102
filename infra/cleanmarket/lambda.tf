# ---------- AWS Lambda: procesar-carrito (Cart), crear-orden (Create-Order), procesar-orden (Process-Order) ----------
# Código en desarrolloappEFT/lambda. El runtime nodejs22.x trae el AWS SDK v3;
# procesar-orden necesita ademas mysql2: el workflow corre "npm install --omit=dev"
# en su carpeta antes del plan (si falta, la precondición detiene el plan).
#
# Rol: AWS Academy no permite crear roles IAM, asi que las tres funciones asumen
# LabRole. La política minima que tendría cada una en producción se documenta en
# el informe.
#
# Concurrencia: el lab permite 10 ejecuciones simultaneas en la cuenta y AWS
# exige dejar al menos 10 sin reservar, por lo que no se usa concurrencia
# reservada. El consumidor de la cola se limita con maximum_concurrency = 2 en el
# trigger SQS y el resto queda para las funciones que responden al usuario.

locals {
  lambda_src = "${path.module}/../../desarrolloappEFT/lambda"

  lambdas = {
    "procesar-carrito" = {
      descripcion = "Cart: agrega, consulta y quita productos del carrito de una sesion (userId)"
      timeout     = 10
      en_vpc      = false
    }
    "crear-orden" = {
      descripcion = "Create-Order: registra la orden pendiente en DynamoDB y la publica en SQS; consulta su estado"
      timeout     = 10
      en_vpc      = false
    }
    "procesar-orden" = {
      descripcion = "Process-Order: consume SQS, registra la orden en RDS (idempotente) y la marca procesada"
      timeout     = var.process_order_timeout
      en_vpc      = true
    }
  }

  # Aparte de local.lambdas porque DB_PASS es sensible y un for_each no puede
  # recorrer valores sensibles.
  lambda_env = {
    "procesar-carrito" = {
      TABLE_NAME = aws_dynamodb_table.carrito.name
    }
    "crear-orden" = {
      TABLE_NAME = aws_dynamodb_table.carrito.name
      QUEUE_URL  = aws_sqs_queue.ordenes.url
    }
    "procesar-orden" = {
      TABLE_NAME = aws_dynamodb_table.carrito.name
      DB_HOST    = aws_db_instance.main.address
      DB_PORT    = tostring(aws_db_instance.main.port)
      DB_NAME    = aws_db_instance.main.db_name
      DB_USER    = var.db_app_user
      DB_PASS    = random_password.db_app.result
    }
  }
}

data "archive_file" "lambda" {
  for_each = local.lambdas

  type        = "zip"
  source_dir  = "${local.lambda_src}/${each.key}"
  output_path = "${path.module}/.build/${each.key}.zip"
  excludes    = ["package-lock.json"]
}

resource "aws_cloudwatch_log_group" "lambda" {
  for_each = local.lambdas

  name              = "/aws/lambda/${local.name}-${each.key}"
  retention_in_days = 14

  tags = { Name = "${local.name}-${each.key}", Layer = "serverless" }
}

resource "aws_lambda_function" "app" {
  for_each = local.lambdas

  function_name = "${local.name}-${each.key}"
  description   = each.value.descripcion
  role          = data.aws_iam_role.lab.arn
  runtime       = "nodejs22.x"
  handler       = "index.handler"
  architectures = ["x86_64"]
  memory_size   = 256
  timeout       = each.value.timeout

  filename         = data.archive_file.lambda[each.key].output_path
  source_code_hash = data.archive_file.lambda[each.key].output_base64sha256

  environment {
    variables = local.lambda_env[each.key]
  }

  # Solo procesar-orden entra a la VPC (necesita RDS): una ENI en cada subred App.
  dynamic "vpc_config" {
    for_each = each.value.en_vpc ? [1] : []
    content {
      subnet_ids         = aws_subnet.app[*].id
      security_group_ids = [aws_security_group.lambda.id]
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda]

  lifecycle {
    precondition {
      condition     = each.key != "procesar-orden" || fileexists("${local.lambda_src}/procesar-orden/node_modules/mysql2/package.json")
      error_message = "Falta mysql2 en desarrolloappEFT/lambda/procesar-orden: ejecuta npm install --omit=dev en esa carpeta antes del plan."
    }
  }

  tags = { Name = "${local.name}-${each.key}", Layer = "serverless" }
}

# Trigger SQS -> procesar-orden. batch_size 1: cada mensaje se confirma o se
# reintenta por separado. Un error devuelve el mensaje a la cola al vencer la
# visibilidad; al tercer intento fallido pasa a la DLQ.
resource "aws_lambda_event_source_mapping" "ordenes" {
  event_source_arn = aws_sqs_queue.ordenes.arn
  function_name    = aws_lambda_function.app["procesar-orden"].arn
  batch_size       = 1
  enabled          = true

  scaling_config {
    maximum_concurrency = 2
  }
}
