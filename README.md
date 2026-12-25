# ecommerce-data-platform

Module **AI-Native Data Engineering – Data Engineering Foundation** (repo dùng xuyên suốt 8 buổi).

```
SOURCES (CSV/JSON/API) -> RAW -> STAGING -> CORE (PostgreSQL OLTP) -> MART -> ANALYTICS
```

## Tiến độ

| Buổi | Nội dung | Trạng thái | Minh chứng |
|---|---|---|---|
| Session 01 – Lab | OLTP 6 bảng theo data contract ([`labs/session_01.md`](labs/session_01.md)) | ✅ | [`docs/evidence/lab01/`](docs/evidence/lab01/README.md) |
| Session 02 – Lab 2 | Seed chính thức + SELECT/WHERE/NULL + GROUP BY/HAVING + 10 business questions + đối soát ([`labs/session_02.md`](labs/session_02.md)) | ✅ | [`docs/evidence/session02/`](docs/evidence/session02/README.md), [`reports/session02_business_questions.md`](reports/session02_business_questions.md) |
| Session 03 – Lab 3 | CTE, window functions, running total, LAG/LEAD, RFM, cohort, daily KPI ([`labs/session_03.md`](labs/session_03.md)) | ✅ | [`docs/evidence/session03/`](docs/evidence/session03/README.md), [`reports/session03_customer_analytics.md`](reports/session03_customer_analytics.md) |
| Session 04 – Lab 4 | Sales Data Mart: star schema, load, KPI, đối soát OLTP ↔ mart ([`labs/session_04.md`](labs/session_04.md)) | ✅ | [`docs/evidence/session04/`](docs/evidence/session04/README.md), [`docs/data_mart_design.md`](docs/data_mart_design.md), [`reports/session04_sales_mart.md`](reports/session04_sales_mart.md) |
| Session 05 – Lab 5 | Python: đọc CSV/JSON, profiling, normalize, config `.env`, logging ([`labs/session_05.md`](labs/session_05.md)) | ✅ | [`docs/evidence/session05/`](docs/evidence/session05/README.md), [`reports/session05_profile.csv`](reports/session05_profile.csv) |
| Session 06 – Lab 6 | REST API: retry, pagination, RAW first, upsert idempotent, watermark ([`labs/session_06.md`](labs/session_06.md)) | ✅ | [`docs/evidence/session06/`](docs/evidence/session06/README.md), [`metadata/pipeline_state.json`](metadata/pipeline_state.json) |
| Session 07 – Lab 7 | Data Quality: schema, business rules, cross-table integrity, duplicate PK quarantine, valid/reject split, DQ report ([`labs/session_07.md`](labs/session_07.md)) | ✅ | [`docs/evidence/session07/`](docs/evidence/session07/README.md), [`reports/dq/`](reports/dq/) |
| Session 01 – Bài tập MD01-B1 | Thiết kế 7 bảng, setup, reflection | ✅ (tag `session-01-homework`) | [`docs/evidence/README.md`](docs/evidence/README.md) |

## Cấu trúc repository

