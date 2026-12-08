-- =====================================================================
-- Lab 2 - Bước 5: Đối soát kết quả
-- "SQL đúng cú pháp chưa chắc đúng số" - mỗi KPI phải có truy vấn đối soát.
-- Chạy:  docker compose exec -T postgres psql -U de_user -d ecommerce \
--          -f /sql/student/02_reconciliation.sql
-- Phần A: mọi dòng phải có result = PASS.
-- Phần B, C: phát hiện / minh họa (không phải lỗi của truy vấn).
-- =====================================================================
\pset null '(null)'
SET timezone = 'Asia/Ho_Chi_Minh';  -- hiển thị/cắt ngày theo giờ VN (data contract +07:00)

\echo '== A. Đối soát kết quả 10 business questions với baseline'
WITH base AS (
    SELECT count(*) AS completed_orders, sum(order_total) AS revenue
    FROM core.orders WHERE status = 'completed'
),
checks AS (
    -- TODO 1: tổng active theo city = số khách active
    SELECT 'TODO 1  sum(active by city) = active customers' AS check_name,
           (SELECT sum(n) FROM (SELECT count(*) AS n FROM core.customers WHERE status = 'active' GROUP BY city) t)::numeric AS actual,
           (SELECT count(*) FROM core.customers WHERE status = 'active')::numeric AS expected
    UNION ALL
    -- TODO 3: tổng đơn theo (ngày, status) = tổng đơn
    SELECT 'TODO 3  sum(orders by day,status) = orders',
           (SELECT sum(n) FROM (SELECT count(*) AS n FROM core.orders GROUP BY order_date::date, status) t),
           (SELECT count(*) FROM core.orders)
    UNION ALL
    -- TODO 4: tổng revenue các tháng = revenue toàn kỳ
    SELECT 'TODO 4  sum(revenue by month) = revenue',
           (SELECT sum(r) FROM (SELECT sum(order_total) AS r FROM core.orders WHERE status = 'completed'
                                GROUP BY date_trunc('month', order_date)) t),
           (SELECT revenue FROM base)
    UNION ALL
    -- TODO 4: AOV = revenue / số đơn completed
    SELECT 'TODO 4  AVG(order_total) = revenue / orders',
           (SELECT round(avg(order_total), 2) FROM core.orders WHERE status = 'completed'),
           (SELECT round(revenue / completed_orders, 2) FROM base)
    UNION ALL
    -- TODO 5: tổng revenue các category (grain item, JOIN 4 bảng) = revenue (grain order)
    SELECT 'TODO 5  sum(revenue by category) = revenue',
           (SELECT sum(oi.quantity * oi.unit_price - oi.discount_amount)
              FROM core.orders o JOIN core.order_items oi USING (order_id)
              JOIN core.products p USING (product_id) JOIN core.categories c USING (category_id)
             WHERE o.status = 'completed'),
           (SELECT revenue FROM base)
    UNION ALL
    -- TODO 6: tổng revenue mọi customer = revenue (top 10 là tập con)
    SELECT 'TODO 6  sum(revenue by customer) = revenue',
           (SELECT sum(r) FROM (SELECT sum(order_total) AS r FROM core.orders WHERE status = 'completed'
                                GROUP BY customer_id) t),
           (SELECT revenue FROM base)
    UNION ALL
    -- TODO 7: tổng quantity theo product = tổng quantity của đơn completed
    SELECT 'TODO 7  sum(units by product) = units (completed)',
           (SELECT sum(u) FROM (SELECT sum(oi.quantity) AS u FROM core.orders o JOIN core.order_items oi USING (order_id)
                                 WHERE o.status = 'completed' GROUP BY oi.product_id) t),
           (SELECT sum(oi.quantity) FROM core.orders o JOIN core.order_items oi USING (order_id) WHERE o.status = 'completed')
    UNION ALL
    -- TODO 8: success rate tính lại bằng SUM(CASE)
    SELECT 'TODO 8  success rate (FILTER) = success rate (CASE)',
           (SELECT round(100.0 * count(*) FILTER (WHERE payment_status = 'success') / count(*), 2) FROM core.payments),
           (SELECT round(100.0 * sum(CASE WHEN payment_status = 'success' THEN 1 ELSE 0 END) / count(*), 2) FROM core.payments)
    UNION ALL
    -- TODO 9: tổng revenue các channel = revenue
    SELECT 'TODO 9  sum(revenue by channel) = revenue',
           (SELECT sum(r) FROM (SELECT sum(order_total) AS r FROM core.orders WHERE status = 'completed'
                                GROUP BY channel) t),
           (SELECT revenue FROM base)
    UNION ALL
    -- TODO 10: SUM(order_total) = SUM(item net) trên toàn bộ order
    SELECT 'TODO 10 sum(order_total) = sum(item net), all orders',
           (SELECT sum(order_total) FROM core.orders),
           (SELECT sum(quantity * unit_price - discount_amount) FROM core.order_items)
    UNION ALL
    -- COUNT order trước / sau JOIN (đếm DISTINCT sau join không đổi)
    SELECT 'COUNT orders before JOIN = COUNT DISTINCT after JOIN items',
           (SELECT count(DISTINCT o.order_id) FROM core.orders o JOIN core.order_items oi USING (order_id)),
           (SELECT count(*) FROM core.orders)
    UNION ALL
    -- payment.amount = order_total
    SELECT 'payments with amount <> order_total = 0',
           (SELECT count(*) FROM core.payments p JOIN core.orders o USING (order_id) WHERE p.amount <> o.order_total),
           0
)
SELECT check_name, actual, expected,
       CASE WHEN actual = expected THEN 'PASS' ELSE 'FAIL' END AS result
