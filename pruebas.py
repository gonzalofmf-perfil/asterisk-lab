#!/usr/bin/python3
import pty, tty, time, pathlib, subprocess, re, sys, tempfile, os

servers = {"1": "10.77.0.122", "2": "10.77.0.123"}
secrets_dir = pathlib.Path("/etc/asterisk/privado")
def credential(name):
    return (secrets_dir / name).read_text().strip()

root = pathlib.Path(tempfile.mkdtemp(prefix="llamadas-"))
print("Registros",root,flush=True)
phones = {}

def cli(command):
    return subprocess.check_output(["asterisk","-rx",command],text=True)

def wait_for(check, reason, seconds=15):
    until = time.monotonic()+seconds
    while time.monotonic()<until:
        if check():
            return
        time.sleep(.2)
    raise RuntimeError(reason)

class Phone:
    def __init__(self, number, audio="ausine,440"):
        self.number = number
        self.address = servers.get(number[0],servers["1"])
        self.dir = root / number
        self.dir.mkdir()
        self.log = self.dir / "log"
        self.pos = 0
        self.dir.joinpath("config").write_text(f"""sip_listen {self.address}:{12000+len(phones)*4}
module_path /usr/lib/baresip/modules
ausrc_srate 48000
ausrc_channels 2
audio_player alsa,null
audio_source {audio}
audio_alert alsa,null
audio_buffer 100
rtp_stats yes
module stdio.so
module g711.so
module alsa.so
module aufile.so
module ausine.so
module sndfile.so
module_tmp account.so
module_app menu.so
""")
        self.dir.joinpath("accounts").write_text(
            f"<sip:{number}@{self.address}>;auth_pass={credential(number)};audio_codecs=PCMU/8000/1;answermode=manual;regint=120\n")
        self.master, slave = pty.openpty()
        tty.setraw(slave)
        self.proc = subprocess.Popen(["baresip","-f",str(self.dir)],cwd=self.dir,stdin=slave,
                                     stdout=self.log.open("wb"),stderr=subprocess.STDOUT)
        os.close(slave)
        phones[number] = self
        self.expect("200 OK|registered successfully",10)
        print("Registro",number,flush=True)
    def read(self):
        return self.log.read_text(errors="replace")[self.pos:]
    def expect(self, pattern, seconds=15):
        wait_for(lambda: re.search(pattern,self.read(),re.I),self.number+" "+pattern+" "+self.read()[-450:],seconds)
    def send(self, command):
        os.write(self.master, command.encode())
    def dial(self, number):
        self.pos = self.log.stat().st_size
        self.send("/dial sip:"+number+"@"+self.address+"\n")
    def answer(self):
        self.expect("incoming call",30)
        self.send("a")
        self.expect("call established")
    def hang(self):
        self.send("b")
        time.sleep(.6)
        self.pos = self.log.stat().st_size
    def keys(self, keys):
        for key in keys:
            self.send(key)
            time.sleep(.35)
    def end(self):
        if self.proc.poll() is None:
            self.send("q")
            try:
                self.proc.wait(3)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                self.proc.wait(3)

def call(a,dest,b):
    b.pos=b.log.stat().st_size
    a.dial(dest)
    b.answer()
    a.expect("call established")
    time.sleep(2)
    print("Conectada",a.number,dest,b.number,flush=True)

def check(label, test):
    print("PRUEBA",label,flush=True)
    test()
    print("OK",label,flush=True)

