# Business Requirements – E-commerce Data Platform

> Bài 1 – Tổng quan hệ thống dữ liệu & thiết kế E-commerce Database
> Phiên bản: 1.0

## 1. Bối cảnh

Một công ty thương mại điện tử bán hàng qua nhiều kênh (web, mobile app, marketplace, cửa hàng).
Dữ liệu vận hành (đơn hàng, thanh toán, khách hàng, sản phẩm) hiện nằm rải rác ở nhiều nguồn
(CSV / JSON / REST API). Mục tiêu của khóa học là xây dựng một data platform đưa dữ liệu
từ nguồn đến nơi phân tích được, **có kiểm soát và lặp lại được**.

```
SOURCES (CSV/JSON/API) -> RAW -> STAGING -> CORE (PostgreSQL OLTP) -> MART (Fact/Dim) -> ANALYTICS (KPI/SQL)
```

Bài 1 tập trung vào tầng **CORE**: thiết kế schema OLTP chuẩn hóa trên PostgreSQL 16.

## 2. Vai trò Data Engineer

| Ứng dụng | Data Engineering | Analytics |
|---|---|---|
| Order / Payment / CRM | Thu thập → chuẩn hóa → lưu trữ | BI / KPI / Data Science |

DE chịu trách nhiệm đưa dữ liệu từ hệ thống nguồn đến nơi có thể dùng được,
có kiểm soát và lặp lại được.

## 3. OLTP vs OLAP

| | OLTP (bài này) | OLAP (các bài sau) |
|---|---|---|
| Mục tiêu | Giao dịch vận hành | Phân tích / báo cáo |
| Thao tác | Insert/Update thường xuyên | Read/aggregate lớn |
| Thiết kế | Normalized | Thường denormalized |
| Truy vấn | Ngắn, theo key | Scan, join, group |
| Ví dụ | `orders` | `fact_sales` |

## 4. Business entities

| Entity | Mô tả | Thuộc tính chính |
|---|---|---|
| CUSTOMERS | Hồ sơ khách hàng | segment, city, status |
| CATEGORIES | Danh mục sản phẩm | parent category |
| PRODUCTS | Catalog | category, giá bán, giá vốn, status |
| ORDERS | Đơn hàng | customer, thời gian, status, channel |
| ORDER_ITEMS | Dòng hàng | sản phẩm, quantity, price, discount |
| PAYMENTS | Thanh toán | method, status, amount, time |

## 5. Quan hệ (ERD chuẩn dùng cho 8 buổi)

| Quan hệ | Cardinality | FK |
|---|---|---|
| CUSTOMERS → ORDERS | 1 : N | `orders.customer_id` |
| ORDERS → ORDER_ITEMS | 1 : N | `order_items.order_id` |
| ORDER_ITEMS → PRODUCTS | N : 1 | `order_items.product_id` |
| ORDERS → PAYMENTS | 1 : N | `payments.order_id` |
| PRODUCTS → CATEGORIES | N : 1 | `products.category_id` |
| CATEGORIES → CATEGORIES | N : 1 (tự tham chiếu) | `categories.parent_category_id` |

Quan hệ N:M giữa Order và Product được tách qua bảng trung gian `order_items`.

```mermaid
erDiagram
    CUSTOMERS  ||--o{ ORDERS      : places
    ORDERS     ||--|{ ORDER_ITEMS : contains
    PRODUCTS   ||--o{ ORDER_ITEMS : "appears in"
    ORDERS     ||--o{ PAYMENTS    : "paid by"
    CATEGORIES ||--o{ PRODUCTS    : groups
    CATEGORIES ||--o{ CATEGORIES  : parent
```

File ERD: [`docs/erd/oltp_erd_v1.dbml`](erd/oltp_erd_v1.dbml) (export PNG từ dbdiagram.io → `docs/erd/oltp_erd_v1.png`).

## 6. Business rules

### Customers
- `customer_id` là PK, định dạng `CUS000001`.
- `email` UNIQUE, NOT NULL.
- `customer_segment` ∈ {new, regular, vip}; `status` ∈ {active, inactive}.
- Có `created_at / updated_at` và audit `source_system / ingested_at`.

### Products
- `product_id` là PK (`PRD000001`), `category_id` là FK → categories.
- `unit_price ≥ 0`, `cost_price ≥ 0`.
- `status` theo danh mục: {active, inactive, discontinued}.

### Orders + Order items
- `orders.customer_id` → customers; `order_items.order_id` → orders; `order_items.product_id` → products.
- `quantity > 0`.
- `discount_amount ≤ unit_price × quantity`.
- Một sản phẩm xuất hiện tối đa một lần trong một đơn (`UNIQUE(order_id, product_id)`).

### Payments
- `payments.order_id` → orders.
- `payment_status` ∈ {pending, success, failed, refunded}.
- `amount ≥ 0`.
- `payment_date` không trước `order_date` (business validation – xem `sql/checks/business_rules.sql`).
- Có thể chưa có payment cho mỗi order.

## 7. Câu hỏi phân tích mục tiêu (cho tầng MART các bài sau)

1. Doanh thu thuần theo ngày / tháng / kênh bán.
2. Top sản phẩm, top danh mục theo doanh thu và biên lợi nhuận (unit_price − cost_price).
3. Tỷ lệ thanh toán thành công / thất bại / hoàn tiền theo phương thức.
4. Giá trị đơn hàng trung bình (AOV) theo segment và thành phố.
5. Khách hàng mới vs quay lại theo tháng.

## 8. Ngoài phạm vi Bài 1

- Ingestion pipeline (RAW/STAGING) – Bài 2+.
- Mô hình Fact/Dimension (MART) – các bài sau.