```
ecommerce-data-platform/
├── labs/session_01.md … session_06.md  # Đề lab từng buổi
├── HUONG_DAN_GIAO_LAB.md           # Hướng dẫn giao/nộp lab (bản mới nhất)
├── scripts/bootstrap.sh            # (khóa học) reset core + chạy 01_create_oltp.sql + nạp seed
├── docs/
│   ├── business_requirements.md    # Requirement, entity, business rule
│   ├── data_contract.md            # Quy ước ID / TIME / MONEY / STATUS / AUDIT
│   ├── data_mart_design.md         # Lab 4: process, grain, star schema, quyết định thiết kế
│   ├── reflection_01.md            # Reflection bài tập 01
│   └── evidence/                   # Minh chứng (lab01/, session02/ … session04/, bài tập 01-*)
├── database/
│   ├── ecommerce_oltp.dbml         # ERD OLTP (6 bảng, dbdiagram.io)
│   ├── sales_mart.dbml             # ERD Sales Data Mart (Lab 4)
│   └── homework/                   # ERD bài tập (7 bảng)
├── sql/
│   ├── README.md                   # Hướng dẫn chạy scripts
│   └── student/
│       ├── 01_create_oltp.sql      # DDL 6 bảng + constraint + index (bootstrap.sh dùng file này)
│       ├── 01_test_constraints.sql # Lab 1: 16 bản ghi sai phải bị từ chối (chạy trên DB trống)
│       ├── 02_validate_seed.sql    # Lab 2 bước 1: kiểm tra số dòng sau khi nạp seed
│       ├── 02_select_aggregate.sql # Lab 2 bước 2-3: SELECT/WHERE/NULL/ORDER BY, GROUP BY/HAVING
│       ├── 02_exercises_basic.sql  # Lab 2 bước 4: 10 business questions (TODO 1-10)
│       ├── 02_reconciliation.sql   # Lab 2 bước 5: đối soát kết quả
│       ├── 03_exercises_advanced.sql # Lab 3: CTE, window, RFM, cohort, daily KPI + đối soát
│       ├── 04_data_mart.sql        # Lab 4: DDL + load/refresh mart + KPI + đối soát
│       └── homework/               # Bài tập MD01-B1 (7 bảng)
├── data/
│   ├── seed/                       # Seed chính thức của khóa học (lab_02.zip)
│   ├── incremental/day_2026-07-01/ # Batch file ngày 01/07 (lab_05.zip), chỉ đọc
│   ├── dirty/day_2026-07-02/       # Batch bẩn ngày 02/07 (lab_07.zip), chỉ đọc
│   └── raw/  staging/  reject/     # raw/<run_id>/ (Lab 6), staging/ (Lab 5), reject/<run_id>/ (Lab 7); không commit
├── reports/                        # Kết quả + nhận xét Lab 2, 3, 4; profile Lab 5; dq/ DQ report từng run (Lab 7)
├── src/                            # Python pipeline (Buổi 5–8), copy từ starter/src
│   ├── config.py                   # Lab 5: đọc .env, đường dẫn, không hard-code secret
│   ├── logger.py                   # Lab 5: log console + logs/pipeline.log
│   ├── extract_files.py            # Lab 5: đọc CSV/JSON, profile
│   ├── transform.py                # Lab 5: normalize text/email/enum/numeric/datetime
│   ├── ingest_files.py             # Lab 5: chạy cả batch -> data/staging + report
│   ├── api_client.py               # Lab 6: API key, timeout (connect/read), retry có giới hạn + Retry-After, pagination
│   ├── load_postgres.py            # Lab 6: upsert ON CONFLICT ... DO UPDATE (idempotent)
│   ├── state.py                    # Lab 6: watermark metadata/pipeline_state.json
│   ├── ingest_api.py               # Lab 6: API -> RAW -> normalize -> upsert core -> watermark
│   ├── validators/                 # Lab 7: schema_validator, business_validator, integrity_validator, common
│   ├── quality_report.py           # Lab 7: DQ report + invariant Input = Valid + Rejected
│   ├── validate_batch.py           # Lab 7: validate -> reject/<run_id>/ -> upsert valid -> reports/dq/
│   └── …                           # refresh_mart, pipeline (Buổi 8, còn TODO)
├── mock_api/                       # Mock REST API của khóa học (lab_06.zip)
├── starter/src/                    # Code khởi đầu của khóa học (giữ nguyên để đối chiếu)
├── tests/                          # pytest Lab 5, 6, 7 (+ test_validators_public.py của đề)
├── metadata/pipeline_state.json   # Lab 6: watermark từng resource
├── logs/
├── docker-compose.yml              # postgres:16 (ecommerce-postgres) + mock-api (các buổi sau)
├── requirements.txt
└── .env.example
```

## Chạy nhanh (Lab 1)

