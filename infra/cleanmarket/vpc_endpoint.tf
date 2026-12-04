# ---------- VPC Endpoint Gateway para DynamoDB ----------
# Ruta en la route table App hacia la lista de prefijos de DynamoDB: procesar-orden
# llega a la tabla por la red de AWS, sin NAT ni Internet. Sin costo.
# La politica limita el endpoint a la tabla y a las operaciones del codigo.

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.aws_region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.app.id]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "SoloTablaCarrito"
      Effect    = "Allow"
      Principal = "*"
      Action = [
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:UpdateItem",
        "dynamodb:DeleteItem",
        "dynamodb:Query",
      ]
      Resource = [aws_dynamodb_table.carrito.arn]
    }]
  })

  tags = { Name = "${local.name}-vpce-dynamodb", Layer = "app" }
}
