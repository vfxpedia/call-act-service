#!/bin/bash
# ============================================================
# CALL:ACT 로컬 모델 서버 오케스트레이터
# ============================================================
# 사용법:
#   bash orchestrator.sh start education     교육 모드 (2.1B + TTS)
#   bash orchestrator.sh start education-asr 교육 모드 + 로컬 STT (2.1B + TTS + ASR)
#   bash orchestrator.sh start acw           후처리 모드 (8B-AWQ + analysis-AWQ)
#   bash orchestrator.sh start acw-correct   텍스트 교정만 (8B-AWQ)
#   bash orchestrator.sh start acw-analysis  성격 분석만 (analysis-AWQ)
#   bash orchestrator.sh start all           전체 (4개. 16 GB 두 장에서 함께 뜬 기록은 없음)
#   bash orchestrator.sh stop                전체 중지
#   bash orchestrator.sh status              상태 확인
#
# GPU 할당 (AWQ 4-bit 양자화 적용):
#   교육:      GPU 0 = 2.1B(4GB)                GPU 1 = TTS(2.4GB)
#   교육+ASR:  GPU 0 = 2.1B(4GB) + ASR(4.4GB)   GPU 1 = TTS(2.4GB)
#   ACW:       GPU 0 = 8B-AWQ(5.4GB)             GPU 1 = analysis-AWQ(5.4GB)
#   전체:      GPU 0 = 2.1B + 8B-AWQ             GPU 1 = TTS + analysis-AWQ
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOG_DIR="$SCRIPT_DIR/logs"
PID_DIR="$SCRIPT_DIR/.pids"

mkdir -p "$LOG_DIR" "$PID_DIR"

# 색상 정의
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# ============================================================
# 헬퍼 함수
# ============================================================

