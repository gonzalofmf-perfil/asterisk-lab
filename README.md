# Laboratorio de telefonía IP con Asterisk

Dos centralitas Ubuntu 24.04 con Asterisk 22.8.1 y PJSIP. La principal ofrece buzón de voz, conferencias, menú interactivo, cola de agentes, facturación y un asistente de voz local. La segunda permite probar la troncal entre centralitas.

## Preparación

Usa dos máquinas virtuales nuevas con al menos 4 GB de RAM y 25 GB de disco para la principal. Trabaja en una red NAT de laboratorio aislada, sin publicar puertos en Internet. El ejemplo usa 10.77.0.0/24 con puerta de enlace y DNS en 10.77.0.2. Reserva las IP fuera del rango DHCP. La troncal identifica a la otra centralita por su IP, por lo que la red debe ser de confianza.

| Rol | IP de ejemplo | Cuentas |
| --- | --- | --- |
| polo | 10.77.0.122 | 1001–1004, ventas, soporte |
| pbx2 | 10.77.0.123 | 2001–2004 |

En cada VM, desde la consola, comprueba el nombre de la interfaz con `ip -br link`. Si ya tienes las IP configuradas, omite este paso. El script de red sustituye el archivo de Netplan de una instalación nueva de Ubuntu Server. Sustituye el rol y la interfaz según la máquina.

```bash
sudo bash red.sh polo ens33
sudo netplan try
```

## Instalación en ambas máquinas

Ejecuta los comandos desde la carpeta del repositorio. Usa una instalación nueva, ya que los scripts reemplazan la configuración de Asterisk. Para compilar desde el código fuente, ejecuta en una subshell:

```bash
(
  set -e
  sudo apt update
  sudo apt install -y build-essential curl subversion openssl python3 unixodbc-dev
  cd "$(mktemp -d)"
  curl -fLO https://downloads.asterisk.org/pub/telephony/asterisk/old-releases/asterisk-22.8.1.tar.gz
  tar -xzf asterisk-22.8.1.tar.gz
  cd asterisk-22.8.1
  sudo contrib/scripts/install_prereq install
  contrib/scripts/get_mp3_source.sh
  ./configure --with-odbc
  make menuselect.makeopts
  menuselect/menuselect --enable format_mp3 --enable res_odbc --enable cdr_adaptive_odbc --enable app_agent_pool --enable app_queue --enable app_confbridge --enable app_voicemail menuselect.makeopts
  make -j2
  sudo make install
  sudo make samples
)
```

Instala las locuciones en español en `/var/lib/asterisk/sounds/es` y los archivos de música en `/var/lib/asterisk/moh`. Usa los paquetes de sonidos de Asterisk o tus propios archivos con permiso de uso. Para el menú y la prueba de IA comprueba que existan `for-sales`, `for-tech-support`, `press-1`, `press-2` y `hello-world` en formato compatible. La práctica usa las [locuciones de Sinologic](https://www.sinologic.net/proyectos/voces/asterisk-es_ES-gsm.tar.gz).

```bash
sudo bash servicio.sh
sudo bash configurar.sh polo
```

En la segunda máquina usa `sudo bash configurar.sh pbx2` en lugar del último comando. El instalador conserva una copia inicial en `/root/asterisk-original`.

## Servicios adicionales en polo

```bash
sudo apt install -y mariadb-server mariadb-client unixodbc odbc-mariadb festival festvox-ellpc11k ffmpeg python3-venv unzip zstd
sudo python3 -m venv /opt/centralita-ia
sudo /opt/centralita-ia/bin/pip install vosk requests mysql-connector-python
sudo install -d /var/lib/asterisk/vosk-models
curl -fLo /tmp/vosk-es.zip https://alphacephei.com/vosk/models/vosk-model-small-es-0.42.zip
sudo unzip /tmp/vosk-es.zip -d /var/lib/asterisk/vosk-models
sudo bash ollama.sh
sudo bash integrar.sh
```

Ollama usa CPU en Linux x86_64 y escucha solo en el equipo local. Descarga TinyLlama para el 900 y Phi-3 Mini como modelo adicional. Si usas un disco independiente, móntalo en `/opt/ollama` antes de instalar y configura el montaje persistente. El script no formatea discos.

## Conexión y pruebas

El instalador genera credenciales distintas por cuenta y las reutiliza al repetir la instalación. Consulta la de tu extensión en la consola de su VM con `sudo cat /etc/asterisk/privado/1001`. Para el buzón consulta `sudo cat /etc/asterisk/privado/pin-1001`. Los ficheros privados quedan fuera del repositorio. En Zoiper usa la extensión como usuario y la IP de su centralita como dominio, con SIP por UDP en 5060. El audio usa UDP 10000–20000.

| Número | Prueba desde 1001 |
| --- | --- |
| 1002, 1003, 1004 | Llamada local. Si nadie responde en 20 segundos, se activa el buzón. |
| 2002 | Llamada a PBX2. Registra allí el segundo terminal. |
| 3000 | Marca el número de buzón seguido de #, su PIN seguido de # y pulsa 1. |
| 300 | Pulsa 1 para 1001 o 2 para 1002. |
| 500 y 400 | En 500 introduce un código de 101 a 104 y mantén la llamada. Desde otro terminal marca 400. |
| 600 | Entra desde dos terminales para conversar. |
| 700 | Escucha la presentación en castellano. |
| 800 | Consulta el importe de las llamadas registradas. |
| 900 | Habla tras el pitido y pulsa #. La respuesta puede tardar unos 30 segundos. Di «salir» para terminar. |
| 4000 | Escucha la música de espera. También se activa al llamar desde 1004 a 1001. |

Para transferir una llamada atendida, pulsa `*2`, espera el aviso, marca `1003#` y cuelga tras la respuesta. Los correos de prueba se guardan localmente en `/var/spool/asterisk/voicemail/correo`. La base de datos registra llamadas y calcula el importe según el prefijo.

```bash
sudo asterisk -rx 'pjsip show contacts'
sudo asterisk -rx 'voicemail show users'
sudo asterisk -rx 'odbc show'
sudo asterisk -rx 'cdr show status'
ollama list
```

Para las pruebas automáticas instala Baresip con los módulos indicados en `pruebas.py` y ALSA. Usa un laboratorio sin otras llamadas. Ejecuta `sudo python3 pruebas.py local` en polo. También puedes probar `registro`, `ivr`, `conf`, `musica`, `transferencia`, `cola`, `700`, `800` e `ia`. Para la troncal ejecuta primero `receptor` en pbx2 y después `enlace` en polo. La prueba `buzon` deja un mensaje en 1002. Los registros y archivos de prueba son locales y pueden contener información de las llamadas.
