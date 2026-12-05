# Data Contract – v1.0

Thống nhất trước khi viết pipeline. Tên bảng và khóa chính **không đổi giữa các buổi**
nếu chưa cập nhật Data Contract này.

| Hạng mục | Quy ước | PostgreSQL |
|---|---|---|
| ID | Mã dạng `PREFIX` + 6 chữ số | `VARCHAR(12)` + `CHECK` regex |
| TIME | ISO 8601, có timezone | `TIMESTAMPTZ` |
| MONEY | VND | `NUMERIC(14,2)` (không dùng FLOAT) |
| QUANTITY | Số nguyên | `INTEGER` |
| STATUS | Danh mục hữu hạn | `VARCHAR + CHECK` |
| AUDIT | `source_system`, `ingested_at` | `VARCHAR(50)`, `TIMESTAMPTZ` |
| RERUN | Chạy lại không sinh duplicate | PK/UNIQUE + `IF NOT EXISTS` / upsert |

## Prefix ID

| Bảng | Prefix | Ví dụ |
|---|---|---|
| customers | `CUS` | CUS000001 |
| categories | `CAT` | CAT000001 |
| products | `PRD` | PRD000001 |
| orders | `ORD` | ORD000001 |
| order_items | `OIT` | OIT000001 |
| payments | `PAY` | PAY000001 |

## Danh mục trạng thái

| Cột | Giá trị hợp lệ |
|---|---|
| customers.customer_segment | new, regular, vip |
| customers.status | active, inactive |
| products.status | active, inactive, discontinued |
| orders.status | pending, confirmed, shipped, delivered, cancelled, returned |
| orders.channel | web, mobile_app, marketplace, store |
| payments.payment_method | credit_card, bank_transfer, e_wallet, cod |
| payments.payment_status | pending, success, failed, refunded |

## Naming convention

- snake_case, bảng số nhiều (`customers`), PK là `<entity>_id`.
- FK đặt cùng tên với PK được tham chiếu (`orders.customer_id`).
- Schema `core` cho OLTP; các tầng sau: `raw`, `staging`, `mart`.
