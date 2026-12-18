# sql/ – Hướng dẫn chạy scripts

## Cấu trúc

| File | Vai trò |
|---|---|
| `student/01_create_oltp.sql` | **Lab 1**: tạo schema `core` + 6 bảng theo data contract (PK, FK, UNIQUE, CHECK, trigger, index). Cuối file có các câu SELECT kiểm tra |
| `student/01_test_constraints.sql` | **Lab 1**: 16 bản ghi sai → phải bị từ chối (chạy trong transaction, tự ROLLBACK) |
| `student/02_validate_seed.sql` | **Lab 2 bước 1**: số dòng sau khi nạp seed + toàn vẹn |
| `student/02_select_aggregate.sql` | **Lab 2 bước 2–3**: SELECT/WHERE/NULL/ORDER BY, Aggregate/GROUP BY/HAVING |
| `student/02_exercises_basic.sql` | **Lab 2 bước 4**: 10 business questions (TODO 1–10 của khóa học), mỗi câu có validate |
| `student/02_reconciliation.sql` | **Lab 2 bước 5**: đối soát kết quả 10 câu với baseline |
| `student/03_exercises_advanced.sql` | **Lab 3**: báo cáo CTE, running revenue, DENSE_RANK, RFM, cohort, LAG/LEAD, daily KPI; đối soát ở cuối file |
| `student/04_data_mart.sql` | **Lab 4**: tạo schema `mart` (5 dimension + `fact_sales`), load/refresh, KPI, 5 nhóm đối soát OLTP ↔ mart |
| `student/homework/01_create_oltp_7tables.sql` | Bài tập MD01-B1: thiết kế 7 bảng (ID INT + `order_status`) |
| `student/homework/verify_schema.sql`, `test_constraints.sql` | Kiểm tra cho bản 7 bảng (chạy trên DB riêng, không chạy chung với Lab 1) |

## Thứ tự chạy (Lab 1)

### Bước 1 – Khởi động PostgreSQL 16

Database `ecommerce` được tạo tự động khi container khởi động lần đầu
(biến `POSTGRES_DB` trong `docker-compose.yml`).

```bash
cp .env.example .env            # lần đầu
docker compose up -d postgres
docker compose ps               # chờ STATUS = Up (healthy)
```

### Bước 2 – Chạy `01_create_oltp.sql`

Cách A – psql trong container (thư mục `sql/` được mount vào `/sql`):

```bash
docker compose exec postgres psql -U de_user -d ecommerce -v ON_ERROR_STOP=1 \
  -f /sql/student/01_create_oltp.sql
```

> Windows Git Bash: thêm `MSYS_NO_PATHCONV=1` trước lệnh để `/sql/...` không bị đổi đường dẫn.

Cách B – DBeaver: kết nối `localhost:5432 / ecommerce / de_user / de_password`
→ mở file `01_create_oltp.sql` → **Execute SQL Script** (`Alt + X`).

Kết quả đúng: 6 dòng `CREATE TABLE`, không có `ERROR`, cuối script `table_count = 6` và 5 FK.
Script idempotent (`IF NOT EXISTS`, `CREATE OR REPLACE`) nên chạy lại không lỗi.

### Bước 3 – Kiểm chứng constraint

```bash
docker compose exec postgres psql -U de_user -d ecommerce -f /sql/student/01_test_constraints.sql
```

Kỳ vọng: dữ liệu hợp lệ insert được; 16 TEST đều báo `ERROR` (`violates check / foreign key /
unique / not-null constraint`, hoặc lỗi từ trigger `payment_date`); sau ROLLBACK mọi bảng 0 dòng.

Nhanh trong DBeaver / psql:

```sql
SELECT table_name FROM information_schema.tables WHERE table_schema = 'core' ORDER BY 1;
```

## Lab 2 (Session 02)

Seed chính thức nằm ở `data/seed/*.csv` (từ `lab_02.zip`: 20 categories · 1,000 customers ·
500 products · 5,000 orders · 12,717 order_items · 4,517 payments). Script của khóa học
`scripts/bootstrap.sh` **DROP schema core**, chạy lại `01_create_oltp.sql` rồi `\copy` seed.
Vì vậy `01_create_oltp.sql` có thêm `categories.parent_category_id`, `orders.shipping_city`,
`orders.order_total` để khớp seed.

```bash
bash scripts/bootstrap.sh       # Git Bash. Kỳ vọng: COPY 20 / 1000 / 500 / 5000 / 12717 / 4517
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/02_validate_seed.sql     # bước 1
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/02_select_aggregate.sql  # bước 2-3
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/02_exercises_basic.sql   # bước 4
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/02_reconciliation.sql    # bước 5
```

Kỳ vọng: không có `ERROR`; mọi dòng `result` = `PASS`. Log đã chạy: `docs/evidence/session02/`.

> `01_test_constraints.sql` dành cho schema **trống** (Lab 1): khi đã nạp seed, dòng hợp lệ `CAT001`
> trùng PK với seed nên các test phía sau không còn ý nghĩa.

## Lab 3 (Session 03)

Cần seed đã nạp (`scripts/bootstrap.sh`):

```bash
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/03_exercises_advanced.sql
```

Kỳ vọng: 27 dòng `PASS` ở cuối. Script chỉ tạo `TEMP VIEW`, không thay đổi schema `core`.
Các lệnh `\echo`, `\set`, `\pset` chỉ chạy được trong psql; nếu dùng DBeaver thì chọn và chạy từng câu SQL.

## Lab 4 (Session 04)

Cần seed đã nạp (`scripts/bootstrap.sh`):

```bash
docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/04_data_mart.sql
```

Kỳ vọng: 15 dòng `PASS` ở cuối. Chạy lại file này để refresh mart; nếu có đối soát FAIL, script trả exit code khác 0.
`bootstrap.sh` xóa cả schema `mart`, nên sau khi bootstrap phải chạy lại file này.

### Làm lại từ đầu (xóa sạch dữ liệu)

```bash
docker compose down -v      # -v xóa volume -> database trống
docker compose up -d postgres
```

## Quan hệ giữa các bảng

```
categories 1 ──< N products     products.category_id   -> categories.category_id
customers  1 ──< N orders       orders.customer_id     -> customers.customer_id
orders     1 ──< N order_items  order_items.order_id   -> orders.order_id
products   1 ──< N order_items  order_items.product_id -> products.product_id
orders     1 ──< N payments     payments.order_id      -> orders.order_id
```

- Bảng cha (`categories`, `customers`, `products`, `orders`) phải có dữ liệu trước, bảng con mới insert được.
- `order_items` tách quan hệ N–M giữa `orders` và `products`.

## Lỗi thường gặp

| Lỗi | Cách xử lý |
|---|---|
| `relation "core.customers" does not exist` | Chưa chạy bước 2 |
| `violates foreign key constraint` | Insert bảng con trước bảng cha, hoặc ID cha không tồn tại |
| Port 5432 bị chiếm | Windows: `netstat -ano \| findstr 5432`, đổi `POSTGRES_PORT` trong `.env` |
| `could not translate host name` / không kết nối được | `docker compose ps` kiểm tra container, `docker compose restart postgres` |
