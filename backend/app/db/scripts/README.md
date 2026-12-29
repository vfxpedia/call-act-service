# DB 스키마와 적재 스크립트

PostgreSQL 17 + pgvector 에 표를 만들고 자료를 넣는다. 같은 난수 씨앗을 쓰고, 이미 들어 있는 자료는 건너뛰므로 다시 실행해도 된다.

## 실행

```bash
# 저장소 루트에서. backend/.env 에 DB 접속 값을 먼저 적는다
docker compose --env-file backend/.env -f backend/docker/docker-compose.yml up -d

cd backend/app/db/scripts
python 01a_setup_callact_db.py      # 표 만들기 + 적재 + 검증
python 01b_populate_mock_data.py    # 화면 시연에 쓰는 나머지 칸 채우기
```

자료 파일이 없으면 `--skip-employees`, `--skip-hana`, `--skip-keywords`, `--skip-teddycard` 로 건너뛰고, `--verify-only` 로 검증만 할 수 있다.

## 파일

| 파일 | 하는 일 |
|---|---|
| `db_setup.sql` | 상담사 · 상담 · 상담 문서 등 기본 표, 벡터 색인 (HNSW) |
| `02_setup_tedicard_tables.sql` | 카드 상품 · 서비스 안내 · 공지 표 |
| `03_setup_keyword_dictionary.sql` | 키워드 사전과 동의어 표 |
| `07` · `07a` · `10` ~ `14` SQL | 고객 · 고객 유형 · 교육 시뮬레이션 · 감사 기록 · 화면 연동 칸 |
| `99_verify_db_schema.sql` | 표와 색인이 다 있는지 확인 |
| `02_generate_embeddings_hana.py` | 상담 본문 임베딩. 100건마다 저장하고 끊기면 `--resume` 으로 이어 간다 |
| `08_generate_customers_data.py` | 가상 고객 2,500명 만들기 |
| `modules/` | 위 두 실행 파일이 차례로 부르는 적재 · 보정 · 통계 · 검증 모듈 |

## 자료

실제 적재에 쓴 자료는 이 저장소에 없다. 필요한 파일 이름과 형식은 [`../data/README.md`](../data/README.md) 에 있다.
