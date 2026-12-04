# ---------- DynamoDB: carrito por sesion y estado de ordenes, con TTL ----------
# Clave userId + productId (String). Los items del carrito usan
# productId = "PRODUCT#<id>" y expiran a las 24 h; el estado de cada orden usa
# productId = "ORDER#<orderId>" y expira a los 30 dias (atributo expiresAt).

resource "aws_dynamodb_table" "carrito" {
  name         = "${local.name}-carrito"
  billing_mode = "PAY_PER_REQUEST"

  hash_key  = "userId"
  range_key = "productId"

  attribute {
    name = "userId"
    type = "S"
  }

  attribute {
    name = "productId"
    type = "S"
  }

  ttl {
    attribute_name = "expiresAt"
    enabled        = true
  }

  point_in_time_recovery {
    enabled = false # datos temporales; el registro definitivo de la orden vive en RDS
  }

  deletion_protection_enabled = false

  tags = { Name = "${local.name}-carrito", Layer = "serverless" }
}
