# ---------- API Gateway REST: fachada unica de la app ----------
# cleanmarket-api, stage prod, 10 operaciones:
#   /api/products            GET, POST     -> ALB de EKS (HTTP_PROXY)
#   /api/products/{id}       GET, PUT, DELETE -> ALB de EKS (HTTP_PROXY)
#   /api/cart                GET, POST     -> procesar-carrito (AWS_PROXY)
#   /api/cart/{productId}    DELETE        -> procesar-carrito (AWS_PROXY)
#   /api/orders              POST          -> crear-orden (AWS_PROXY)
#   /api/orders/{orderId}    GET           -> crear-orden (AWS_PROXY)
# mas OPTIONS (CORS) en cada recurso: el sitio se sirve desde S3 (otro origen).
#
# El ALB lo crea el Ingress de EKS, asi que su DNS no se conoce en el apply: las
# integraciones lo leen de la variable de stage albHost, que el workflow
# actualiza despues de crear el Ingress.
#
# Integracion con el ALB por HTTP 80 sobre Internet (sin dominio ni ACM en el
# lab). Para que el ALB no sea un atajo que evite API Gateway, cada integracion
# agrega el header X-Origin-Verify con un valor secreto, y las reglas del
# Ingress solo enrutan requests que lo traen; el resto recibe el 404 por
# defecto del listener.

resource "random_password" "origin_verify" {
  length  = 40
  special = false
}

resource "aws_api_gateway_rest_api" "main" {
  name        = "${local.name}-api"
  description = "CleanMarket EFT: productos por el ALB de EKS, carrito y ordenes por Lambda"

  endpoint_configuration {
    types = ["REGIONAL"]
  }

  tags = { Name = "${local.name}-api", Layer = "api" }
}

# ---------- Recursos (rutas) ----------

resource "aws_api_gateway_resource" "api" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_rest_api.main.root_resource_id
  path_part   = "api"
}

resource "aws_api_gateway_resource" "products" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_resource.api.id
  path_part   = "products"
}

resource "aws_api_gateway_resource" "product_id" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_resource.products.id
  path_part   = "{id}"
}

resource "aws_api_gateway_resource" "cart" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_resource.api.id
  path_part   = "cart"
}

resource "aws_api_gateway_resource" "cart_product" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_resource.cart.id
  path_part   = "{productId}"
}

resource "aws_api_gateway_resource" "orders" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_resource.api.id
  path_part   = "orders"
}

resource "aws_api_gateway_resource" "order_id" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_resource.orders.id
  path_part   = "{orderId}"
}

locals {
  api_recursos = {
    products     = { id = aws_api_gateway_resource.products.id, path = "/api/products", metodos = "GET,POST,OPTIONS" }
    product_id   = { id = aws_api_gateway_resource.product_id.id, path = "/api/products/{id}", metodos = "GET,PUT,DELETE,OPTIONS" }
    cart         = { id = aws_api_gateway_resource.cart.id, path = "/api/cart", metodos = "GET,POST,OPTIONS" }
    cart_product = { id = aws_api_gateway_resource.cart_product.id, path = "/api/cart/{productId}", metodos = "DELETE,OPTIONS" }
    orders       = { id = aws_api_gateway_resource.orders.id, path = "/api/orders", metodos = "POST,OPTIONS" }
    order_id     = { id = aws_api_gateway_resource.order_id.id, path = "/api/orders/{orderId}", metodos = "GET,OPTIONS" }
  }

  # destino = "alb" o la clave de la funcion en local.lambdas.
  api_rutas = {
    "GET /api/products"            = { recurso = "products", metodo = "GET", destino = "alb" }
    "POST /api/products"           = { recurso = "products", metodo = "POST", destino = "alb" }
    "GET /api/products/{id}"       = { recurso = "product_id", metodo = "GET", destino = "alb" }
    "PUT /api/products/{id}"       = { recurso = "product_id", metodo = "PUT", destino = "alb" }
    "DELETE /api/products/{id}"    = { recurso = "product_id", metodo = "DELETE", destino = "alb" }
    "GET /api/cart"                = { recurso = "cart", metodo = "GET", destino = "procesar-carrito" }
    "POST /api/cart"               = { recurso = "cart", metodo = "POST", destino = "procesar-carrito" }
    "DELETE /api/cart/{productId}" = { recurso = "cart_product", metodo = "DELETE", destino = "procesar-carrito" }
    "POST /api/orders"             = { recurso = "orders", metodo = "POST", destino = "crear-orden" }
    "GET /api/orders/{orderId}"    = { recurso = "order_id", metodo = "GET", destino = "crear-orden" }
  }

  api_lambdas        = toset([for r in values(local.api_rutas) : r.destino if r.destino != "alb"])
  lambda_invoke_arns = { for k, f in aws_lambda_function.app : k => f.invoke_arn }

  # Header secreto que solo API Gateway conoce (valor literal entre comillas simples).
  origin_header = { "integration.request.header.X-Origin-Verify" = "'${random_password.origin_verify.result}'" }
  id_param      = { "integration.request.path.id" = "method.request.path.id" }
}

