# ecommerce-data-platform

Module **AI-Native Data Engineering – Data Engineering Foundation**
Session 01 – Bài tập: Thiết kế Database & Khởi động hệ thống.

```
SOURCES (CSV/JSON/API) -> RAW -> STAGING -> CORE (PostgreSQL OLTP) -> MART -> ANALYTICS
```

## Cấu trúc repository

```
ecommerce-data-platform/
├── docs/
│   ├── business_requirements.md    # Requirement, entity, business rule
│   ├── data_contract.md            # Quy ước ID / TIME / MONEY / STATUS / AUDIT
│   ├── reflection_01.md            # 1.4 Reflection
│   └── evidence/                   # Minh chứng nộp bài (xem evidence/README.md)
├── database/
│   └── ecommerce_oltp.dbml         # ERD dạng DBML (dbdiagram.io)
├── sql/
│   ├── README.md                   # Hướng dẫn chạy scripts theo thứ tự
│   └── student/
│       ├── 01_create_oltp.sql      # DDL 7 bảng + Session 01 Bonus
│       ├── verify_schema.sql       # Kiểm tra PK / FK / CHECK
│       └── test_constraints.sql    # Test dữ liệu vi phạm bị chặn
├── data/{seed,raw,staging,reject}/
├── src/  metadata/  reports/  logs/  tests/
├── docker-compose.yml              # PostgreSQL 16, container ecommerce-postgres
├── requirements.txt
├── .env.example
└── .gitignore
```

## Chạy nhanh

```bash
cp .env.example .env
docker compose up -d postgres
docker compose ps                                   # ecommerce-postgres: Up (healthy)
docker compose exec postgres psql -U de_user -d ecommerce -v ON_ERROR_STOP=1 -f /sql/student/01_create_oltp.sql
docker compose exec postgres psql -U de_user -d ecommerce -f /sql/student/verify_schema.sql
```

Chi tiết: [sql/README.md](sql/README.md).

**DBeaver:** Host `localhost` · Port `5432` · Database `ecommerce` · User `de_user` / Password `de_password`.

## Thiết kế database (7 bảng, schema `core`)

| Bảng | PK | FK | Ghi chú |
|---|---|---|---|
| `order_status` | `order_status_id` | – | Danh mục trạng thái đơn (6 giá trị) |
| `categories` | `category_id` | `parent_category_id → categories` | Danh mục cha – con |
| `customers` | `customer_id` | – | `email` UNIQUE |
| `products` | `product_id` | `category_id → categories` | Giá `NUMERIC(14,2)` |
| `orders` | `order_id` | `customer_id → customers`, `order_status_id → order_status` | `order_date` không ở tương lai |
| `order_items` | `order_item_id` | `order_id → orders`, `product_id → products` | Tách N–M orders/products |
| `payments` | `payment_id` | `order_id → orders` | `amount ≥ 0` |

Kiểu dữ liệu: ID `INTEGER` tự tăng (identity) + mã nghiệp vụ `VARCHAR(12)` UNIQUE (`CUS000001`…),
tiền `NUMERIC(14,2)`, thời gian `TIMESTAMPTZ`, số lượng `INTEGER`.

ERD: [docs/evidence/01-erd.png](docs/evidence/01-erd.png)

## Nộp bài Session 01

| Task | Vị trí |
|---|---|
| 1.1 Setup | `docs/evidence/01-docker-ps.png`, `01-dbeaver.png`, `01-verify-db.txt` |
| 1.2 Schema | `docs/evidence/01-erd.png`, `sql/student/01_create_oltp.sql`, `docs/evidence/01-ddl-log.txt` |
| 1.3 Git | `.gitignore`, commit `session-01: initial schema design`, `docs/evidence/01-git-log.png` |
| 1.4 Reflection | `docs/reflection_01.md` |
| Bonus | Cuối `sql/student/01_create_oltp.sql` (`-- Session 01 Bonus`), `docs/evidence/01-bonus-constraint-test.txt`, `sql/README.md` |
