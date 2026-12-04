# ---------- SQS: cola de ordenes + DLQ ----------
# Desacopla crear-orden (publica) de procesar-orden (consume y registra en RDS).
# Un mensaje que falla 3 veces pasa a la DLQ.

resource "aws_sqs_queue" "ordenes_dlq" {
  name                      = "${local.name}-ordenes-dlq"
  message_retention_seconds = 1209600 # 14 dias para revisar y reprocesar
  sqs_managed_sse_enabled   = true

  tags = { Name = "${local.name}-ordenes-dlq", Layer = "serverless" }
}

resource "aws_sqs_queue" "ordenes" {
  name = "${local.name}-ordenes"

  # 6 veces el timeout de procesar-orden (recomendacion de AWS para colas con
  # trigger Lambda): un mensaje en proceso no reaparece antes de que termine.
  visibility_timeout_seconds = var.process_order_timeout * 6
  message_retention_seconds  = 345600 # 4 dias
  sqs_managed_sse_enabled    = true

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.ordenes_dlq.arn
    maxReceiveCount     = 3
  })

  tags = { Name = "${local.name}-ordenes", Layer = "serverless" }
}

resource "aws_sqs_queue_redrive_allow_policy" "ordenes_dlq" {
  queue_url = aws_sqs_queue.ordenes_dlq.id

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.ordenes.arn]
  })
}

# Una orden en la DLQ queda "pendiente" para el cliente: esta alarma la hace
# visible en CloudWatch apenas llega el primer mensaje.
resource "aws_cloudwatch_metric_alarm" "dlq" {
  alarm_name          = "${local.name}-ordenes-dlq-con-mensajes"
  alarm_description   = "Hay ordenes que fallaron 3 veces en procesar-orden"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = aws_sqs_queue.ordenes_dlq.name }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  tags = { Name = "${local.name}-alarma-dlq", Layer = "serverless" }
}
