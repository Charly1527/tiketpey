import io
import os
import json
import time
import wave
import threading

from functools import lru_cache
from vosk import Model, KaldiRecognizer, SetLogLevel


# Configuracion del motor de voz
MODEL_PATH = os.getenv(
    "VOSK_MODEL_PATH",
    "/opt/tikepay/models/vosk-model-small-es-0.42",
)

MAX_AUDIO_BYTES = 1024 * 1024
MAX_AUDIO_SECONDS = 20
SAMPLE_RATE = 16000

# Evitamos saturar el procesador del VPS
voice_lock = threading.BoundedSemaphore(1)


class VoiceValidationError(ValueError):
    pass


class VoiceBusyError(RuntimeError):
    pass


class VoiceUnavailableError(RuntimeError):
    pass


# Cargamos el modelo una sola vez
@lru_cache(maxsize=1)
def get_voice_model():

    if not os.path.isdir(MODEL_PATH):
        raise VoiceUnavailableError(
            "Modelo de reconocimiento no disponible"
        )

    SetLogLevel(-1)

    return Model(MODEL_PATH)


def transcribe_audio(audio_bytes: bytes) -> dict:

    # Validamos el tamaño del audio
    if not audio_bytes:
        raise VoiceValidationError("Audio vacio")

    if len(audio_bytes) > MAX_AUDIO_BYTES:
        raise VoiceValidationError("Audio demasiado grande")

    # Solo permitimos una transcripcion simultanea
    if not voice_lock.acquire(blocking=False):
        raise VoiceBusyError("Motor de voz ocupado")

    try:
        return _process_audio(audio_bytes)

    finally:
        voice_lock.release()


def _process_audio(audio_bytes: bytes) -> dict:

    inicio = time.perf_counter()

    textos = []
    palabras = []

    try:
        audio = wave.open(
            io.BytesIO(audio_bytes), "rb"
        )

    except (wave.Error, EOFError) as exc:
        raise VoiceValidationError(
            "Archivo WAV invalido"
        ) from exc

    with audio:

        # Validamos el formato requerido por Vosk
        if (
            audio.getnchannels() != 1
            or audio.getsampwidth() != 2
            or audio.getframerate() != SAMPLE_RATE
            or audio.getcomptype() != "NONE"
        ):
            raise VoiceValidationError(
                "Se requiere WAV PCM de 16 bits, "
                "16000 Hz y mono"
            )

        duracion = (
            audio.getnframes() / SAMPLE_RATE
        )

        if not 0 < duracion <= MAX_AUDIO_SECONDS:
            raise VoiceValidationError(
                "Duracion de audio no permitida"
            )

        datos_pcm = audio.readframes(
            audio.getnframes()
        )

        if len(datos_pcm) != audio.getnframes() * 2:
            raise VoiceValidationError(
                "Audio incompleto"
            )

        # Inicializamos el reconocedor
        modelo = get_voice_model()

        reconocedor = KaldiRecognizer(
            modelo, SAMPLE_RATE
        )

        reconocedor.SetWords(True)

        # Procesamos el audio por bloques
        for posicion in range(0, len(datos_pcm), 8000):

            datos = datos_pcm[
                posicion:posicion + 8000
            ]

            if reconocedor.AcceptWaveform(datos):

                resultado = json.loads(
                    reconocedor.Result()
                )

                textos.append(
                    resultado.get("text", "")
                )

                palabras.extend(
                    resultado.get("result", [])
                )

        resultado = json.loads(
            reconocedor.FinalResult()
        )

        textos.append(resultado.get("text", ""))

        palabras.extend(resultado.get("result", []))

    texto = " ".join(textos).strip()

    confianza = (
        sum(p.get("conf", 0) for p in palabras)
        / len(palabras)
        if palabras else 0.0
    )

    return {
        "text": texto,
        "confidence": round(confianza, 4),
        "words": palabras,
        "duration_seconds": round(duracion, 3),
        "processing_seconds": round(
            time.perf_counter() - inicio, 3
        ),
        "engine": "vosk",
        "language": "es",
        "requires_review": True,
    }