log_info()  { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_blue()  { echo -e "${BLUE}[ORCH]${NC} $1"; }

# health check: URL을 최대 N초간 폴링
wait_for_server() {
    local name=$1
    local url=$2
    local max_wait=${3:-120}
    local elapsed=0

    echo -n "  $name 서버 대기 중"
    while [ $elapsed -lt $max_wait ]; do
        if curl -s "$url" > /dev/null 2>&1; then
            echo -e " ${GREEN}OK${NC} (${elapsed}초)"
            return 0
        fi
        echo -n "."
        sleep 3
        elapsed=$((elapsed + 3))
    done

    echo -e " ${RED}TIMEOUT${NC} (${max_wait}초)"
    return 1
}

# 특정 포트의 프로세스 종료
kill_port() {
    local port=$1
    local pids=$(lsof -ti:$port 2>/dev/null)
    if [ -n "$pids" ]; then
        echo "$pids" | xargs kill -9 2>/dev/null
        log_info "포트 $port 프로세스 종료됨"
    fi
}

# ============================================================
# START 명령
# ============================================================

start_education() {
    log_blue "========================================="
    log_blue "  교육 모드 시작 (kanana-2.1B + TTS)"
    log_blue "  GPU 0: kanana-2.1B (4GB)"
    log_blue "  GPU 1: Qwen3-TTS (2.4GB)"
    log_blue "========================================="

    # kanana-2.1B (port 8100, GPU 0)
    log_info "kanana-2.1B 시작 중 (port 8100, GPU 0)..."
    bash "$SCRIPT_DIR/sllm/start_sim.sh" &
    echo $! > "$PID_DIR/sim.pid"

    # Qwen3-TTS (port 8103, GPU 1)
    log_info "Qwen3-TTS 시작 중 (port 8103, GPU 1)..."
    bash "$SCRIPT_DIR/tts/start_tts.sh" &
    echo $! > "$PID_DIR/tts.pid"

    # health check
    echo ""
    log_info "서버 준비 대기 중..."
    wait_for_server "kanana-2.1B" "http://localhost:8100/v1/models" 180
    wait_for_server "Qwen3-TTS" "http://localhost:8103/health" 120

    echo ""
    log_blue "========================================="
    log_blue "  교육 모드 준비 완료!"
    log_blue "  - SIM:  http://localhost:8100/v1"
    log_blue "  - TTS:  http://localhost:8103"
    log_blue "========================================="
}

start_education_asr() {
    log_blue "========================================="
    log_blue "  교육 + 로컬 STT 모드 (2.1B + TTS + ASR)"
    log_blue "  GPU 0: kanana-2.1B (4GB) + Qwen3-ASR (4.4GB)"
    log_blue "  GPU 1: Qwen3-TTS (2.4GB)"
    log_blue "========================================="

    # kanana-2.1B (port 8100, GPU 0)
    log_info "kanana-2.1B 시작 중 (port 8100, GPU 0)..."
    bash "$SCRIPT_DIR/sllm/start_sim.sh" &
    echo $! > "$PID_DIR/sim.pid"

    # Qwen3-TTS (port 8103, GPU 1)
    log_info "Qwen3-TTS 시작 중 (port 8103, GPU 1)..."
    bash "$SCRIPT_DIR/tts/start_tts.sh" &
    echo $! > "$PID_DIR/tts.pid"

    # Qwen3-ASR (port 8104, GPU 0)
    log_info "Qwen3-ASR 시작 중 (port 8104, GPU 0)..."
    ASR_DEVICE=cuda:0 bash "$SCRIPT_DIR/asr/start_asr.sh" &
    echo $! > "$PID_DIR/asr.pid"

    echo ""
    log_info "서버 준비 대기 중..."
    wait_for_server "kanana-2.1B" "http://localhost:8100/v1/models" 180
    wait_for_server "Qwen3-TTS" "http://localhost:8103/health" 120
    wait_for_server "Qwen3-ASR" "http://localhost:8104/health" 120

    echo ""
    log_blue "========================================="
    log_blue "  교육 + 로컬 STT 모드 준비 완료!"
    log_blue "  - SIM:  http://localhost:8100/v1"
    log_blue "  - TTS:  http://localhost:8103"
    log_blue "  - ASR:  http://localhost:8104"
    log_blue "========================================="
}

start_acw_correct() {
    log_blue "========================================="
    log_blue "  텍스트 교정 모드 시작 (kanana-8B-AWQ)"
    log_blue "  GPU 0: kanana-8B-AWQ (5.4GB)"
    log_blue "========================================="

    log_info "kanana-8B-AWQ 시작 중 (port 8101, GPU 0)..."
    bash "$SCRIPT_DIR/sllm/start_correct.sh" &
    echo $! > "$PID_DIR/correct.pid"

    echo ""
    log_info "서버 준비 대기 중..."
    wait_for_server "kanana-8B-AWQ" "http://localhost:8101/v1/models" 180

    echo ""
    log_blue "========================================="
    log_blue "  텍스트 교정 모드 준비 완료!"
    log_blue "  - CORRECT:  http://localhost:8101/v1"
    log_blue "========================================="
}

start_acw_analysis() {
    log_blue "========================================="
    log_blue "  성격 분석 모드 시작 (kanana-analysis-AWQ)"
    log_blue "  GPU 1: kanana-analysis-AWQ (5.4GB)"
    log_blue "========================================="

    log_info "kanana-analysis-AWQ 시작 중 (port 8102, GPU 1)..."
    bash "$SCRIPT_DIR/sllm/start_analysis.sh" &
    echo $! > "$PID_DIR/analysis.pid"

    echo ""
    log_info "서버 준비 대기 중..."
    wait_for_server "kanana-analysis-AWQ" "http://localhost:8102/v1/models" 180

    echo ""
    log_blue "========================================="
    log_blue "  성격 분석 모드 준비 완료!"
    log_blue "  - ANALYSIS: http://localhost:8102/v1"
    log_blue "========================================="
}

start_acw() {
    log_blue "========================================="
    log_blue "  후처리 모드 (8B-AWQ + analysis-AWQ 동시 시작)"
    log_blue "  GPU 0: kanana-8B-AWQ (5.4GB)"
    log_blue "  GPU 1: kanana-analysis-AWQ (5.4GB)"
    log_blue "========================================="

    # AWQ 덕분에 각각 단일 GPU에 로드 → 동시 실행 가능!
    log_info "kanana-8B-AWQ 시작 중 (port 8101, GPU 0)..."
    bash "$SCRIPT_DIR/sllm/start_correct.sh" &
    echo $! > "$PID_DIR/correct.pid"

    log_info "kanana-analysis-AWQ 시작 중 (port 8102, GPU 1)..."
    bash "$SCRIPT_DIR/sllm/start_analysis.sh" &
    echo $! > "$PID_DIR/analysis.pid"

    echo ""
    log_info "서버 준비 대기 중..."
    wait_for_server "kanana-8B-AWQ" "http://localhost:8101/v1/models" 180
    wait_for_server "kanana-analysis-AWQ" "http://localhost:8102/v1/models" 180

    echo ""
    log_blue "========================================="
    log_blue "  후처리 모드 준비 완료!"
    log_blue "  - CORRECT:  http://localhost:8101/v1"
    log_blue "  - ANALYSIS: http://localhost:8102/v1"
    log_blue "========================================="
}

start_all() {
    log_blue "========================================="
    log_blue "  전체 모델 시작 (4개 동시)"
    log_blue "  GPU 0: 2.1B(4GB) + 8B-AWQ(5.4GB) = ~9.4GB"
    log_blue "  GPU 1: TTS(2.4GB) + analysis-AWQ(5.4GB) = ~7.8GB"
    log_blue "========================================="

    # GPU 0: 2개 vLLM 프로세스 공유 → 메모리 분배
    log_info "kanana-2.1B 시작 중 (port 8100, GPU 0, mem=0.40)..."
    GPU_MEM_UTIL=0.40 bash "$SCRIPT_DIR/sllm/start_sim.sh" &
    echo $! > "$PID_DIR/sim.pid"

    log_info "kanana-8B-AWQ 시작 중 (port 8101, GPU 0, mem=0.50)..."
    GPU_MEM_UTIL=0.50 bash "$SCRIPT_DIR/sllm/start_correct.sh" &
    echo $! > "$PID_DIR/correct.pid"

    # GPU 1: TTS(PyTorch) + analysis(vLLM) 공유
    log_info "kanana-analysis-AWQ 시작 중 (port 8102, GPU 1, mem=0.55)..."
    GPU_MEM_UTIL=0.55 bash "$SCRIPT_DIR/sllm/start_analysis.sh" &
    echo $! > "$PID_DIR/analysis.pid"

    log_info "Qwen3-TTS 시작 중 (port 8103, GPU 1)..."
    bash "$SCRIPT_DIR/tts/start_tts.sh" &
    echo $! > "$PID_DIR/tts.pid"

    echo ""
    log_info "서버 준비 대기 중..."
    wait_for_server "kanana-2.1B" "http://localhost:8100/v1/models" 180
    wait_for_server "kanana-8B-AWQ" "http://localhost:8101/v1/models" 180
    wait_for_server "kanana-analysis-AWQ" "http://localhost:8102/v1/models" 180
    wait_for_server "Qwen3-TTS" "http://localhost:8103/health" 120

    echo ""
    log_blue "========================================="
    log_blue "  전체 모델 준비 완료!"
    log_blue "  - SIM:      http://localhost:8100/v1"
    log_blue "  - CORRECT:  http://localhost:8101/v1"
    log_blue "  - ANALYSIS: http://localhost:8102/v1"
    log_blue "  - TTS:      http://localhost:8103"
    log_blue "========================================="
}

# ============================================================
# STOP 명령
# ============================================================

stop_all() {
    log_blue "모든 모델 서버 종료 중..."

    # vLLM 프로세스 종료
    pkill -f "vllm.entrypoints.openai.api_server" 2>/dev/null

    # TTS 서버 종료
    pkill -f "tts_server.py" 2>/dev/null

    # ASR 서버 종료
    pkill -f "asr_server.py" 2>/dev/null

    # 포트별 정리
    for port in 8100 8101 8102 8103 8104; do
        kill_port $port
    done

    # PID 파일 정리
    rm -f "$PID_DIR"/*.pid

    log_info "모든 서버가 종료되었습니다."
}

# ============================================================
# STATUS 명령
# ============================================================

check_status() {
    log_blue "========================================="
    log_blue "  모델 서버 상태"
    log_blue "========================================="

    declare -A SERVICES=(
        ["kanana-2.1B (SIM)"]="http://localhost:8100/v1/models"
        ["kanana-8B-AWQ (CORRECT)"]="http://localhost:8101/v1/models"
        ["kanana-analysis-AWQ (ANALYSIS)"]="http://localhost:8102/v1/models"
        ["Qwen3-TTS"]="http://localhost:8103/health"
        ["Qwen3-ASR"]="http://localhost:8104/health"
    )

    for name in "kanana-2.1B (SIM)" "kanana-8B-AWQ (CORRECT)" "kanana-analysis-AWQ (ANALYSIS)" "Qwen3-TTS" "Qwen3-ASR"; do
        url="${SERVICES[$name]}"
        if curl -s "$url" > /dev/null 2>&1; then
            echo -e "  ${GREEN}[ON]${NC}  $name"
        else
            echo -e "  ${RED}[OFF]${NC} $name"
        fi
    done

    echo ""
    log_info "GPU 메모리:"
    nvidia-smi --query-gpu=index,name,memory.used,memory.total --format=csv,noheader 2>/dev/null || echo "  nvidia-smi 실행 불가"
}

# ============================================================
# 메인
# ============================================================

ACTION="${1:-help}"
MODE="${2:-}"

case "$ACTION" in
    start)
        case "$MODE" in
            education)    stop_all; sleep 2; start_education ;;
            education-asr) stop_all; sleep 2; start_education_asr ;;
            acw)          stop_all; sleep 2; start_acw ;;
            acw-correct)  stop_all; sleep 2; start_acw_correct ;;
            acw-analysis) stop_all; sleep 2; start_acw_analysis ;;
            all)          stop_all; sleep 2; start_all ;;
            *)
                log_error "모드를 지정하세요:"
                echo "  bash orchestrator.sh start education      교육 모드 (2.1B + TTS)"
                echo "  bash orchestrator.sh start education-asr  교육 + 로컬 STT (2.1B + TTS + ASR)"
                echo "  bash orchestrator.sh start acw            후처리 모드 (8B-AWQ + analysis-AWQ 동시)"
                echo "  bash orchestrator.sh start acw-correct    텍스트 교정만 (8B-AWQ)"
                echo "  bash orchestrator.sh start acw-analysis   성격 분석만 (analysis-AWQ)"
                echo "  bash orchestrator.sh start all            전체 (4개)"
                exit 1
                ;;
        esac
        ;;
    stop)
        stop_all
        ;;
    status)
        check_status
        ;;
    *)
        echo "CALL:ACT 로컬 모델 서버 오케스트레이터"
        echo ""
        echo "사용법:"
        echo "  bash orchestrator.sh start education      교육 모드 (2.1B + TTS)"
        echo "  bash orchestrator.sh start education-asr  교육 + 로컬 STT (2.1B + TTS + ASR)"
        echo "  bash orchestrator.sh start acw            후처리 모드 (8B-AWQ + analysis-AWQ 동시)"
        echo "  bash orchestrator.sh start acw-correct    텍스트 교정만 (8B-AWQ)"
        echo "  bash orchestrator.sh start acw-analysis   성격 분석만 (analysis-AWQ)"
        echo "  bash orchestrator.sh start all            전체 (4개. 16 GB 두 장에서 함께 뜬 기록은 없음)"
        echo "  bash orchestrator.sh stop                 전체 중지"
        echo "  bash orchestrator.sh status               상태 확인"
        echo ""
        echo "GPU 할당 (AWQ 4-bit 양자화):"
        echo "  교육:      GPU 0 = 2.1B(4GB)              GPU 1 = TTS(2.4GB)"
        echo "  교육+ASR:  GPU 0 = 2.1B(4GB)+ASR(4.4GB)   GPU 1 = TTS(2.4GB)"
        echo "  ACW:       GPU 0 = 8B-AWQ(5.4GB)           GPU 1 = analysis-AWQ(5.4GB)"
        ;;
esac
