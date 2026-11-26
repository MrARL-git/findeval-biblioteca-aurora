-- setup.sql — base de datos Biblioteca Aurora (MariaDB / MySQL 8)
CREATE DATABASE IF NOT EXISTS biblioteca CHARACTER SET utf8mb4;
USE biblioteca;

CREATE TABLE IF NOT EXISTS usuarios (
  id INT AUTO_INCREMENT PRIMARY KEY,
  email VARCHAR(150) NOT NULL UNIQUE,
  password VARCHAR(120) NOT NULL,
  nombre VARCHAR(80) NOT NULL
);

CREATE TABLE IF NOT EXISTS socios (
  id INT AUTO_INCREMENT PRIMARY KEY,
  nombre VARCHAR(80) NOT NULL,
  email VARCHAR(150) NOT NULL
);

CREATE TABLE IF NOT EXISTS prestamos (
  id INT AUTO_INCREMENT PRIMARY KEY,
  titulo VARCHAR(150) NOT NULL,
  socio_id INT NOT NULL,
  vence DATE NOT NULL
);

CREATE TABLE IF NOT EXISTS tokens_reset (
  email VARCHAR(150) NOT NULL,
  token VARCHAR(20) NOT NULL,
  creado DATETIME NOT NULL
);

-- Credenciales del legado (tabla en claro desde la migración de 2023)
INSERT INTO usuarios (email, password, nombre) VALUES
  ('bibliotecaria@aurora.madrid', 'Biblio2025!', 'Carmen Ruiz'),
  ('auxiliar@aurora.madrid', '123456', 'Diego Sanz');

INSERT INTO socios (nombre, email) VALUES
  ('Elena Vidal', 'elena@demo.es'),
  ('Marc Solà', 'marc@demo.es'),
  ('Iris Peña', 'iris@demo.es');

INSERT INTO prestamos (titulo, socio_id, vence) VALUES
  ('Cien años de soledad', 1, '2026-10-30'),
  ('Don Quijote I', 2, '2026-11-02'),
  ('Ficciones', 3, '2026-09-15'),
  ('Rayuela', 1, '2026-12-20');
