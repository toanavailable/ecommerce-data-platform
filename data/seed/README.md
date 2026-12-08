# Seed data (Lab 2)

Dữ liệu chính thức của khóa học, lấy từ `lab_02.zip` (giữ nguyên, không chỉnh sửa).

| File | Số dòng |
|---|---:|
| `categories.csv` | 20 (5 danh mục gốc + 15 danh mục con, cột `parent_category_id`) |
| `customers.csv` | 1,000 |
| `products.csv` | 500 |
| `orders.csv` | 5,000 (có `shipping_city`, `order_total`) |
| `order_items.csv` | 12,717 |
| `payments.csv` | 4,517 |

Nạp bằng `bash scripts/bootstrap.sh`, kiểm tra bằng `sql/student/02_validate_seed.sql`
(xem [`sql/README.md`](../../sql/README.md)).
