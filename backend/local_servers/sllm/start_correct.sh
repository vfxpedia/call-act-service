#!/bin/bash
# ============================================================
# kanana-8B-AWQ 텍스트 교정 서버 (vLLM)
# Port: 8101 | GPU: 0 (단일 GPU) | VRAM: ~5.4GB
# AWQ 4-bit 양자화로 단일 GPU 로드 가능
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKEND_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
MODEL_PATH="$BACKEND_DIR/models/kanana-8B-awq"
PORT=8101
GPU=0
GPU_MEM_UTIL=${GPU_MEM_UTIL:-0.85}
LOG_DIR="$SCRIPT_DIR/../logs"

# 모델 존재 확인
if [ ! -d "$MODEL_PATH" ]; then
    echo "[ERROR] 모델을 찾을 수 없습니다: $MODEL_PATH"
    echo "[ERROR] AWQ 양자화를 먼저 실행하세요:"
    echo "        python backend/models/quantize_awq.py --model-path kanana-8B --output-path kanana-8B-awq"
    exit 1
fi

# conda 활성화
source "${CONDA_SH:-$HOME/miniconda3/etc/profile.d/conda.sh}"
conda activate "${CONDA_ENV:-callact-vllm}"

mkdir -p "$LOG_DIR"

echo "[CORRECT] kanana-8B-AWQ 서버 시작 (port=$PORT, gpu=$GPU, mem=$GPU_MEM_UTIL)"
echo "[CORRECT] 모델: $MODEL_PATH"

CUDA_VISIBLE_DEVICES=$GPU python -m vllm.entrypoints.openai.api_server \
    --model "$MODEL_PATH" \
    --served-model-name "kakaocorp/kanana-1.5-8b-instruct-2505" \
    --port $PORT \
    --host 0.0.0.0 \
    --max-model-len 4096 \
    --gpu-memory-utilization $GPU_MEM_UTIL \
    --quantization awq \
    --dtype half \
    --trust-remote-code \
    2>&1 | tee "$LOG_DIR/correct_$(date +%Y%m%d_%H%M%S).log"
