from fastapi import APIRouter, Depends, HTTPException, Request
from starlette.concurrency import run_in_threadpool

from app.core.deps import get_current_user

from app.services.voice_service import (
    transcribe_audio,
    MAX_AUDIO_BYTES,
    VoiceValidationError,
    VoiceBusyError,
    VoiceUnavailableError,
)


router = APIRouter(
    prefix="/api/voice",
    tags=["voice"],
    dependencies=[Depends(get_current_user)],
)


@router.post("/transcribe")
async def transcribe(request: Request):

    # Validamos el tipo de archivo
    content_type = request.headers.get(
        "content-type", ""
    ).split(";")[0].strip().lower()

    if content_type not in {
        "audio/wav",
        "audio/x-wav",
    }:
        raise HTTPException(
            status_code=415,
            detail="Se requiere un archivo WAV",
        )

    # Recibimos el audio sin guardarlo en disco
    audio = bytearray()

    async for chunk in request.stream():

        if len(audio) + len(chunk) > MAX_AUDIO_BYTES:
            raise HTTPException(
                status_code=413,
                detail="Audio demasiado grande",
            )

        audio.extend(chunk)

    # Procesamos fuera del bucle asincrono
    try:
        return await run_in_threadpool(
            transcribe_audio,
            bytes(audio),
        )

    except VoiceValidationError as exc:
        raise HTTPException(
            status_code=422,
            detail=str(exc),
        ) from exc

    except VoiceBusyError as exc:
        raise HTTPException(
            status_code=429,
            detail=str(exc),
            headers={"Retry-After": "2"},
        ) from exc

    except VoiceUnavailableError as exc:
        raise HTTPException(
            status_code=503,
            detail=str(exc),
        ) from exc
