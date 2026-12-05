# sql/ – Hướng dẫn chạy scripts

## Cấu trúc

| File | Vai trò |
|---|---|
| `student/01_create_oltp.sql` | DDL tạo 7 bảng OLTP trong schema `core` (+ phần **Session 01 Bonus**: CHECK, DEFAULT) |
| `student/verify_schema.sql` | Kiểm tra sau khi tạo: version, database, 7 bảng, PK, FK, CHECK |
| `student/test_constraints.sql` | Thử insert dữ liệu sai → phải bị chặn (chạy trong transaction, tự ROLLBACK) |

## Thứ tự chạy

### Bước 1 – Tạo database (PostgreSQL 16 trong Docker)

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

Kết quả đúng: 7 dòng `CREATE TABLE`, không có `ERROR`. Script idempotent
(`CREATE TABLE IF NOT EXISTS`, `ON CONFLICT`, `DROP CONSTRAINT IF EXISTS`) nên chạy lại không lỗi.

### Bước 3 – Verify

```bash
docker compose exec postgres psql -U de_user -d ecommerce -f /sql/student/verify_schema.sql
docker compose exec postgres psql -U de_user -d ecommerce -f /sql/student/test_constraints.sql
```

Kỳ vọng:
- `current_database()` = `ecommerce`, version `PostgreSQL 16.x`
- 7 bảng: `categories, customers, order_items, order_status, orders, payments, products`
- 7 FK, mỗi bảng có PK
- `test_constraints.sql`: 9 câu vi phạm đều báo `violates ... constraint`, dữ liệu hợp lệ insert được

Nhanh trong DBeaver / psql:

```sql
SELECT version();
SELECT current_database();
SELECT table_name FROM information_schema.tables WHERE table_schema = 'core';
```

### Làm lại từ đầu (xóa sạch dữ liệu)

```bash
docker compose down -v      # -v xóa volume -> database trống
docker compose up -d postgres
```

## Quan hệ giữa các bảng

```
customers    1 ──< N  orders        orders.customer_id      -> customers.customer_id
order_status 1 ──< N  orders        orders.order_status_id  -> order_status.order_status_id
orders       1 ──< N  order_items   order_items.order_id    -> orders.order_id
products     1 ──< N  order_items   order_items.product_id  -> products.product_id
orders       1 ──< N  payments      payments.order_id       -> orders.order_id
categories   1 ──< N  products      products.category_id    -> categories.category_id
categories   1 ──< N  categories    categories.parent_category_id -> categories.category_id
```

- **Bảng cha** (`customers`, `order_status`, `categories`, `products`, `orders`) phải có dữ liệu trước,
  **bảng con** mới insert được → script tạo bảng theo đúng thứ tự cha → con.
- `order_items` là bảng trung gian tách quan hệ N–M giữa `orders` và `products`.
- Chi tiết ý nghĩa từng FK: comment trong `student/01_create_oltp.sql`.

## Lỗi thường gặp

| Lỗi | Cách xử lý |
|---|---|
| `relation "core.customers" does not exist` | Chưa chạy bước 2 |
| `violates foreign key constraint` | Insert bảng con trước bảng cha, hoặc ID cha không tồn tại |
| Port 5432 bị chiếm | `lsof -i :5432` (Windows: `netstat -ano \| findstr 5432`), đổi `POSTGRES_PORT` trong `.env` |
| `could not translate host name` / không kết nối được | `docker compose ps` kiểm tra container đang chạy, `docker compose restart postgres` |
