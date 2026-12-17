USE biblioteca;
-- setup.sql — base de datos Biblioteca Aurora (MariaDB/MySQL 8)
-- Versión del fork: contraseñas del personal a HASH (hallazgo audit H-login).
-- Los valores en claro originales eran Biblio2025! y 123456.
CREATE DATABASE IF NOT EXISTS biblioteca CHARACTER SET utf8mb4;
USE biblioteca;

CREATE TABLE IF NOT EXISTS usuarios (
  id INT AUTO_INCREMENT PRIMARY KEY,
  email VARCHAR(150) NOT NULL UNIQUE,
  password VARCHAR(255) NOT NULL,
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
  token VARCHAR(64) NOT NULL,
  creado DATETIME NOT NULL
);

-- Semillas con hash werkzeug (generados en el propio despliegue)
INSERT INTO usuarios (email, password, nombre) VALUES
  ('bibliotecaria@aurora.madrid', 'scrypt:32768:8:1$5XxXeC2RaQpktboY$dad7befcf4f58c07b93d9880b9c5603b2045185cf3ce9c349d0ab210cd4f7453e6c2a4082b21e442d165df603fef2aa044fc89304faca1c3bc0d7056c024ee8c', 'Carmen Ruiz'),
  ('auxiliar@aurora.madrid', 'scrypt:32768:8:1$t0pZww7isHJXVORv$aa03a422836b59bb4dfff415ecdc69105d0eff23aa2744612ffc754f7642d976db320bb56e80c42723b4419daed71f7755a7f4dfad2942a9ae27eed738d6c6c5', 'Diego Sanz');

INSERT INTO socios (nombre, email) VALUES
  ('Elena Vidal', 'elena@demo.es'),
  ('Marc Solà', 'marc@demo.es'),
  ('Iris Peña', 'iris@demo.es');

INSERT INTO prestamos (titulo, socio_id, vence) VALUES
  ('Cien años de soledad', 1, '2026-10-30'),
  ('Don Quijote I', 2, '2026-11-02'),
  ('Ficciones', 3, '2026-09-15'),
  ('Rayuela', 1, '2026-12-20');

CREATE USER IF NOT EXISTS 'aurora'@'%' IDENTIFIED BY 'AuroraLab2026!';
GRANT SELECT,INSERT,UPDATE,DELETE ON biblioteca.* TO 'aurora'@'%';
FLUSH PRIVILEGES;
