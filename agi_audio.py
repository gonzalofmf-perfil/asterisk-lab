import os
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path("/var/lib/asterisk")
SCRIPTS = ROOT / "agi-bin"
SOUNDS = ROOT / "sounds" / "ia"

def init():
    for line in sys.stdin:
        if not line.strip():
            break

def command(text):
    print(text, flush=True)
    response = sys.stdin.readline()
    if not response or "result=-1" in response:
        raise SystemExit
    return response

def speak(message, script="tts_festival.sh"):
    with tempfile.TemporaryDirectory(dir=SOUNDS) as folder:
        path = os.path.join(folder, "respuesta")
        subprocess.run([SCRIPTS / script, path, message], check=True, stdout=sys.stderr)
        command(f'STREAM FILE {path} ""')
