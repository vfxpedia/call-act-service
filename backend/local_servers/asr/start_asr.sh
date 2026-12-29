#!/bin/bash
# Qwen3-ASR 서버 시작 (포트 8104)
# GPU 할당은 환경변수 또는 인자로 제어
#   ASR_DEVICE=cuda:1 bash start_asr.sh
#   CUDA_VISIBLE_DEVICES=1 bash start_asr.sh

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$SCRIPT_DIR/../logs"
mkdir -p "$LOG_DIR"

PORT=${ASR_PORT:-8104}
DEVICE=${ASR_DEVICE:-cuda:0}
MODEL_SIZE=${ASR_MODEL_SIZE:-1.7B}

echo "[ASR] Starting Qwen3-ASR-${MODEL_SIZE} on ${DEVICE}, port ${PORT}..."

ASR_PORT=$PORT \
ASR_DEVICE=$DEVICE \
ASR_MODEL_SIZE=$MODEL_SIZE \
nohup python "$SCRIPT_DIR/asr_server.py" \
    > "$LOG_DIR/asr.log" 2>&1 &

echo $! > "$LOG_DIR/asr.pid"
echo "[ASR] PID: $(cat "$LOG_DIR/asr.pid")"
echo "[ASR] Log: $LOG_DIR/asr.log"