# ---------- Metodos e integraciones ----------

resource "aws_api_gateway_method" "ruta" {
  for_each = local.api_rutas

  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = local.api_recursos[each.value.recurso].id
  http_method   = each.value.metodo
  authorization = "NONE"

  # {id} se declara para copiarlo en la URL del ALB; las Lambdas reciben sus
  # parametros de ruta solas (integracion proxy).
  request_parameters = each.value.recurso == "product_id" ? { "method.request.path.id" = true } : {}
}

resource "aws_api_gateway_integration" "ruta" {
  for_each = local.api_rutas

  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_method.ruta[each.key].resource_id
  http_method = aws_api_gateway_method.ruta[each.key].http_method

  type                    = each.value.destino == "alb" ? "HTTP_PROXY" : "AWS_PROXY"
  integration_http_method = each.value.destino == "alb" ? each.value.metodo : "POST"
  uri = (each.value.destino == "alb"
    ? "http://$${stageVariables.albHost}${local.api_recursos[each.value.recurso].path}"
  : lookup(local.lambda_invoke_arns, each.value.destino, ""))

  timeout_milliseconds = 29000

  request_parameters = (each.value.destino != "alb" ? {}
    : each.value.recurso == "product_id" ? merge(local.origin_header, local.id_param)
  : local.origin_header)
}

resource "aws_lambda_permission" "apigw" {
  for_each = local.api_lambdas

  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.app[each.key].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.main.execution_arn}/*/*"
}

# ---------- CORS ----------

resource "aws_api_gateway_method" "options" {
  for_each = local.api_recursos

  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = each.value.id
  http_method   = "OPTIONS"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "options" {
  for_each = local.api_recursos

  rest_api_id       = aws_api_gateway_rest_api.main.id
  resource_id       = aws_api_gateway_method.options[each.key].resource_id
  http_method       = aws_api_gateway_method.options[each.key].http_method
  type              = "MOCK"
  request_templates = { "application/json" = jsonencode({ statusCode = 200 }) }
}

resource "aws_api_gateway_method_response" "options" {
  for_each = local.api_recursos

  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_method.options[each.key].resource_id
  http_method = aws_api_gateway_method.options[each.key].http_method
  status_code = "200"

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = true
    "method.response.header.Access-Control-Allow-Methods" = true
    "method.response.header.Access-Control-Allow-Origin"  = true
  }
}

resource "aws_api_gateway_integration_response" "options" {
  for_each = local.api_recursos

  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_method.options[each.key].resource_id
  http_method = aws_api_gateway_method.options[each.key].http_method
  status_code = aws_api_gateway_method_response.options[each.key].status_code

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = "'Content-Type'"
    "method.response.header.Access-Control-Allow-Methods" = "'${each.value.metodos}'"
    "method.response.header.Access-Control-Allow-Origin"  = "'*'"
  }

  depends_on = [aws_api_gateway_integration.options]
}

resource "aws_api_gateway_gateway_response" "cors" {
  for_each = toset(["DEFAULT_4XX", "DEFAULT_5XX"])

  rest_api_id   = aws_api_gateway_rest_api.main.id
  response_type = each.value

  response_parameters = {
    "gatewayresponse.header.Access-Control-Allow-Origin"  = "'*'"
    "gatewayresponse.header.Access-Control-Allow-Headers" = "'Content-Type'"
  }
}

# ---------- Despliegue y stage prod ----------

resource "aws_api_gateway_deployment" "main" {
  rest_api_id = aws_api_gateway_rest_api.main.id

  triggers = {
    redeployment = sha1(jsonencode([
      local.api_rutas,
      [for k, i in aws_api_gateway_integration.ruta : [i.uri, i.request_parameters]],
      values(aws_api_gateway_method.ruta)[*].id,
      values(aws_api_gateway_integration.options)[*].id,
      values(aws_api_gateway_integration_response.options)[*].id,
      values(aws_api_gateway_gateway_response.cors)[*].id,
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [
    aws_api_gateway_integration.ruta,
    aws_api_gateway_integration_response.options,
  ]
}

resource "aws_api_gateway_stage" "prod" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  deployment_id = aws_api_gateway_deployment.main.id
  stage_name    = "prod"

  variables = {
    albHost = var.alb_dns_name
  }

  tags = { Name = "${local.name}-api-prod", Layer = "api" }

  # albHost lo actualiza el workflow cuando el Ingress ya creo el ALB.
  lifecycle {
    ignore_changes = [variables]
  }
}

# Limite de tasa del stage: protege al ALB y a las Lambdas (10 ejecuciones
# concurrentes en el lab) de rafagas.
resource "aws_api_gateway_method_settings" "prod" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  stage_name  = aws_api_gateway_stage.prod.stage_name
  method_path = "*/*"

  settings {
    throttling_rate_limit  = 1000 # sobre la carga de la prueba HPA (48 hilos), para no medir 429 de API Gateway
    throttling_burst_limit = 2000
    metrics_enabled        = true
  }
}
