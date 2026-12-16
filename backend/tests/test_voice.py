import io
import wave

from app.services.voice_service import (
    MAX_AUDIO_BYTES,
)


URL = "/api/voice/transcribe"


def crear_audio(segundos=1, frecuencia=16000):

    archivo = io.BytesIO()

    with wave.open(archivo, "wb") as audio:
        audio.setnchannels(1)
        audio.setsampwidth(2)
        audio.setframerate(frecuencia)
        audio.writeframes(
            b"\x00\x00" * frecuencia * segundos
        )

    return archivo.getvalue()


def cabeceras(auth):

    return {
        **auth()["headers"],
        "Content-Type": "audio/wav",
    }


def test_voice_requires_auth(client):

    respuesta = client.post(
        URL,
        content=b"",
        headers={"Content-Type": "audio/wav"},
    )

    assert respuesta.status_code == 401


def test_voice_invalid_format(client, auth):

    respuesta = client.post(
        URL,
        content=b"archivo invalido",
        headers=cabeceras(auth),
    )

    assert respuesta.status_code == 422


def test_voice_empty_audio(client, auth):

    respuesta = client.post(
        URL,
        content=b"",
        headers=cabeceras(auth),
    )

    assert respuesta.status_code == 422


def test_voice_max_size(client, auth):

    respuesta = client.post(
        URL,
        content=b"x" * (MAX_AUDIO_BYTES + 1),
        headers=cabeceras(auth),
    )

    assert respuesta.status_code == 413


def test_voice_invalid_content_type(client, auth):

    headers = auth()["headers"]

    respuesta = client.post(
        URL,
        content=b"texto",
        headers={
            **headers,
            "Content-Type": "text/plain",
        },
    )

    assert respuesta.status_code == 415


def test_voice_max_duration(client, auth):

    respuesta = client.post(
        URL,
        content=crear_audio(segundos=21),
        headers=cabeceras(auth),
    )

    assert respuesta.status_code == 422


def test_voice_invalid_sample_rate(client, auth):

    respuesta = client.post(
        URL,
        content=crear_audio(frecuencia=8000),
        headers=cabeceras(auth),
    )

    assert respuesta.status_code == 422
