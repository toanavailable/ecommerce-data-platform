-- =====================================================================
-- Session 02 - Kiểm chứng & đối soát dataset seed
-- Chạy:  docker compose exec -T postgres psql -U de_user -d ecommerce \
--          -f /sql/student/02_validate_seed.sql
-- Mọi dòng check phải có result = PASS.
-- =====================================================================
\pset null '(null)'

\echo '== 1. Số dòng so với slide "Dataset seed"'
WITH actual AS (
    SELECT 'categories' AS table_name, count(*) AS actual, 10 AS expected FROM core.categories
    UNION ALL SELECT 'customers',   count(*), 1000  FROM core.customers
    UNION ALL SELECT 'products',    count(*), 500   FROM core.products
    UNION ALL SELECT 'orders',      count(*), 5000  FROM core.orders
    UNION ALL SELECT 'order_items', count(*), 12717 FROM core.order_items
    UNION ALL SELECT 'payments',    count(*), 4517  FROM core.payments
)
SELECT table_name, expected, actual,
       CASE WHEN actual = expected THEN 'PASS' ELSE 'FAIL' END AS result
FROM actual;

\echo '== 2. Toàn vẹn & đối soát (kỳ vọng violations = 0)'
SELECT check_name, violations, CASE WHEN violations = 0 THEN 'PASS' ELSE 'FAIL' END AS result
FROM (
    SELECT '2.1 order_total = SUM(item net)' AS check_name, count(*) AS violations
    FROM core.orders o
    JOIN (SELECT order_id, SUM(quantity * unit_price - discount_amount) AS net
          FROM core.order_items GROUP BY order_id) i USING (order_id)
    WHERE o.order_total <> i.net
    UNION ALL
    SELECT '2.2 order không có item', count(*)
    FROM core.orders o
    WHERE NOT EXISTS (SELECT 1 FROM core.order_items oi WHERE oi.order_id = o.order_id)
    UNION ALL
    SELECT '2.3 order có > 1 payment', count(*)
    FROM (SELECT order_id FROM core.payments GROUP BY order_id HAVING count(*) > 1) d
    UNION ALL
    SELECT '2.4 payment.amount <> order_total', count(*)
    FROM core.payments p JOIN core.orders o USING (order_id)
    WHERE p.amount <> o.order_total
    UNION ALL
    SELECT '2.5 payment_date < order_date', count(*)
    FROM core.payments p JOIN core.orders o USING (order_id)
    WHERE p.payment_date < o.order_date
    UNION ALL
    SELECT '2.6 order_date < customer.created_at', count(*)
    FROM core.orders o JOIN core.customers c USING (customer_id)
    WHERE o.order_date < c.created_at
    UNION ALL
    SELECT '2.7 product trùng trong 1 order', count(*)
    FROM (SELECT order_id, product_id FROM core.order_items
          GROUP BY order_id, product_id HAVING count(*) > 1) d
    UNION ALL
    SELECT '2.8 order pending lại có payment', count(*)
    FROM core.orders o JOIN core.payments p USING (order_id)
    WHERE o.status = 'pending'
    UNION ALL
    SELECT '2.9 COUNT order trước/sau JOIN items lệch', ABS(
        (SELECT count(*) FROM core.orders) -
        (SELECT count(DISTINCT o.order_id) FROM core.orders o JOIN core.order_items oi USING (order_id)))
) t;

\echo '== 3. Phân bố dữ liệu'
SELECT status, count(*) AS orders, round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS pct
FROM core.orders GROUP BY status ORDER BY orders DESC;

SELECT payment_status, count(*) AS payments
FROM core.payments GROUP BY payment_status ORDER BY payments DESC;

SELECT channel, count(*) AS orders FROM core.orders GROUP BY channel ORDER BY orders DESC;

SELECT min(order_date)::date AS first_order, max(order_date)::date AS last_order,
       round(avg(n), 2) AS avg_items_per_order, max(n) AS max_items_per_order
FROM core.orders o
JOIN (SELECT order_id, count(*) AS n FROM core.order_items GROUP BY order_id) i USING (order_id);

\echo '== 4. Tình huống cho bài SQL (NULL / LEFT JOIN)'
SELECT
    (SELECT count(*) FROM core.customers c
      WHERE NOT EXISTS (SELECT 1 FROM core.orders o WHERE o.customer_id = c.customer_id)) AS customers_no_order,
    (SELECT count(*) FROM core.products p
      WHERE NOT EXISTS (SELECT 1 FROM core.order_items oi WHERE oi.product_id = p.product_id)) AS products_never_sold,
    (SELECT count(*) FROM core.orders o
      WHERE NOT EXISTS (SELECT 1 FROM core.payments p WHERE p.order_id = o.order_id)) AS orders_no_payment,
    (SELECT count(*) FROM core.customers WHERE phone IS NULL) AS customers_phone_null,
    (SELECT count(*) FROM core.customers WHERE city IS NULL) AS customers_city_null,
    (SELECT count(*) FROM core.customers WHERE customer_segment IS NULL) AS customers_segment_null;

\echo '== 5. KPI baseline (số đối soát cho Lab 2)'
SELECT
    count(*)                                   AS completed_orders,
    sum(order_total)                           AS total_revenue,
    round(avg(order_total), 2)                 AS aov,
    count(DISTINCT customer_id)                AS active_customers
FROM core.orders
WHERE status = 'completed';

SELECT round(100.0 * count(*) FILTER (WHERE payment_status = 'success')
             / NULLIF(count(*), 0), 2) AS payment_success_rate_pct
FROM core.payments;

-- Đối soát: revenue tính từ order_items phải bằng SUM(order_total)
SELECT
    (SELECT sum(order_total) FROM core.orders WHERE status = 'completed') AS revenue_from_orders,
    (SELECT sum(oi.quantity * oi.unit_price - oi.discount_amount)
       FROM core.orders o JOIN core.order_items oi USING (order_id)
      WHERE o.status = 'completed')                                    AS revenue_from_items;
