# Lab 01 – Kết quả kiểm chứng

Đề: [`labs/session_01.md`](../../../labs/session_01.md) · Theo:
[`docs/business_requirements.md`](../../business_requirements.md) +
[`docs/data_contract.md`](../../data_contract.md)

## 1. Môi trường

- `docker compose up -d postgres` → container `ecommerce-postgres` (postgres:16) **Up (healthy)**:
  [`lab01-docker-ps.png`](lab01-docker-ps.png), [`lab01-docker-ps.txt`](lab01-docker-ps.txt)
- DBeaver kết nối `localhost:5432 / ecommerce / de_user` theo `.env.example`, thấy
  `core › Tables` đủ 6 bảng và chạy SQL kiểm tra: [`lab01-dbeaver.png`](lab01-dbeaver.png)

## 2. ERD

- Thiết kế: [`database/ecommerce_oltp.dbml`](../../../database/ecommerce_oltp.dbml)
- Ảnh (sinh từ schema thật trong DB): [`lab01-erd.png`](lab01-erd.png)

## 3. DDL – `sql/student/01_create_oltp.sql`

Chạy trên database trống (0 bảng trong `core`), log: [`lab01-ddl-run.txt`](lab01-ddl-run.txt)

| Kiểm tra | Kết quả |
|---|---|
| Số bảng trong `core` | **6**: categories, customers, order_items, orders, payments, products |
| Primary key | 6/6 bảng |
| Foreign key | **5**: products→categories, orders→customers, order_items→orders, order_items→products, payments→orders |
| UNIQUE | `customers.email`, `categories.category_name` (+ 6 PK) |
| CHECK | 25 (định dạng ID, enum status/method/channel, giá/số lượng/discount, `updated_at >= created_at`) |
| Trigger | `payment_date >= order_date` (rule 7, liên bảng) |
| Index | 12 index thêm: 5 cột FK, `order_date`, `payment_date`, 5 × `updated_at` (incremental load) |
| Exit code | 0, không có `ERROR` |

Chạy lại lần 2 (rerun): chỉ `NOTICE ... already exists, skipping`, vẫn 6 bảng, exit 0 →
[`lab01-ddl-rerun.txt`](lab01-ddl-rerun.txt)

> Hai log DDL, ảnh ERD và số liệu ở mục 3 là trạng thái lúc nộp Lab 1. Schema sau đó được bổ sung ở Lab 2
> (`parent_category_id`, `shipping_city`, `order_total`) và sau khi đối chiếu đáp án (`customer_segment` và
> `order_total` bắt buộc nhập, index `orders.status`). Log tạo schema hiện tại:
> [`session02/02-bootstrap.txt`](../session02/02-bootstrap.txt).

## 4. Bản ghi sai bị constraint từ chối – `sql/student/01_test_constraints.sql`

Chạy trong transaction, `ROLLBACK` ở cuối (Lab 1 không nạp seed data → các bảng vẫn 0 dòng).
Log: [`lab01-constraint-test.txt`](lab01-constraint-test.txt)

| # | Bản ghi sai | Bị chặn bởi |
|---|---|---|
| 01 | `quantity = 0` | `ck_order_items_quantity` |
| 02 | discount > quantity × unit_price | `ck_order_items_discount` |
| 03 | `unit_price = -1` | `ck_products_unit_price` |
| 04 | order status `delivered` | `ck_orders_status` |
| 05 | payment status `done` | `ck_payments_status` |
| 06 | payment amount âm | `ck_payments_amount` |
| 07 | `payment_date` < `order_date` | trigger `trg_payments_date_not_before_order` |
| 08 | payment cho order không tồn tại | `fk_payments_order` |
| 09 | order cho customer không tồn tại | `fk_orders_customer` |
| 10 | email trùng | `uq_customers_email` |
| 11 | `customer_id` trùng | `pk_customers` |
| 12 | `CAT0001` sai định dạng | `ck_categories_id_format` |
| 13 | email `not-an-email` | `ck_customers_email_format` |
| 14 | order thiếu `channel` | NOT NULL |
| 15 | order thiếu `order_total` | NOT NULL |
| 16 | customer thiếu `customer_segment` | NOT NULL |

**16/16 bị từ chối**; bộ dữ liệu hợp lệ (1 dòng mỗi bảng) insert thành công trước đó.
