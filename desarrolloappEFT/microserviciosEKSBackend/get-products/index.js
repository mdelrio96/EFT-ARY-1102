const express = require('express');
const mysql = require('mysql2/promise');
const cors = require('cors');
const app = express();
app.use(cors());
app.use(express.json());
const PORT = process.env.PORT || 3001;

// Sin valores por defecto para las credenciales: si falta una variable, el pod no arranca.
for (const v of ['DB_HOST', 'DB_USER', 'DB_PASS']) {
  if (!process.env[v]) { console.error(`[get-products] Falta la variable ${v}`); process.exit(1); }
}
const pool = mysql.createPool({ host: process.env.DB_HOST, user: process.env.DB_USER, password: process.env.DB_PASS, database: process.env.DB_NAME || 'cleanmarket', port: Number(process.env.DB_PORT || 3306), connectionLimit: 5, waitForConnections: true,
  // TLS hacia RDS: caching_sha2_password exige canal cifrado. Sin verificar el certificado: el lab no trae el bundle de CA en la imagen.
  ssl: { rejectUnauthorized: false } });

app.get('/api/products', async (req, res) => {
  try {
    const [rows] = await pool.execute('SELECT * FROM productos ORDER BY id DESC');
    res.json(rows);
  } catch (error) { console.error(error); res.status(500).json({ error: 'Error al consultar productos' }); }
});

app.get('/api/products/:id', async (req, res) => {
  if (!/^\d+$/.test(req.params.id)) return res.status(400).json({ error: 'id inválido' });
  try {
    const [rows] = await pool.execute('SELECT * FROM productos WHERE id = ?', [req.params.id]);
    if (rows.length === 0) return res.status(404).json({ error: 'Producto no encontrado' });
    res.json(rows[0]);
  } catch (error) { console.error(error); res.status(500).json({ error: 'Error al consultar producto' }); }
});

app.get('/health', (req, res) => res.json({ status: 'OK', service: 'get-products', port: PORT }));
app.listen(PORT, () => console.log(`[get-products] Puerto ${PORT}`));

// 2026 - Disenador asignatura: Ignacio A. Pastenet M.
