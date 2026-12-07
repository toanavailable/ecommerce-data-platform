-- =====================================================================
-- Session 02 - Nạp dataset seed (data/seed/*.csv) vào schema core
--   10 categories · 1,000 customers · 500 products
--   5,000 orders · 12,717 order_items · 4,517 payments
--
-- Điều kiện: đã chạy 01_create_oltp.sql + 02_schema_update.sql,
--            container mount ./data/seed -> /data/seed (docker-compose.yml)
-- Chạy:  docker compose exec -T postgres psql -U de_user -d ecommerce \
--          -f /sql/student/02_load_seed.sql
--
-- Idempotent: TRUNCATE rồi nạp lại trong 1 transaction -> rerun không tạo
-- duplicate; nếu 1 dòng vi phạm constraint thì ROLLBACK toàn bộ.
-- Thứ tự nạp: bảng cha -> bảng con (FK).
-- =====================================================================
\set ON_ERROR_STOP on
\timing on

BEGIN;

TRUNCATE core.payments, core.order_items, core.orders,
         core.products, core.customers, core.categories;

\copy core.categories (category_id, category_name, source_system, created_at, updated_at) FROM '/data/seed/categories.csv' WITH (FORMAT csv, HEADER true)

\copy core.customers (customer_id, full_name, email, phone, city, customer_segment, status, source_system, created_at, updated_at) FROM '/data/seed/customers.csv' WITH (FORMAT csv, HEADER true)

\copy core.products (product_id, category_id, product_name, unit_price, cost_price, status, source_system, created_at, updated_at) FROM '/data/seed/products.csv' WITH (FORMAT csv, HEADER true)

\copy core.orders (order_id, customer_id, order_date, status, channel, order_total, source_system, created_at, updated_at) FROM '/data/seed/orders.csv' WITH (FORMAT csv, HEADER true)

\copy core.order_items (order_item_id, order_id, product_id, quantity, unit_price, discount_amount, source_system, created_at, updated_at) FROM '/data/seed/order_items.csv' WITH (FORMAT csv, HEADER true)

-- payments: trigger trg_payments_date_not_before_order kiểm tra payment_date >= order_date
\copy core.payments (payment_id, order_id, payment_date, payment_method, payment_status, amount, source_system, created_at, updated_at) FROM '/data/seed/payments.csv' WITH (FORMAT csv, HEADER true)

COMMIT;

\timing off
ANALYZE core.categories, core.customers, core.products,
        core.orders, core.order_items, core.payments;

SELECT 'categories' AS table_name, count(*) AS row_count FROM core.categories
UNION ALL SELECT 'customers',   count(*) FROM core.customers
UNION ALL SELECT 'products',    count(*) FROM core.products
UNION ALL SELECT 'orders',      count(*) FROM core.orders
UNION ALL SELECT 'order_items', count(*) FROM core.order_items
UNION ALL SELECT 'payments',    count(*) FROM core.payments;
