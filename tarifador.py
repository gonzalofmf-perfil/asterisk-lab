#!/opt/centralita-ia/bin/python
import sys
from configparser import ConfigParser
import mysql.connector
from agi_audio import init, speak, command

def saldo(usuario):
    config = ConfigParser(interpolation=None)
    config.read("/etc/odbc.ini")
    dsn = config["asterisk-connector"]
    db = mysql.connector.connect(user=dsn["User"], password=dsn["Password"], database=dsn["Database"],
                                 unix_socket="/var/run/mysqld/mysqld.sock")
    try:
        cursor = db.cursor()
        cursor.execute("""
            INSERT INTO facturacion (id_cdr,usuario_origen,destino,duracion_seg,coste_total,fecha)
            SELECT c.id,c.src,c.dst,c.billsec,
                ROUND(c.billsec * COALESCE(
                    (SELECT coste_por_minuto FROM tarifas
                     WHERE c.dst LIKE CONCAT(prefijo,'%')
                     ORDER BY LENGTH(prefijo) DESC LIMIT 1),0.0100) / 60,4),c.start
            FROM cdr c LEFT JOIN facturacion f ON c.id=f.id_cdr
            WHERE f.id_cdr IS NULL AND c.billsec>0
            ON DUPLICATE KEY UPDATE id_cdr=VALUES(id_cdr)
        """)
        db.commit()
        cursor.execute("SELECT COALESCE(ROUND(SUM(coste_total),2),0) FROM facturacion WHERE usuario_origen=%s", (usuario,))
        return cursor.fetchone()[0]
    finally:
        db.close()

if __name__ == "__main__":
    init()
    importe = saldo(sys.argv[1])
    command(f'VERBOSE "Saldo obtenido: {importe}" 1')
    euros, centimos = f"{importe:.2f}".split(".")
    speak(f"Su gasto es de {euros} euros y {int(centimos)} centimos.", "tts_tarifa.sh")
