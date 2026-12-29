"""
Qwen3-TTS 로컬 서버

팀 백엔드의 tts_engine.py가 호출하는 API를 동일하게 제공합니다.
- POST /tts        → 텍스트를 음성으로 변환 (WAV 반환)
- POST /tts/mp3    → 텍스트를 음성으로 변환 (MP3 반환)
- GET  /health     → 서버 상태 확인
- GET  /speakers   → 사용 가능한 스피커 목록

사용법:
  python tts_server.py --model ../models/qwen3-tts-0.6B --port 8103
"""

import argparse
import io
import os
import sys
import time
import logging
import subprocess

import torch
import numpy as np
import uvicorn
from fastapi import FastAPI, HTTPException
from fastapi.responses import Response
from pydantic import BaseModel
from typing import Optional

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("tts-server")

app = FastAPI(title="Qwen3-TTS Local Server")

# 글로벌 모델 참조
_model = None
_model_path = None


class TTSRequest(BaseModel):
    text: str
    language: str = "Korean"
    speaker: str = "Sohee"
    instruct: str = ""


def load_model(model_path: str, device: str = "cuda:0"):
    """Qwen3-TTS 모델 로드 (팀원 run_tts_server.py 기준)"""
    global _model, _model_path

    if _model is not None:
        return _model

    logger.info(f"[TTS] 모델 로드 중: {model_path} (device={device})")
    start = time.perf_counter()

    from qwen_tts import Qwen3TTSModel

    _model = Qwen3TTSModel.from_pretrained(
        model_path,
        device_map={"": device},  # 단일 GPU 강제 (device_map=device는 multi-GPU 분산됨)
        dtype=torch.bfloat16 if "cuda" in device else torch.float32,
        attn_implementation="eager",  # FlashAttention 비활성화 (팀원 코드 기준)
    )
    _model_path = model_path

    elapsed = time.perf_counter() - start
    logger.info(f"[TTS] 모델 로드 완료 ({elapsed:.1f}초)")

    return _model


def _generate_wav_bytes(text: str, language: str, speaker: str, instruct: str = "") -> tuple:
    """음성 생성 → (wav_bytes, sample_rate, elapsed_ms)"""
    start = time.perf_counter()

    # speaker/language 원본 유지 (팀원 코드 기준 - .lower() 하지 않음)
    # generate_custom_voice 내부에서 대소문자 처리함
    speaker_name = speaker if speaker.lower() != "default" else "Sohee"

    logger.info(f"[TTS] 생성 중: '{text[:80]}...' (speaker={speaker_name})")

    wavs, sr = _model.generate_custom_voice(
        text=text,
        language=language,
        speaker=speaker_name,
        instruct=instruct,
    )

    elapsed_ms = (time.perf_counter() - start) * 1000

    # scipy.io.wavfile 사용 (팀원 코드 기준)
    import scipy.io.wavfile as wavfile

    buffer = io.BytesIO()
    wavfile.write(buffer, sr, wavs[0])
    buffer.seek(0)
    wav_bytes = buffer.read()

    audio_duration = len(wavs[0]) / sr
    logger.info(f"[TTS] 완료: {elapsed_ms:.0f}ms (오디오 {audio_duration:.1f}초, {len(wav_bytes)} bytes)")

    return wav_bytes, sr, elapsed_ms


def _wav_to_mp3(wav_bytes: bytes) -> bytes:
    """WAV 바이트 → MP3 바이트 변환 (ffmpeg 사용)"""
    proc = subprocess.run(
        ["ffmpeg", "-i", "pipe:0", "-f", "mp3", "-ab", "128k", "-y", "pipe:1"],
        input=wav_bytes,
        capture_output=True,
        timeout=30,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"ffmpeg 변환 실패: {proc.stderr.decode()[:200]}")
    return proc.stdout


@app.get("/health")
async def health():
    """서버 상태 확인"""
    return {
        "status": "ok" if _model is not None else "loading",
        "model": _model_path or "not loaded",
        "device": "cuda" if torch.cuda.is_available() else "cpu",
    }


@app.get("/speakers")
async def speakers():
    """사용 가능한 스피커 목록"""
    return {
        "speakers": [
            {"name": "Sohee", "language": "Korean", "description": "한국어 여성"},
        ]
    }


@app.post("/tts")
async def tts_wav(request: TTSRequest):
    """텍스트를 음성으로 변환 (WAV) · 팀원 run_tts_server.py 호환"""
    if _model is None:
        raise HTTPException(status_code=503, detail="모델이 로드되지 않았습니다.")
    if not request.text or not request.text.strip():
        raise HTTPException(status_code=400, detail="텍스트가 비어있습니다.")

    try:
        wav_bytes, sr, elapsed_ms = _generate_wav_bytes(
            request.text, request.language, request.speaker, request.instruct
        )

        # MP3 변환 시도 (ffmpeg 있으면), 실패 시 WAV 그대로 반환
        try:
            mp3_bytes = _wav_to_mp3(wav_bytes)
            logger.info(f"[TTS] MP3 변환 완료: {len(wav_bytes)} → {len(mp3_bytes)} bytes")
            return Response(
                content=mp3_bytes,
                media_type="audio/mpeg",
                headers={"X-Elapsed-Ms": str(int(elapsed_ms))},
            )
        except (FileNotFoundError, RuntimeError) as e:
            logger.warning(f"[TTS] MP3 변환 불가 (WAV 반환): {e}")
            return Response(
                content=wav_bytes,
                media_type="audio/wav",
                headers={"X-Elapsed-Ms": str(int(elapsed_ms))},
            )

    except Exception as e:
        logger.error(f"[TTS] 생성 실패: {e}")
        import traceback
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=str(e))


def main():
    parser = argparse.ArgumentParser(description="Qwen3-TTS Local Server")
    parser.add_argument("--model", type=str, required=True, help="모델 경로")
    parser.add_argument("--port", type=int, default=8103, help="서버 포트")
    parser.add_argument("--host", type=str, default="0.0.0.0", help="서버 호스트")
    parser.add_argument("--device", type=str, default="cuda:0", help="GPU 디바이스 (예: cuda:0, cuda:1)")
    args = parser.parse_args()

    # ffmpeg 확인
    try:
        subprocess.run(["ffmpeg", "-version"], capture_output=True, timeout=5)
        logger.info("[TTS] ffmpeg 감지됨 → MP3 변환 활성화")
    except FileNotFoundError:
        logger.warning("[TTS] ffmpeg 미설치 → WAV로 반환 (MP3 변환 불가)")
        logger.warning("[TTS] MP3 필요 시: sudo apt install ffmpeg")

    # 모델 사전 로드
    load_model(args.model, device=args.device)

    # 서버 시작
    uvicorn.run(app, host=args.host, port=args.port)


if __name__ == "__main__":
    main()
