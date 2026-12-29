#!/bin/bash
# ============================================================
# kanana-analysis-AWQ 성격 분류 서버 (vLLM)
# Port: 8102 | GPU: 1 (단일 GPU) | VRAM: ~5.4GB
# AWQ 4-bit 양자화로 단일 GPU 로드 가능
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKEND_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
MODEL_PATH="$BACKEND_DIR/models/kanana-analysis-awq"
PORT=8102
GPU=1
GPU_MEM_UTIL=${GPU_MEM_UTIL:-0.85}
LOG_DIR="$SCRIPT_DIR/../logs"

# 모델 존재 확인
if [ ! -d "$MODEL_PATH" ]; then
    echo "[ERROR] 모델을 찾을 수 없습니다: $MODEL_PATH"
    echo "[ERROR] AWQ 양자화를 먼저 실행하세요:"
    echo "        python backend/models/quantize_awq.py --model-path kanana-analysis --output-path kanana-analysis-awq"
    exit 1
fi

# conda 활성화
source "${CONDA_SH:-$HOME/miniconda3/etc/profile.d/conda.sh}"
conda activate "${CONDA_ENV:-callact-vllm}"

mkdir -p "$LOG_DIR"

echo "[ANALYSIS] kanana-analysis-AWQ 서버 시작 (port=$PORT, gpu=$GPU, mem=$GPU_MEM_UTIL)"
echo "[ANALYSIS] 모델: $MODEL_PATH"

CUDA_VISIBLE_DEVICES=$GPU python -m vllm.entrypoints.openai.api_server \
    --model "$MODEL_PATH" \
    --served-model-name "ansui/kanana-customer-analysis-merged" \
    --port $PORT \
    --host 0.0.0.0 \
    --max-model-len 512 \
    --gpu-memory-utilization $GPU_MEM_UTIL \
    --quantization awq \
    --dtype half \
    --trust-remote-code \
    2>&1 | tee "$LOG_DIR/analysis_$(date +%Y%m%d_%H%M%S).log"
