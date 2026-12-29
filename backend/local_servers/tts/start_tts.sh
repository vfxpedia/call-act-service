#!/bin/bash
# ============================================================
# Qwen3-TTS 음성 합성 서버
# Port: 8103 | GPU: 1 (단일 GPU 고정)
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKEND_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
MODEL_PATH="$BACKEND_DIR/models/qwen3-tts-0.6B"
PORT=8103
LOG_DIR="$SCRIPT_DIR/../logs"

# 모델 존재 확인
if [ ! -d "$MODEL_PATH" ]; then
    echo "[ERROR] 모델을 찾을 수 없습니다: $MODEL_PATH"
    exit 1
fi

# conda 활성화
source "${CONDA_SH:-$HOME/miniconda3/etc/profile.d/conda.sh}"
conda activate "${CONDA_ENV:-callact-vllm}"

mkdir -p "$LOG_DIR"

# GPU 1만 보이게 격리 (device_map 분산 방지)
export CUDA_VISIBLE_DEVICES=1

echo "[TTS] Qwen3-TTS 서버 시작 (port=$PORT, GPU=1)"
echo "[TTS] 모델: $MODEL_PATH"

python "$SCRIPT_DIR/tts_server.py" \
    --model "$MODEL_PATH" \
    --port $PORT \
    --host 0.0.0.0 \
    --device cuda:0 \
    2>&1 | tee "$LOG_DIR/tts_$(date +%Y%m%d_%H%M%S).log"