```bash
cp .env.example .env
docker compose up -d postgres                       # buổi 1 chỉ cần postgres
docker compose ps                                   # ecommerce-postgres: Up (healthy)
docker compose exec postgres psql -U de_user -d ecommerce -v ON_ERROR_STOP=1 -f /sql/student/01_create_oltp.sql
docker compose exec postgres psql -U de_user -d ecommerce -f /sql/student/01_test_constraints.sql
```

Lab 2 (Git Bash):

```bash
bash scripts/bootstrap.sh                           # reset core + DDL + nạp seed (COPY 20/1000/500/5000/12717/4517)
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/02_validate_seed.sql
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/02_select_aggregate.sql
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/02_exercises_basic.sql
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/02_reconciliation.sql
```

Lab 3 (cần seed đã nạp ở Lab 2):

```bash
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/03_exercises_advanced.sql
```

Lab 4 (cần seed đã nạp ở Lab 2; chạy lại = refresh mart):

```bash
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/04_data_mart.sql
```

Lab 5 (Python, không cần database):

```bash
python -m venv .venv
source .venv/Scripts/activate          # Windows Git Bash; PowerShell: .venv\Scripts\Activate.ps1; Linux/macOS: .venv/bin/activate
pip install -r requirements.txt
python -m src.ingest_files              # đọc data/incremental/day_2026-07-01 -> data/staging, log ở logs/pipeline.log
python -m pytest -q                     # 67 test (Lab 5 + Lab 6 + Lab 7)
```

Lab 6 (cần postgres + mock-api; nạp batch API ngày 01/07 vào core):

```bash
docker compose up -d --build postgres mock-api
python -m src.ingest_api                # full: API -> data/raw/<run_id>/ -> upsert core -> metadata/pipeline_state.json
python -m src.ingest_api                # chạy lại: 0 insert, 0 update
python -m src.ingest_api --incremental  # chỉ record có updated_at > watermark
```

Lab 7 (cần postgres có seed + batch 01/07 của Lab 6):

```bash
docker compose up -d postgres
python -m src.validate_batch --no-load  # chỉ validate: data/reject/<run_id>/ + reports/dq/
python -m src.validate_batch            # validate + upsert phần valid vào core
python -m pytest -q tests/test_validators_public.py
```

> Sau Lab 6, core có thêm dữ liệu ngày 01/07 (orders 5,600). Muốn quay về đúng seed của Lab 2–4: `bash scripts/bootstrap.sh`.

> Windows Git Bash: thêm `MSYS_NO_PATHCONV=1` trước lệnh. Chi tiết: [sql/README.md](sql/README.md).

**DBeaver:** Host `localhost` · Port `5432` · Database `ecommerce` · User `de_user` / Password `de_password`.

## Thiết kế Lab 1 (6 bảng, schema `core`)

| Bảng | PK | FK | Ràng buộc chính |
|---|---|---|---|
| `categories` | `category_id` (`CAT001`) | – | `category_name` UNIQUE |
| `customers` | `customer_id` (`CUS000001`) | – | `email` UNIQUE + đúng định dạng, `status` active/inactive |
| `products` | `product_id` (`PRD000001`) | `category_id → categories` | `unit_price`, `cost_price ≥ 0` |
| `orders` | `order_id` (`ORD000001`) | `customer_id → customers` | `status` 5 giá trị, `channel` web/mobile_app/social |
| `order_items` | `order_item_id` (`ITM00000001`) | `order_id → orders`, `product_id → products` | `quantity > 0`, `0 ≤ discount ≤ quantity × unit_price` |
| `payments` | `payment_id` (`PAY000001`) | `order_id → orders` | `amount ≥ 0`, method/status theo danh mục, `payment_date ≥ order_date` (trigger) |

Theo data contract: ID `VARCHAR` mã nghiệp vụ, tiền `NUMERIC(14,2)`, thời gian `TIMESTAMPTZ`,
mọi bảng có `source_system, ingested_at, created_at, updated_at`.

ERD: [docs/evidence/lab01/lab01-erd.png](docs/evidence/lab01/lab01-erd.png)
