const express = require('express');
const mysql = require('mysql2/promise');
const cors = require('cors');
const app = express();
app.use(cors());
app.use(express.json());
const PORT = process.env.PORT || 3003;

for (const v of ['DB_HOST', 'DB_USER', 'DB_PASS']) {
  if (!process.env[v]) { console.error(`[update-product] Falta la variable ${v}`); process.exit(1); }
}
const pool = mysql.createPool({ host: process.env.DB_HOST, user: process.env.DB_USER, password: process.env.DB_PASS, database: process.env.DB_NAME || 'cleanmarket', port: Number(process.env.DB_PORT || 3306), connectionLimit: 5, waitForConnections: true,
  // TLS hacia RDS: caching_sha2_password exige canal cifrado. Sin verificar el certificado: el lab no trae el bundle de CA en la imagen.
  ssl: { rejectUnauthorized: false } });

function validar({ nombre, descripcion, precio, stock, categoria }) {
  if (typeof nombre !== 'string' || !nombre.trim() || nombre.length > 255) return 'nombre es obligatorio (máx. 255 caracteres)';
  if (typeof precio !== 'number' || !Number.isFinite(precio) || precio <= 0 || precio > 99999999) return 'precio debe ser un número mayor a 0';
  if (!Number.isInteger(stock) || stock < 0) return 'stock debe ser un entero mayor o igual a 0';
  if (descripcion != null && typeof descripcion !== 'string') return 'descripcion debe ser texto';
  if (categoria != null && (typeof categoria !== 'string' || categoria.length > 100)) return 'categoria debe ser texto (máx. 100 caracteres)';
  return null;
}

app.put('/api/products/:id', async (req, res) => {
  const { id } = req.params;
  if (!/^\d+$/.test(id)) return res.status(400).json({ error: 'id inválido' });
  const body = req.body || {};
  const error = validar(body);
  if (error) return res.status(400).json({ error });
  try {
    const { nombre, descripcion, precio, stock, categoria } = body;
    // Un solo UPDATE: affectedRows = 0 significa que el producto no existe (sin SELECT previo).
    const [result] = await pool.execute('UPDATE productos SET nombre = ?, descripcion = ?, precio = ?, stock = ?, categoria = ? WHERE id = ?', [nombre.trim(), descripcion || null, precio, stock, categoria || null, id]);
    if (result.affectedRows === 0) return res.status(404).json({ error: 'Producto no encontrado' });
    const [updated] = await pool.execute('SELECT * FROM productos WHERE id = ?', [id]);
    res.json(updated[0]);
  } catch (err) { console.error(err); res.status(500).json({ error: 'Error al modificar producto' }); }
});

app.get('/health', (req, res) => res.json({ status: 'OK', service: 'update-product', port: PORT }));
app.listen(PORT, () => console.log(`[update-product] Puerto ${PORT}`));

// 2026 - Disenador asignatura: Ignacio A. Pastenet M.
