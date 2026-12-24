#!/opt/centralita-ia/bin/python
import json
import re
import subprocess
import tempfile
import unicodedata
import wave
import requests
from vosk import Model, KaldiRecognizer, SetLogLevel
from agi_audio import init, speak, command, ROOT

def transcribir(modelo, audio):
    converted = audio.with_name("fix.wav")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", audio, "-ar", "16000",
                    "-ac", "1", "-sample_fmt", "s16", converted], check=True)
    rec = KaldiRecognizer(modelo, 16000)
    with wave.open(str(converted), "rb") as wav:
        while data := wav.readframes(4000):
            rec.AcceptWaveform(data)
    return json.loads(rec.FinalResult()).get("text", "")

def responder(texto):
    payload = {"model": "tinyllama", "prompt": f"Responde en castellano. Pregunta: {texto}\nRespuesta:",
               "stream": False, "options": {"temperature": 0.1, "num_predict": 110,
                                             "stop": ["Pregunta:", "Usuario:"]}}
    response = requests.post("http://127.0.0.1:11434/api/generate", json=payload, timeout=60)
    response.raise_for_status()
    texto = response.json()["response"].replace("AI", "inteligencia artificial")
    texto = unicodedata.normalize("NFD", texto.replace("ñ", "ni"))
    texto = re.sub(r"[^a-zA-Z0-9., ]", " ", texto)
    return " ".join(texto.split()[:70]) or "No puedo responder a eso."

def conversar():
    init()
    SetLogLevel(-1)
    modelo = Model(str(ROOT / "vosk-models/vosk-model-small-es-0.42"))
    speak("Bienvenido a la centralita inteligente. Dime que necesitas saber.")
    with tempfile.TemporaryDirectory() as carpeta:
        from pathlib import Path
        audio = Path(carpeta) / "usuario.wav"
        while True:
            command('STREAM FILE beep ""')
            command(f'RECORD FILE {audio.with_suffix("")} wav "#" 8000 0 s=2')
            if not audio.exists():
                break
            texto = transcribir(modelo, audio)
            audio.unlink()
            command(f'VERBOSE "Vosk: {texto}" 1')
            if not texto:
                speak("No he oido nada.")
                continue
            if "adios" in texto or "salir" in texto:
                break
            try:
                respuesta = responder(texto)
                command(f'VERBOSE "Ollama: {respuesta}" 1')
            except requests.RequestException:
                speak("He perdido la conexion con el servidor.")
                break
            speak(respuesta)

if __name__ == "__main__":
    conversar()
