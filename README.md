# ecommerce-data-platform

Module **AI-Native Data Engineering – Data Engineering Foundation** (repo dùng xuyên suốt 8 buổi).

```
SOURCES (CSV/JSON/API) -> RAW -> STAGING -> CORE (PostgreSQL OLTP) -> MART -> ANALYTICS
```

## Tiến độ

| Buổi | Nội dung | Trạng thái | Minh chứng |
|---|---|---|---|
| Session 01 – Lab | OLTP 6 bảng theo data contract ([`labs/session_01.md`](labs/session_01.md)) | ✅ | [`docs/evidence/lab01/`](docs/evidence/lab01/README.md) |
| Session 02 – Dataset seed | 1k customers · 500 products · 5k orders · 12,717 items · 4,517 payments | ✅ | [`docs/evidence/session02/`](docs/evidence/session02/README.md) |
| Session 02 – Lab 2 | 10 business questions (SELECT / GROUP BY / JOIN / đối soát) | ✅ | [`reports/session02_business_questions.md`](reports/session02_business_questions.md) |
| Session 01 – Bài tập MD01-B1 | Thiết kế 7 bảng, setup, reflection | ✅ (tag `session-01-homework`) | [`docs/evidence/README.md`](docs/evidence/README.md) |

## Cấu trúc repository

```
ecommerce-data-platform/
├── labs/session_01.md              # Đề lab buổi 1
├── HUONG_DAN_GIAO_LAB.md           # Hướng dẫn giao/nộp lab
├── docs/
│   ├── business_requirements.md    # Requirement, entity, business rule
│   ├── data_contract.md            # Quy ước ID / TIME / MONEY / STATUS / AUDIT
│   ├── reflection_01.md            # Reflection bài tập 01
│   └── evidence/                   # Minh chứng (lab01/ + bài tập 01-*)
├── database/
│   ├── ecommerce_oltp.dbml         # ERD Lab 1 (6 bảng, dbdiagram.io)
│   └── homework/                   # ERD bài tập (7 bảng)
├── sql/
│   ├── README.md                   # Hướng dẫn chạy scripts
│   └── student/
│       ├── 01_create_oltp.sql      # Lab 1: DDL 6 bảng + constraint + index
│       ├── 01_test_constraints.sql # Lab 1: 14 bản ghi sai phải bị từ chối
│       ├── 02_schema_update.sql    # Session 02: timezone + orders.order_total
│       ├── 02_load_seed.sql        # Session 02: nạp data/seed/*.csv
│       ├── 02_validate_seed.sql    # Session 02: kiểm tra + đối soát seed
│       ├── 02_business_questions.sql # Session 02: Lab 2 - 10 business questions
│       └── homework/               # Bài tập MD01-B1 (7 bảng)
├── data/
│   ├── seed/                       # Dataset seed (CSV) - xem data/seed/README.md
│   └── raw/  staging/  reject/
├── src/generate_seed.py            # Sinh dataset seed (deterministic)
├── reports/session02_business_questions.md  # Kết quả Lab 2
├── metadata/  logs/  tests/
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

Session 02 – nạp dataset seed:

```bash
docker compose exec postgres psql -U de_user -d ecommerce -f /sql/student/02_schema_update.sql
docker compose exec postgres psql -U de_user -d ecommerce -f /sql/student/02_load_seed.sql
docker compose exec postgres psql -U de_user -d ecommerce -f /sql/student/02_validate_seed.sql
```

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
