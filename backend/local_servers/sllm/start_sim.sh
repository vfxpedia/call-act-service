#!/bin/bash
# ============================================================
# kanana-2.1B 교육 시뮬레이션 서버 (vLLM)
# Port: 8100 | GPU: 0 | VRAM: ~4GB
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKEND_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
MODEL_PATH="$BACKEND_DIR/models/kanana-2.1B"
PORT=8100
GPU=0
GPU_MEM_UTIL=${GPU_MEM_UTIL:-0.85}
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

echo "[SIM] kanana-2.1B 서버 시작 (port=$PORT, gpu=$GPU, mem=$GPU_MEM_UTIL)"
echo "[SIM] 모델: $MODEL_PATH"

NUM_GPU_BLOCKS=${NUM_GPU_BLOCKS:-}
BLOCKS_ARG=""
if [ -n "$NUM_GPU_BLOCKS" ]; then
    BLOCKS_ARG="--num-gpu-blocks-override $NUM_GPU_BLOCKS"
fi

CUDA_VISIBLE_DEVICES=$GPU python -m vllm.entrypoints.openai.api_server \
    --model "$MODEL_PATH" \
    --served-model-name "WindyAle/kanana-nano-2.1B-customer-emotional" \
    --port $PORT \
    --host 0.0.0.0 \
    --max-model-len 2048 \
    --gpu-memory-utilization $GPU_MEM_UTIL \
    --enforce-eager \
    --dtype auto \
    --trust-remote-code \
    $BLOCKS_ARG \
    2>&1 | tee "$LOG_DIR/sim_$(date +%Y%m%d_%H%M%S).log"