FROM checks;

\echo '== B. Phát hiện khi đối soát payment: order chưa có payment theo status'
SELECT o.status,
       count(*)                        AS orders,
       count(p.payment_id)             AS with_payment,
       count(*) - count(p.payment_id)  AS without_payment
FROM core.orders o
LEFT JOIN core.payments p ON p.order_id = o.order_id
GROUP BY o.status
ORDER BY without_payment DESC;

\echo '-- B. Revenue completed có / chưa có payment success'
SELECT count(*)                                                     AS completed_orders,
       sum(o.order_total)                                           AS revenue_completed,
       sum(o.order_total) FILTER (WHERE p.payment_status = 'success') AS revenue_paid_success,
       count(*) FILTER (WHERE p.payment_id IS NULL)                 AS completed_without_payment,
       sum(o.order_total) FILTER (WHERE p.payment_id IS NULL)       AS revenue_without_payment,
       count(*) FILTER (WHERE p.payment_status IN ('failed', 'pending', 'refunded')) AS completed_payment_not_success
FROM core.orders o
LEFT JOIN core.payments p ON p.order_id = o.order_id
WHERE o.status = 'completed';

\echo '== C. Minh họa lỗi JOIN 1:N: SUM(order_total) SAU khi join order_items'
SELECT (SELECT count(*) FROM core.orders WHERE status = 'completed')          AS orders_before_join,
       count(*)                                                               AS rows_after_join,
       sum(o.order_total)                                                     AS wrong_revenue,
       (SELECT sum(order_total) FROM core.orders WHERE status = 'completed')  AS correct_revenue,
       round(sum(o.order_total) / (SELECT sum(order_total) FROM core.orders WHERE status = 'completed'), 2) AS inflation_factor
FROM core.orders o
JOIN core.order_items oi USING (order_id)
WHERE o.status = 'completed';

\echo '== D. Sample 5 order kiểm tra tay: order_total vs từng item'
SELECT o.order_id, o.status, o.order_total, oi.order_item_id, oi.quantity, oi.unit_price, oi.discount_amount,
       oi.quantity * oi.unit_price - oi.discount_amount AS item_net,
       sum(oi.quantity * oi.unit_price - oi.discount_amount) OVER (PARTITION BY o.order_id) AS items_sum
FROM core.orders o
JOIN core.order_items oi USING (order_id)
WHERE o.order_id IN ('ORD000001', 'ORD000002', 'ORD001000', 'ORD002500', 'ORD005000')
ORDER BY o.order_id, oi.order_item_id;
