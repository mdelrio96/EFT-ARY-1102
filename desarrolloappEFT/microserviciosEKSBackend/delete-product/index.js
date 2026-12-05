const express = require('express');
const mysql = require('mysql2/promise');
const cors = require('cors');
const app = express();
app.use(cors());
app.use(express.json());
const PORT = process.env.PORT || 3004;

for (const v of ['DB_HOST', 'DB_USER', 'DB_PASS']) {
  if (!process.env[v]) { console.error(`[delete-product] Falta la variable ${v}`); process.exit(1); }
}
const pool = mysql.createPool({ host: process.env.DB_HOST, user: process.env.DB_USER, password: process.env.DB_PASS, database: process.env.DB_NAME || 'cleanmarket', port: Number(process.env.DB_PORT || 3306), connectionLimit: 5, waitForConnections: true,
  // TLS hacia RDS: caching_sha2_password exige canal cifrado. Sin verificar el certificado: el lab no trae el bundle de CA en la imagen.
  ssl: { rejectUnauthorized: false } });

app.delete('/api/products/:id', async (req, res) => {
  const { id } = req.params;
  if (!/^\d+$/.test(id)) return res.status(400).json({ error: 'id inválido' });
  try {
    const [result] = await pool.execute('DELETE FROM productos WHERE id = ?', [id]);
    if (result.affectedRows === 0) return res.status(404).json({ error: 'Producto no encontrado' });
    res.json({ message: 'Producto eliminado correctamente', id: Number(id) });
  } catch (error) { console.error(error); res.status(500).json({ error: 'Error al eliminar producto' }); }
});

app.get('/health', (req, res) => res.json({ status: 'OK', service: 'delete-product', port: PORT }));
app.listen(PORT, () => console.log(`[delete-product] Puerto ${PORT}`));

// 2026 - Disenador asignatura: Ignacio A. Pastenet M.
