# Thiết kế Sales Data Mart (Lab 4)

- SQL: [`sql/student/04_data_mart.sql`](../sql/student/04_data_mart.sql)
- ERD (dbdiagram.io): [`database/sales_mart.dbml`](../database/sales_mart.dbml)

## 1. Process và grain

| Bước | Quyết định |
|---|---|
| Process | Sales: một sản phẩm xuất hiện trong một đơn hàng |
| Grain | **1 dòng `fact_sales` = 1 `order_item`** |
| Dimensions | Ngày đặt hàng, customer, product (kèm category), payment method, order status |
| Facts | `quantity`, `gross_amount`, `discount_amount`, `net_amount` (cộng dồn được); `unit_price` (không cộng dồn) |

Một đơn có 3 item sẽ có 3 dòng fact, nên số đơn phải tính bằng `COUNT(DISTINCT order_id)`.

## 2. Star schema

```mermaid
erDiagram
    dim_date           ||--o{ fact_sales : date_key
    dim_customer       ||--o{ fact_sales : customer_sk
    dim_product        ||--o{ fact_sales : product_sk
    dim_payment_method ||--o{ fact_sales : payment_method_sk
    dim_order_status   ||--o{ fact_sales : order_status_sk

    fact_sales {
        bigint sales_key PK
        varchar order_item_id UK
        varchar order_id
        int date_key FK
        bigint customer_sk FK
        bigint product_sk FK
        bigint payment_method_sk FK
        bigint order_status_sk FK
        int quantity
        numeric unit_price
        numeric gross_amount
        numeric discount_amount
        numeric net_amount
    }
    dim_date {
        int date_key PK
        date full_date UK
        smallint day_num
        smallint month_num
        smallint quarter_num
        smallint year_num
        smallint day_of_week
        boolean is_weekend
    }
    dim_customer {
        bigint customer_sk PK
        varchar customer_id UK
        varchar full_name
        varchar city
        varchar customer_segment
        varchar customer_status
    }
    dim_product {
        bigint product_sk PK
        varchar product_id UK
        varchar product_name
        varchar category_id
        varchar category_name
    }
    dim_payment_method {
        bigint payment_method_sk PK
        varchar payment_method UK
    }
    dim_order_status {
        bigint order_status_sk PK
        varchar order_status UK
    }
```

## 3. Nguồn của từng cột trong fact

| Cột | Nguồn |
|---|---|
| `order_item_id`, `order_id`, `quantity`, `unit_price`, `discount_amount` | `core.order_items` (`unit_price` là giá tại lúc mua, không phải giá hiện tại của product) |
| `gross_amount` | `quantity * unit_price` |
| `net_amount` | `gross_amount - discount_amount` |
| `date_key` | `core.orders.order_date`, lấy ngày theo giờ Việt Nam |
| `customer_sk`, `order_status_sk` | `core.orders` → dimension |
| `product_sk` | `core.order_items.product_id` → dimension |
| `payment_method_sk` | Payment **gần nhất** của đơn; đơn chưa có payment → `unknown` |

## 4. Định nghĩa KPI

| KPI | Công thức |
|---|---|
| Revenue | `SUM(net_amount)` của đơn `completed` |
| Orders | `COUNT(DISTINCT order_id)` của đơn `completed` |
| AOV | Revenue / Orders |

Fact giữ mọi trạng thái đơn, nên truy vấn revenue **phải lọc** `order_status = 'completed'`.

## 5. Quyết định thiết kế

- **Khóa dimension đều `NOT NULL`**, chặt hơn DDL mẫu trong slide. Thiếu dimension thì load báo lỗi, không âm thầm mất dòng.
- **SCD Type 1:** mart chỉ giữ trạng thái hiện tại. Khách đổi thành phố thì doanh thu cũ cũng tính cho thành phố mới.
- **Không đưa email, phone vào mart** vì không cần cho phân tích.
- **`payment_method` không cho biết đã thu tiền hay chưa.** Trạng thái thanh toán nằm ở `core.payments`.
- **Có lưu `unit_price` trong fact** để xem giá bán từng dòng mà không phải quay lại OLTP. Đây là fact không cộng dồn: giá trung bình phải tính `SUM(gross_amount) / SUM(quantity)`, không `SUM(unit_price)`. CHECK `gross_amount = quantity * unit_price` giữ các cột nhất quán.
- **`dim_date` có lịch 2025–2027.** Đơn ngoài khoảng này làm load dừng; khi đó cần nới khoảng ngày trong script.

## 6. Refresh

Chạy lại `04_data_mart.sql` là refresh, theo thứ tự `dim_date` → `dim_customer` → `dim_product` → dimension nhỏ → `fact_sales`.

- Phần load nằm trong một transaction: lỗi giữa chừng thì mart giữ dữ liệu của lần load trước.
- Dòng mới được thêm, dòng thay đổi được cập nhật, surrogate key giữ nguyên. Item bị xóa ở nguồn cũng bị xóa khỏi fact.
- Đối soát chạy **sau** khi load đã commit. Nếu có FAIL, script trả exit code khác 0 nhưng mart đã chứa dữ liệu mới.
