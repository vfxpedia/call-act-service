# 적재 자료

원본 자료는 재배포할 수 없을 수 있어 담지 않았다. `samples/` 의 파일은 칸 이름과 구조를 보여 주려고 지어낸 예시다. 실제로 적재하려면 같은 형식의 파일을 아래 자리에 둔다.

| 파일 | 둘 자리 | 내용 | 프로젝트에서 쓴 건수 |
|---|---|---|---:|
| `hana_rdb_metadata.json` | `hana/` | 상담 기본 정보 | 6,533 |
| `hana_vectordb_with_embeddings.json` | `hana/` | 비식별 처리한 상담 본문과 임베딩 | 6,533 |
| `teddycard_service_guides_with_embeddings.json` | `teddycard/` | 약관 · 이용 안내 · FAQ | 1,273 |
| `teddycard_card_products_with_embeddings.json` | `teddycard/` | 카드 상품 | 398 |
| `teddycard_notices_with_embeddings.json` | `teddycard/` | 공지 | 52 |
| `keywords_dict_v2_with_patterns.json` | `teddycard/`, `app/rag/vocab/` | 키워드 사전 | 1,157 |
| `employeesData.json` | 이 폴더 | 가상 상담사 | 70 |
| `customersData.json` | 이 폴더 | 가상 고객. `08_generate_customers_data.py` 로 만든다 | 2,500 |

`embedding` 은 1,536개 숫자다. 예시에는 빈 배열로 두었으므로 예시 파일을 그대로 적재할 수는 없다.

상담 자료는 AI허브에서 받은 하나카드 상담 데이터, 약관 · 카드 · 안내 문서는 카드사 누리집의 공개 문서다.
