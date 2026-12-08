-- =====================================================================
-- Lab 2 - Bước 1: Nạp seed data và kiểm tra số dòng
-- Nạp seed: bash scripts/bootstrap.sh   (reset core + chạy 01_create_oltp.sql + \copy data/seed/*.csv)
-- Kiểm tra: docker compose exec -T postgres psql -U de_user -d ecommerce \
--             -f /sql/student/02_validate_seed.sql
-- Mọi dòng phải có result = PASS.
-- =====================================================================

SET timezone = 'Asia/Ho_Chi_Minh';  -- hiển thị/cắt ngày theo giờ VN (data contract +07:00)

\echo '== 1.1 Số dòng mỗi bảng so với số dòng trong data/seed/*.csv'
WITH actual AS (
    SELECT 'categories' AS table_name, 20 AS expected, count(*) AS actual FROM core.categories
    UNION ALL SELECT 'customers',   1000,  count(*) FROM core.customers
    UNION ALL SELECT 'products',    500,   count(*) FROM core.products
    UNION ALL SELECT 'orders',      5000,  count(*) FROM core.orders
    UNION ALL SELECT 'order_items', 12717, count(*) FROM core.order_items
    UNION ALL SELECT 'payments',    4517,  count(*) FROM core.payments
)
SELECT table_name, expected, actual,
       CASE WHEN actual = expected THEN 'PASS' ELSE 'FAIL' END AS result
FROM actual;

\echo '== 1.2 Checkpoint slide: 1k customers, 5k orders, >10k items'
SELECT (SELECT count(*) FROM core.customers)   AS customers,
       (SELECT count(*) FROM core.orders)      AS orders,
       (SELECT count(*) FROM core.order_items) AS order_items,
       CASE WHEN (SELECT count(*) FROM core.customers) = 1000
             AND (SELECT count(*) FROM core.orders) = 5000
             AND (SELECT count(*) FROM core.order_items) > 10000
            THEN 'PASS' ELSE 'FAIL' END AS result;

\echo '== 1.3 Toàn vẹn sau khi nạp (kỳ vọng violations = 0)'
SELECT check_name, violations, CASE WHEN violations = 0 THEN 'PASS' ELSE 'FAIL' END AS result
FROM (
    SELECT 'duplicate PK orders' AS check_name, count(*) - count(DISTINCT order_id) AS violations FROM core.orders
    UNION ALL
    SELECT 'duplicate email customers', count(*) - count(DISTINCT email) FROM core.customers
    UNION ALL
    SELECT 'order_items -> orders mồ côi', count(*) FROM core.order_items oi
     WHERE NOT EXISTS (SELECT 1 FROM core.orders o WHERE o.order_id = oi.order_id)
    UNION ALL
    SELECT 'payments -> orders mồ côi', count(*) FROM core.payments p
     WHERE NOT EXISTS (SELECT 1 FROM core.orders o WHERE o.order_id = p.order_id)
    UNION ALL
    SELECT 'order không có item', count(*) FROM core.orders o
     WHERE NOT EXISTS (SELECT 1 FROM core.order_items oi WHERE oi.order_id = o.order_id)
    UNION ALL
    SELECT 'payment_date < order_date', count(*) FROM core.payments p JOIN core.orders o USING (order_id)
     WHERE p.payment_date < o.order_date
) t;

\echo '== 1.4 Khoảng thời gian dữ liệu'
SELECT min(order_date) AS first_order, max(order_date) AS last_order,
       count(DISTINCT order_date::date) AS order_days
FROM core.orders;
