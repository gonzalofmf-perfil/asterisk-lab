CREATE DATABASE IF NOT EXISTS asterisk;
USE asterisk;
CREATE TABLE IF NOT EXISTS cdr (
 id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
 accountcode VARCHAR(80) DEFAULT '', src VARCHAR(80) DEFAULT '',
 dst VARCHAR(80) DEFAULT '', dcontext VARCHAR(80) DEFAULT '',
 clid VARCHAR(80) DEFAULT '', channel VARCHAR(80) DEFAULT '',
 dstchannel VARCHAR(80) DEFAULT '', lastapp VARCHAR(80) DEFAULT '',
 lastdata VARCHAR(80) DEFAULT '', start DATETIME, answer DATETIME, end DATETIME,
 duration INT DEFAULT 0, billsec INT DEFAULT 0, disposition VARCHAR(45) DEFAULT '',
 amaflags VARCHAR(45) DEFAULT '', userfield VARCHAR(256) DEFAULT '',
 uniqueid VARCHAR(150) DEFAULT '', linkedid VARCHAR(150) DEFAULT '',
 peeraccount VARCHAR(80) DEFAULT '', sequence INT DEFAULT 0, KEY clid (clid)
);
CREATE TABLE IF NOT EXISTS tarifas (
 prefijo VARCHAR(10) PRIMARY KEY, nombre_destino VARCHAR(50),
 coste_por_minuto DECIMAL(10,4)
);
INSERT IGNORE INTO tarifas VALUES ('10','Llamadas Internas',0.0100),('20','Llamadas hacia PBX2',0.0500);
CREATE TABLE IF NOT EXISTS facturacion (
 id INT NOT NULL AUTO_INCREMENT PRIMARY KEY, id_cdr INT NOT NULL UNIQUE,
 usuario_origen VARCHAR(80), destino VARCHAR(80), duracion_seg INT,
 coste_total DECIMAL(10,4), fecha DATETIME
);
