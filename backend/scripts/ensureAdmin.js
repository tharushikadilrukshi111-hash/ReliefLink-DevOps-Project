import mysql from 'mysql2/promise';
import { hashPassword } from '../src/utils/password.js';

let connection;

async function initializeAdmin() {
  const password = process.env.ADMIN_PASSWORD;

  if (!password || password.length < 16) {
    throw new Error(
      'ADMIN_PASSWORD must contain at least 16 characters'
    );
  }

  connection = await mysql.createConnection({
    host: process.env.DB_HOST,
    port: Number(process.env.DB_PORT || 3306),
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
    database: process.env.DB_NAME
  });

  const [users] = await connection.execute(
    'SELECT id FROM users WHERE username = ? LIMIT 1',
    ['admin']
  );

  if (users.length > 0) {
    console.log(
      'PASS: Administrator already exists; existing account preserved'
    );
    return;
  }

  const { salt, hash } = hashPassword(password);

  await connection.execute(
    `INSERT INTO users
     (
       username,
       password_salt,
       password_hash,
       full_name,
       role,
       is_active
     )
     VALUES (?, ?, ?, ?, ?, ?)`,
    [
      'admin',
      salt,
      hash,
      'CrisisBridge Administrator',
      'admin',
      1
    ]
  );

  console.log('PASS: Administrator account initialized');
}

try {
  await initializeAdmin();
} catch (error) {
  console.error('Database initialization failed:', error.message);
  process.exitCode = 1;
} finally {
  if (connection) {
    await connection.end();
  }
}
