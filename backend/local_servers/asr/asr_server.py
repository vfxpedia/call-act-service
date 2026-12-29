"""
Qwen3-ASR HTTP 서버

FastAPI 기반 STT 서버. Qwen3-ASR 모델을 로드하여 /transcribe 엔드포인트 제공.
교육 모드 시 GPU 1에서 TTS와 병행 가능 (모델 ~4.4GB).

포트: 8104 (기본)
"""
import os
import sys
import time
import logging
import tempfile
from pathlib import Path

import uvicorn
from fastapi import FastAPI, UploadFile, File
from fastapi.responses import JSONResponse

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)

# 모델 경로
MODEL_DIR = Path(__file__).parent.parent.parent / "models"
MODEL_SIZE = os.getenv("ASR_MODEL_SIZE", "1.7B")
MODEL_PATH = MODEL_DIR / f"qwen3-asr-{MODEL_SIZE}"
DEVICE = os.getenv("ASR_DEVICE", "cuda:0")

app = FastAPI(title="Qwen3-ASR Server")

# 전역 모델 참조
_model = None


def load_model():
    """모델 로드 (최초 1회)"""
    global _model
    if _model is not None:
        return _model

    if not MODEL_PATH.exists():
        raise FileNotFoundError(f"모델 경로 없음: {MODEL_PATH}")

    import torch
    from qwen_asr import Qwen3ASRModel

    logger.info(f"[ASR] 모델 로딩 중: {MODEL_PATH} (device={DEVICE})")
    start = time.perf_counter()

    _model = Qwen3ASRModel.from_pretrained(
        str(MODEL_PATH),
        dtype=torch.bfloat16,
        device_map={"": DEVICE},  # 단일 GPU 강제 (device_map=str은 multi-GPU 분산 위험)
        max_new_tokens=512,
    )

    elapsed = time.perf_counter() - start
    logger.info(f"[ASR] 모델 로드 완료 ({elapsed:.1f}s)")
    return _model


@app.on_event("startup")
async def startup():
    """서버 시작 시 모델 사전 로드"""
    try:
        load_model()
    except Exception as e:
        logger.error(f"[ASR] 모델 로드 실패: {e}")


@app.get("/health")
async def health():
    return {"status": "ok", "model": f"qwen3-asr-{MODEL_SIZE}", "device": DEVICE}


@app.post("/transcribe")
async def transcribe(file: UploadFile = File(...)):
    """
    WAV 파일을 받아 텍스트로 변환

    Returns:
        {"text": "...", "elapsed_ms": ..., "model": "...", "language": "..."}
    """
    model = load_model()

    # 임시 파일에 저장 (qwen_asr은 파일 경로 필요)
    suffix = ".wav"
    with tempfile.NamedTemporaryFile(suffix=suffix, delete=False) as tmp:
        content = await file.read()
        tmp.write(content)
        tmp_path = tmp.name

    try:
        start = time.perf_counter()
        results = model.transcribe(audio=tmp_path, language=None)
        elapsed = time.perf_counter() - start

        if results and len(results) > 0:
            text = results[0].text.strip()
            lang = results[0].language
        else:
            text = ""
            lang = "unknown"

        logger.info(f"[ASR] 인식 ({elapsed*1000:.0f}ms): {text[:80]}")

        return JSONResponse({
            "text": text,
            "elapsed_ms": round(elapsed * 1000, 1),
            "model": f"qwen3-asr-{MODEL_SIZE}",
            "language": lang,
        })
    except Exception as e:
        logger.error(f"[ASR] 인식 오류: {e}")
        return JSONResponse(
            {"text": "", "error": str(e), "model": f"qwen3-asr-{MODEL_SIZE}"},
            status_code=500,
        )
    finally:
        os.unlink(tmp_path)


if __name__ == "__main__":
    port = int(os.getenv("ASR_PORT", "8104"))
    logger.info(f"[ASR] 서버 시작: http://0.0.0.0:{port}")
    uvicorn.run(app, host="0.0.0.0", port=port)
