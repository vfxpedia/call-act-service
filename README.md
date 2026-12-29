# CALL:ACT

카드사 상담사가 통화하는 동안 필요한 약관과 카드 정보를 찾아 화면에 띄우고, 통화가 끝나면 상담 기록 초안을 만들어 주는 서비스.

**데모 영상**: [대시보드 → 실시간 상담 → 후처리](https://youtu.be/V53akHQd8jU) · [음성 인식과 문서 검색](https://youtu.be/pjBJqcaVj2Y) (2026년 1월 판)

![통화 중 화면. 고객의 말에서 키워드를 뽑아 지금 필요한 카드와 다음에 필요할 카드를 띄운다](docs/images/consultation.gif)

<sub>2026년 1월 판의 화면이며, 미리 써 둔 상담 시나리오와 지어낸 고객 정보로 움직인다.</sub>

4인 팀 프로젝트 (2025-12-18 ~ 2026-02-11) · 팀 저장소 [SKN19-FINAL-1Team](https://github.com/SKNETWORKS-FAMILY-AICAMP/SKN19-FINAL-1Team) · 이 저장소의 코드는 2026-02-11 판

## 핵심 수치

| 무엇 | 값 | 조건 |
|---|---|---|
| 응답 시간 (팀) | 15.68초 → 2.60초 | 2026년 1월, 개발 PC, 대표 질의 12개. 마지막 단계에 답변 캐시 도입이 들어 있다 |
| 문서 검색 (팀) | Recall@3 0.9 | 같은 질의 12개 |
| 고객 성향 분류 파인튜닝 (팀) | 정확도 37.1 % → 83.4 % | kanana 1.5 8B. 분류를 6개에서 5개로 줄이고 다시 학습한 값 |
| 상담 데이터 전처리 | 6,533건 | 가림표가 남은 상담 7건 |
| 미리 만든 카드 JSON | 1,671건 | 이용 안내 1,273 · 카드 상품 398 |
| 다음 판 STT 후보 | 핵심어 20 / 22, RTF 0.066 | faster-whisper large-v3. 녹음 2개, 통녹음 |

## 구조

```mermaid
flowchart LR
  U["상담사 브라우저<br/>React"] <-->|WebSocket| F["FastAPI"]

  subgraph call["통화 중"]
    S["음성 인식<br/>Whisper-1"] --> K["키워드 추출<br/>찾을 표 고르기"]
    K --> V["의미 검색<br/>+ 키워드 색인"]
    V --> C["카드와 안내 문장<br/>gpt-4.1-mini"]
  end

  subgraph after["통화 뒤"]
    A["요약 · 분류 · 피드백<br/>gpt-4.1-mini"]
    P["고객 성향 분류<br/>kanana 8B 파인튜닝"]
  end

  subgraph edu["교육"]
    G["가상 고객<br/>kanana 2.1B 파인튜닝"] --> T["음성 합성<br/>Qwen3-TTS"]
  end

  F --> S
  C --> F
  F <--> R[("Redis<br/>캐시 · 대화")]
  V <--> D[("PostgreSQL 17<br/>+ pgvector")]
  F --> A
  F --> P
  F --> G
```

팀은 AWS EC2 에 Nginx · FastAPI · Redis 를 컨테이너로 올리고, DB 는 RDS, 화면은 Vercel 에 두는 구성으로 배포했다.

## 무엇을 풀려고 했나

상담사는 통화하면서 약관, 카드 혜택, 업무 절차를 여러 시스템에서 찾아야 한다. 검색어를 고르고 결과를 읽는 동안 고객은 기다리고, 끊은 뒤에는 요약과 분류를 손으로 적는다. 신입 상담사는 혼자 전화를 받기까지 오래 걸린다.

| 어려움 | 이렇게 풀었다 |
|---|---|
| 통화 중에 문서를 찾기 어렵다 | 고객의 말에서 키워드를 뽑아 관련 문서를 카드로 띄운다 |
| 다음에 무엇을 안내할지 놓친다 | 지금 필요한 카드 옆에 다음 단계의 카드를 미리 보인다 |
| 통화 뒤 기록에 시간이 든다 | 요약과 상담 분류 초안을 채워 두고 상담사가 고친다 |
| 신입이 연습할 상대가 없다 | 성향이 다른 가상 고객과 음성으로 통화하고 피드백을 받는다 |

## 화면

**문서 검색.** 결과마다 유사도를 보여 준다. 업무 화면 경로와 꼭 확인할 것, 예외는 미리 만들어 둔 카드 JSON 에서 온다.

![문서 검색 결과](docs/images/search.png)

**통화 뒤 기록.** 대화 전문을 보면서 AI 가 쓴 요약을 고쳐 저장한다. (2026년 1월 판)

![통화 뒤 기록 화면](docs/images/after-call.png)

**대시보드.** 공지, 자주 찾는 문의, 팀별 현황을 모은다.

<img src="docs/images/dashboard.png" alt="대시보드" width="700">

## 기술 이야기

**[구조와 결정](docs/architecture.md)**: 통화 중에 LLM 을 기다리지 않으려고 화면에 뜰 칸을 미리 만들어 DB 에 넣은 까닭, 자료를 세 갈래로 나눈 방법, 모델을 RTX 5080 두 장에 나눠 올린 방법.

**[검색 품질](docs/search-quality.md)**: 1월 판은 벡터 검색과 키워드 검색의 순위를 RRF 로 합쳤다. 마지막 판은 의미 검색을 먼저 하고, 키워드 색인에서 찾은 문서를 더해 점수 순으로 합친다. 카드 이름이 달라도 같은 문서가 나오던 원인을 자료, 검색 조건, 임베딩에서 찾아 고친 과정을 적었다.

**[음성 인식 비교](docs/stt-comparison.md)**: 서비스에는 Whisper-1 을 썼다. 일곱 모델을 돌려 보고 셋을 다시 재서 faster-whisper large-v3 를 다음 판 후보로 정했다. 기본값을 바꾸지 않은 까닭도 적었다.

### 팀이 잰 응답 시간

| 단계 | 바꾼 것 | 응답 시간 |
|---|---|---:|
| 1 | LLM 이 카드의 모든 칸을 씀 | 15.68초 |
| 2 | 요약 한 칸만 쓰게 하고 출력 형식을 고정 | 11.71초 |
| 3 | 요약할 문서를 4건에서 2건으로, 문서 길이를 450자로 줄임 | 7.81초 |
| 4 | Redis 답변 캐시와 병목 정리 | 2.60초 |

4단계의 값에는 캐시 도입이 들어 있어 캐시가 없는 요청만의 시간으로 읽으면 안 된다. 같은 보고서의 로그 한 건씩은 캐시가 있을 때 1.37초, 없을 때 3.30초였다. 최종 발표 때 잰 값은 평균 2.45초, P95 3.22초다.

## 기술 스택

| 영역 | 쓴 것 |
|---|---|
| 화면 | React 18, TypeScript, Vite 6, Tailwind CSS 4, Radix UI, Recharts |
| 서버 | Python 3.11, FastAPI, WebSocket, Redis 7 |
| DB | PostgreSQL 17, pgvector (HNSW) |
| 모델 | Whisper-1, gpt-4.1-mini, gpt-4o, text-embedding-3-small, kanana 1.5 8B · nano 2.1B, Qwen3-TTS |
| 모델 서빙 | vLLM, AutoAWQ |
| 배포 | Docker Compose, Nginx |

## 실행

상담 원자료, 카드사 문서, 모델 가중치는 이 저장소에 없다. 아래 순서로 서버와 화면을 띄울 수 있지만, 자료를 넣기 전에는 검색 결과가 비어 있다. 필요한 자료의 형식은 [`backend/app/db/data/README.md`](backend/app/db/data/README.md) 에 있다.

```bash
# 1. 환경 변수. 파일을 열어 값을 채운다 (아래 compose 의 DB 포트는 5555)
cp backend/.env.example backend/.env
cp frontend/.env.example frontend/.env

# 2. DB 와 Redis
docker compose --env-file backend/.env -f backend/docker/docker-compose.yml up -d

# 3. 서버
pip install -r backend/requirements.txt
# 자료가 없으면 --skip-employees --skip-hana --skip-keywords --skip-teddycard 를 붙여 표만 만든다
(cd backend/app/db/scripts && python 01a_setup_callact_db.py)
(cd backend && uvicorn app.main:app --port 8000)

# 4. 화면 (다른 터미널에서)
cd frontend && npm install && npm run dev
```

## 저장소 구성

```
backend/
  app/api/            상담 · 검색 · 후처리 · 교육 · 고객 · 직원 API 와 WebSocket
  app/audio/          음성 인식 엔진, 화자 분리
  app/rag/            키워드 추출, 라우팅, 검색, 캐시, 다음 질문 예측
  app/llm/            카드 만들기, 요약 · 피드백, 가상 고객, 음성 합성
  app/db/scripts/     DB 스키마와 적재 스크립트
  local_servers/      로컬 GPU 모델 서빙 스크립트
  models/             AWQ 4비트 양자화 스크립트
  docker/ nginx/      컨테이너와 프록시 설정
frontend/src/         화면
data-preprocessing/   상담 비식별, 약관 나누기, 카드 JSON · 키워드 사전 · 임베딩 만들기
docs/                 설계 문서
```

## 팀

| 이름 | 맡은 일 |
|---|---|
| 박소희 | RAG 문서 검색, 인프라 구축 |
| 배상준 | 키워드 추출, 교육 시뮬레이션 |
| 안수이 | STT 설계, 후처리와 피드백, 인프라 구축 |
| 오흥재 | DB 구축 및 관리, 프론트엔드 ([담당 상세](#오흥재-담당-상세)) |

역할은 최종 발표 자료를 따랐다.

### 오흥재 담당 상세

**Data/AI Pipeline, Frontend, System Integration**

| 영역 | 구현 내용 |
|------|----------|
| 데이터 전처리 | 카드 상담 6,533건 비식별화(정규식 + LLM 슬롯 태깅), 약관 86건을 조항 단위 988개 청크로 분할 |
| 임베딩, Vector DB | text-embedding-3-small(1,536차원) 임베딩, PostgreSQL + pgvector 스키마 설계, HNSW 인덱스, 재실행 가능한 적재 스크립트 |
| RAG | 검색 방식 제안과 소스 분리 설계, 우선순위 키워드 사전 1,157개, 카드 JSON 1,671건 사전 생성, 통합 단계에서 유사도 점수·메타데이터 필터·키워드 인덱스 전면 개정 |
| STT | Whisper-1, faster-whisper, Qwen3-ASR, VibeVoice-ASR 계열 7개 모델 벤치마크, 최종 3개 모델을 RTF와 핵심어 보존율로 비교, 엔진 교체 구조 |
| TTS | Qwen3-TTS, Supertonic, VibeVoice, Edge-TTS 4개 엔진 19개 음성의 합성 지연 비교, 한국어 숫자·기호 정규화, 문장 단위 합성 |
| 모델 서빙 | 8B LLM 2종 AWQ 4-bit 양자화(15 GB → 5.4 GB), vLLM, RTX 5080 2장에 GPU별 모델 배치 |
| Frontend, Backend | React·TypeScript 상담·후처리·대시보드·교육 화면, FastAPI 상담·직원·고객 API |
| 통합, 배포 | STT·RAG·후처리 모듈 통합, Docker Compose(pgvector, Redis), 로컬 서버와 ngrok 터널로 외부 접속 |

### 공동 작업
프로젝트 주제선정, 요구사항 정의, WBS, 도메인 설정, 기술 조사, 프로젝트 구조설계, UI 기획

## 라이선스

[MIT](LICENSE)
