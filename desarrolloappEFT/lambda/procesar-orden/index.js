const mysql = require('mysql2/promise');
const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, UpdateCommand, DeleteCommand } = require('@aws-sdk/lib-dynamodb');
const db = DynamoDBDocumentClient.from(new DynamoDBClient({}));
const TableName = process.env.TABLE_NAME || 'carrito-cleanmarket';

for (const v of ['DB_HOST', 'DB_USER', 'DB_PASS']) {
  if (!process.env[v]) throw new Error('Falta la variable ' + v);
}

// Valida la forma del mensaje. Un mensaje mal formado nunca va a procesarse: se lanza
// el error para que, tras 3 intentos, quede en la DLQ y se pueda revisar.
function validarOrden(order) {
  if (!order || typeof order.orderId !== 'string' || !/^ORD-[\w-]{1,60}$/.test(order.orderId)) throw new Error('orderId inválido');
  if (typeof order.userId !== 'string' || !/^[\w-]{1,100}$/.test(order.userId)) throw new Error('userId inválido');
  if (!Array.isArray(order.items) || !order.items.length || order.items.length > 100) throw new Error('items inválidos');
  for (const i of order.items) {
    if (typeof i.productId !== 'string' || !/^PRODUCT#\d+$/.test(i.productId)) throw new Error('productId inválido');
    if (!Number.isInteger(i.cantidad) || i.cantidad < 1 || i.cantidad > 999) throw new Error('cantidad inválida');
  }
}

exports.handler = async event => {
  for (const record of event.Records) {
    const order = JSON.parse(record.body);
    validarOrden(order);
    let connection, total;
    try {
      connection = await mysql.createConnection({ host: process.env.DB_HOST, user: process.env.DB_USER, password: process.env.DB_PASS, database: process.env.DB_NAME || 'cleanmarket', port: Number(process.env.DB_PORT || 3306),
        // Sin FOUND_ROWS: en ON DUPLICATE KEY UPDATE sin cambios, affectedRows = 0 (duplicado) y 1 (fila nueva).
        flags: ['-FOUND_ROWS'],
        // TLS hacia RDS: caching_sha2_password exige canal cifrado (sin verificar el certificado en el lab).
        ssl: { rejectUnauthorized: false } });

      // El total se recalcula con los precios de RDS: el precio guardado en el carrito
      // lo envía el navegador y no se usa como monto definitivo.
      const ids = order.items.map(i => Number(i.productId.slice(8)));
      const [precios] = await connection.query('SELECT id, precio FROM productos WHERE id IN (?)', [ids]);
      const precioPorId = new Map(precios.map(p => [Number(p.id), Number(p.precio)]));
      const faltantes = ids.filter(id => !precioPorId.has(id));
      if (faltantes.length) throw new Error('Productos inexistentes en RDS: ' + faltantes.join(','));
      total = Math.round(order.items.reduce((s, i) => s + precioPorId.get(Number(i.productId.slice(8))) * i.cantidad, 0) * 100) / 100;
      if (Math.abs(total - Number(order.total)) >= 0.01) {
        console.warn(JSON.stringify({ orderId: order.orderId, aviso: 'total recalculado con precios de RDS', totalCarrito: order.total, totalRds: total }));
      }

      // UNIQUE(order_id) hace idempotente la reentrega de SQS: un mensaje repetido no
      // crea otra fila ni cambia la existente.
      const [r] = await connection.execute('INSERT INTO ordenes (order_id,user_id,total,estado,items,processed_at) VALUES (?,?,?,\'procesado\',?,NOW()) ON DUPLICATE KEY UPDATE order_id=order_id', [order.orderId, order.userId, total, JSON.stringify(order.items)]);
      // affectedRows: 1 = fila nueva, 0 = el order_id ya existía (reentrega).
      console.log(JSON.stringify({ orderId: order.orderId, messageId: record.messageId || null, rds: r.affectedRows === 1 ? 'insertada' : 'duplicada-ignorada' }));
    } finally { if (connection) await connection.end(); }

    for (const item of order.items) {
      try {
        await db.send(new DeleteCommand({ TableName, Key: { userId: order.userId, productId: item.productId }, ConditionExpression: '#v = :v', ExpressionAttributeNames: { '#v': 'version' }, ExpressionAttributeValues: { ':v': item.version } }));
      } catch (error) { if (error.name !== 'ConditionalCheckFailedException') throw error; }
    }

    // El estado "procesado" se publica solo después de RDS. La condición evita crear un
    // ítem ORDER# huérfano (sin TTL) si el original ya expiró o el mensaje no tiene su par.
    try {
      await db.send(new UpdateCommand({ TableName, Key: { userId: order.userId, productId: 'ORDER#' + order.orderId }, ConditionExpression: 'attribute_exists(productId)', UpdateExpression: 'SET estado = :s, processedAt = if_not_exists(processedAt, :t), #total = :total', ExpressionAttributeNames: { '#total': 'total' }, ExpressionAttributeValues: { ':s': 'procesado', ':t': new Date().toISOString(), ':total': total } }));
    } catch (error) {
      if (error.name !== 'ConditionalCheckFailedException') throw error;
      console.warn(JSON.stringify({ orderId: order.orderId, aviso: 'sin ítem ORDER# en DynamoDB; solo se registró en RDS' }));
    }
    console.log(JSON.stringify({ orderId: order.orderId, messageId: record.messageId || null, estado: 'procesado' }));
  }
  // El retorno confirma el lote a SQS; el navegador consulta el estado con GET /api/orders/{orderId}.
  return { processed: event.Records.length };
};