def run(test):
    if test=="receptor":
        c = Phone("2002")
        c.answer()
        c.expect("incoming rtp",10)
        time.sleep(4)
        c.hang()
        time.sleep(1)
        c.dial("1001")
        c.expect("call established")
        c.expect("incoming rtp",10)
        time.sleep(4)
        c.hang()
        return
    if test=="enlace":
        a=Phone("1001")
        a.dial("2002")
        a.expect("call established")
        a.expect("incoming rtp",10)
        a.expect("terminated",25)
        a.pos = a.log.stat().st_size
        a.answer()
        a.expect("incoming rtp",10)
        a.expect("terminated",25)
        return
    a=Phone("1001")
    b=Phone("1002")
    if test=="registro":
        for num in ["1003","1004","ventas","soporte"]:
            Phone(num)
        print(cli("pjsip show contacts"))
    if test=="local":
        call(a,"1002",b)
        print(cli("core show channels verbose"))
        a.hang()
    if test=="ivr":
        for digit,receiver in [("1",a),("2",b)]:
            c=phones.get("1003") or Phone("1003")
            c.dial("300")
            c.expect("call established")
            time.sleep(1)
            c.keys(digit)
            receiver.answer()
            print(cli("core show channels verbose"))
            c.hang()
            time.sleep(1)
    if test=="buzon":
        a.dial("1002")
        a.expect("call established",35)
        wait_for(lambda:"VoiceMail" in cli("core show channels verbose"),"Buzón")
        time.sleep(11)
        a.keys("#")
        time.sleep(2)
        a.keys("1")
        time.sleep(2)
        a.hang()
        time.sleep(1)
        print(cli("voicemail show users"))
        folder = pathlib.Path("/var/spool/asterisk/voicemail/default/1002/INBOX")
        files = list(folder.glob("msg*.wav"))
        assert files and files[-1].stat().st_size>10000
        b.dial("3000")
        b.expect("call established")
        time.sleep(1)
        b.keys("1002#")
        time.sleep(1)
        b.keys(credential("pin-1002")+"#")
        time.sleep(4)
        b.keys("1")
        wait_for(lambda: "msg0000" in subprocess.check_output(["tail","-12","/var/log/asterisk/full"],text=True),"Reproduccion de mensaje",35)
        time.sleep(5)
        b.hang()
        print(cli("voicemail show users"))
    if test=="reproducir":
        b.dial("3000")
        b.expect("call established")
        time.sleep(1)
        b.keys("1002#")
        time.sleep(1)
        b.keys(credential("pin-1002")+"#")
        time.sleep(4)
        b.keys("1")
        wait_for(lambda: "msg0000" in subprocess.check_output(["tail","-12","/var/log/asterisk/full"],text=True),"Reproduccion",35)
        time.sleep(5)
        b.hang()
        print(cli("voicemail show users"))
    if test=="conf":
        c=Phone("1003")
        for p in (a,b,c):
            p.dial("600")
            p.expect("call established")
        time.sleep(2)
        table=cli("confbridge list 600")
        print(table)
        assert all("PJSIP/"+p.number in table for p in (a,b,c))
    if test=="musica":
        c=Phone("1004")
        for p,dest in [(a,"4000"),(c,"1001")]:
            p.dial(dest)
            p.expect("call established")
            time.sleep(3)
            state=cli("core show channels verbose")
            print(state)
            assert "MusicOnHold" in state and "mi-musica" in state
            p.hang()
    if test=="transferencia":
        c=Phone("1003")
        call(a,"1002",b)
        b.keys("*2")
        time.sleep(2)
        b.keys("1003#")
        c.answer()
        time.sleep(1)
        b.hang()
        time.sleep(2)
        status=cli("core show channels verbose")
        print(status)
        channels = [line.split() for line in status.splitlines() if line.startswith("PJSIP/")]
        assert {line[0].split("-")[0] for line in channels} == {"PJSIP/1001","PJSIP/1003"}
        assert channels[0][-1] == channels[1][-1]
    if test=="cola":
        c=Phone("1003")
        for p,agent in [(a,"101"),(b,"102")]:
            p.dial("500")
            p.expect("call established")
            time.sleep(2)
            p.keys(agent)
        wait_for(lambda:cli("agent show all").count("PJSIP/")>=2,"Agentes")
        print(cli("agent show all"))
        c.dial("400")
        c.expect("call established")
        time.sleep(3)
        print(cli("queue show cola"))
        print(cli("core show channels verbose"))
        assert "AgentRequest" in cli("core show channels verbose")
    if test=="ia":
        if not pathlib.Path(str(root / "entrada-ia.wav")).exists():
            subprocess.run(["ffmpeg","-nostdin","-loglevel","error","-y","-i","/var/lib/asterisk/sounds/es/hello-world.gsm","-ar","48000","-ac","2","-af","apad=pad_dur=150",str(root / "entrada-ia.wav")],check=True)
        a.dial("900")
        a.expect("call established")
        log=pathlib.Path("/var/log/asterisk/full")
        offset=log.stat().st_size
        def recent():
            with log.open() as fp:
                fp.seek(offset)
                return fp.read()
        wait_for(lambda: "Playing 'beep." in recent(), "Aviso de grabación", 150)
        time.sleep(.6)
        a.send(f"/ausrc aufile,{root}/entrada-ia.wav\n")
        time.sleep(2.5)
        a.keys("#")
        wait_for(lambda: "Ollama:" in recent(), "Respuesta de Ollama", 90)
        wait_for(lambda: "Playing" in recent().split("Ollama:")[-1] and "respuesta" in recent().split("Ollama:")[-1], "Respuesta de Festival", 150)
        time.sleep(5)
        a.hang()
        print(recent()[-1500:])
    if test in ("700","800","900"):
        a.dial(test)
        a.expect("call established")
        a.expect("terminated|session closed|closed:",90)
        print(a.read()[-700:])

if __name__=="__main__":
    try:
        if len(sys.argv) != 2 or sys.argv[1] not in "registro local enlace receptor ivr buzon reproducir conf musica transferencia cola ia 700 800".split():
            raise SystemExit("Selecciona una prueba documentada")
        check(sys.argv[1],lambda:run(sys.argv[1]))
    finally:
        for p in phones.values():
            p.end()
