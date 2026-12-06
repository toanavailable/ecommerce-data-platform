# sql/ – Hướng dẫn chạy scripts

## Cấu trúc

| File | Vai trò |
|---|---|
| `student/01_create_oltp.sql` | **Lab 1**: tạo schema `core` + 6 bảng theo data contract (PK, FK, UNIQUE, CHECK, trigger, index). Cuối file có các câu SELECT kiểm tra |
| `student/01_test_constraints.sql` | **Lab 1**: 14 bản ghi sai → phải bị từ chối (chạy trong transaction, tự ROLLBACK) |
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

Kỳ vọng: dữ liệu hợp lệ insert được; 14 TEST đều báo `ERROR` (`violates check / foreign key /
unique / not-null constraint`, hoặc lỗi từ trigger `payment_date`); sau ROLLBACK mọi bảng 0 dòng.

Nhanh trong DBeaver / psql:

```sql
SELECT table_name FROM information_schema.tables WHERE table_schema = 'core' ORDER BY 1;
```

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
