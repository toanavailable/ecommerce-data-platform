-- =====================================================================
-- Session 02 - Lab 2: 10 business questions (SQL cho phân tích kinh doanh)
-- Dữ liệu: dataset seed (02_load_seed.sql) - 01/01/2026 → 30/06/2026, giờ VN
-- Chạy:  docker compose exec -T postgres psql -U de_user -d ecommerce \
--          -f /sql/student/02_business_questions.sql
--
-- Quy ước chung (docs/business_requirements.md):
--   * Revenue = doanh thu net của order 'completed'
--       - ở grain order   : SUM(orders.order_total)
--       - ở grain item    : SUM(quantity * unit_price - discount_amount)
--   * AOV = Revenue / số order completed
--   * Mỗi câu ghi: QUESTION · METRIC · GRAIN · SOURCE · FILTER, rồi truy vấn
--     chính và truy vấn VALIDATE (đối soát).
--
--   Nhóm theo slide:  1–3 Filter + aggregate · 4–6 JOIN reports ·
--                     7–8 Top & payment · 9 Channel · 10 Reconcile
-- =====================================================================
\pset null '(null)'
\pset numericlocale off

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q1. Doanh thu, số đơn và AOV theo tháng?'
-- METRIC : revenue = SUM(order_total), orders = COUNT(*), aov = AVG(order_total)
-- GRAIN  : 1 dòng / tháng
-- SOURCE : core.orders
-- FILTER : status = 'completed'
-- ---------------------------------------------------------------------
SELECT date_trunc('month', order_date)::date AS month,
       COUNT(*)                              AS orders,
       SUM(order_total)                      AS revenue,
       ROUND(AVG(order_total), 2)            AS aov
FROM core.orders
WHERE status = 'completed'
GROUP BY 1
ORDER BY 1;

\echo '--- Q1 validate: tổng các tháng = tổng toàn kỳ'
SELECT (SELECT SUM(revenue) FROM (
            SELECT SUM(order_total) AS revenue FROM core.orders
            WHERE status = 'completed' GROUP BY date_trunc('month', order_date)) m) AS sum_of_months,
       (SELECT SUM(order_total) FROM core.orders WHERE status = 'completed')   AS total_revenue;

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q2. Từ 01/05/2026, có bao nhiêu đơn giá trị cao (>= 20 triệu) và chiếm bao nhiêu % doanh thu?'
-- METRIC : COUNT / SUM có điều kiện (FILTER), tỷ trọng %
-- GRAIN  : 1 dòng / tháng (tháng 5, 6)
-- SOURCE : core.orders
-- FILTER : status = 'completed' AND order_date >= '2026-05-01'
-- ---------------------------------------------------------------------
SELECT date_trunc('month', order_date)::date                         AS month,
       COUNT(*)                                                      AS completed_orders,
       COUNT(*) FILTER (WHERE order_total >= 20000000)               AS high_value_orders,
       SUM(order_total) FILTER (WHERE order_total >= 20000000)       AS high_value_revenue,
       ROUND(100.0 * SUM(order_total) FILTER (WHERE order_total >= 20000000)
             / NULLIF(SUM(order_total), 0), 2)                       AS high_value_revenue_pct
FROM core.orders
WHERE status = 'completed'
  AND order_date >= '2026-05-01'
GROUP BY 1
ORDER BY 1;

\echo '--- Q2 validate: đếm trực tiếp bằng WHERE phải bằng tổng high_value_orders'
SELECT COUNT(*) AS high_value_orders_direct
FROM core.orders
WHERE status = 'completed' AND order_date >= '2026-05-01' AND order_total >= 20000000;

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q3. Phân khúc khách hàng nào mang lại doanh thu và AOV cao nhất? (chỉ giữ phân khúc có >= 100 đơn)'
-- METRIC : customers, buyers, revenue, aov theo segment
-- GRAIN  : 1 dòng / customer_segment (NULL -> 'unknown')
-- SOURCE : core.customers LEFT JOIN core.orders
-- FILTER : orders completed (điều kiện đặt trong ON để giữ customer chưa mua)
--          HAVING COUNT(order) >= 100
-- ---------------------------------------------------------------------
SELECT COALESCE(c.customer_segment, 'unknown')      AS segment,
       COUNT(DISTINCT c.customer_id)                AS customers,
       COUNT(DISTINCT o.customer_id)                AS buyers,
       COUNT(o.order_id)                            AS completed_orders,
       COALESCE(SUM(o.order_total), 0)              AS revenue,
       ROUND(AVG(o.order_total), 2)                 AS aov
FROM core.customers c
LEFT JOIN core.orders o
       ON o.customer_id = c.customer_id
      AND o.status = 'completed'
GROUP BY 1
HAVING COUNT(o.order_id) >= 100
ORDER BY revenue DESC;

\echo '--- Q3 validate: NULL segment + tổng customers'
SELECT COUNT(*)                  AS total_customers,
       COUNT(customer_segment)   AS segment_not_null,   -- COUNT(col) bỏ qua NULL
       COUNT(*) FILTER (WHERE customer_segment IS NULL) AS segment_null
FROM core.customers;

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q4. Doanh thu theo category? [JOIN 4 bảng]'
-- METRIC : revenue = SUM(quantity * unit_price - discount_amount), units, gross margin
-- GRAIN  : 1 dòng / category
-- SOURCE : orders ⋈ order_items ⋈ products ⋈ categories
-- FILTER : orders.status = 'completed'
-- ---------------------------------------------------------------------
SELECT c.category_name,
       COUNT(DISTINCT o.order_id)                                    AS orders,
       SUM(oi.quantity)                                              AS units,
       SUM(oi.quantity * oi.unit_price - oi.discount_amount)         AS revenue,
       ROUND(100.0 * SUM(oi.quantity * oi.unit_price - oi.discount_amount)
             / SUM(SUM(oi.quantity * oi.unit_price - oi.discount_amount)) OVER (), 2) AS revenue_pct,
       SUM(oi.quantity * (oi.unit_price - p.cost_price) - oi.discount_amount)        AS gross_profit
FROM core.orders o
JOIN core.order_items oi USING (order_id)
JOIN core.products    p  USING (product_id)
JOIN core.categories  c  USING (category_id)
WHERE o.status = 'completed'
GROUP BY c.category_name
ORDER BY revenue DESC;

\echo '--- Q4 validate: tổng revenue các category = SUM(order_total) completed'
SELECT (SELECT SUM(oi.quantity * oi.unit_price - oi.discount_amount)
          FROM core.orders o JOIN core.order_items oi USING (order_id)
          JOIN core.products p USING (product_id) JOIN core.categories c USING (category_id)
         WHERE o.status = 'completed')                                AS revenue_by_category_total,
       (SELECT SUM(order_total) FROM core.orders WHERE status = 'completed') AS revenue_orders;

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q5. Top 10 sản phẩm theo doanh thu net? [JOIN 4 bảng]'
-- METRIC : net revenue, units sold, số đơn
-- GRAIN  : 1 dòng / product
-- SOURCE : orders ⋈ order_items ⋈ products ⋈ categories
-- FILTER : status = 'completed'; xếp hạng bằng RANK() để thấy đồng hạng
-- ---------------------------------------------------------------------
SELECT *
FROM (
    SELECT RANK() OVER (ORDER BY SUM(oi.quantity * oi.unit_price - oi.discount_amount) DESC) AS rnk,
           p.product_id,
           p.product_name,
           c.category_name,
           SUM(oi.quantity)                                         AS units,
           COUNT(DISTINCT o.order_id)                               AS orders,
           SUM(oi.quantity * oi.unit_price - oi.discount_amount)    AS net_revenue
    FROM core.orders o
    JOIN core.order_items oi USING (order_id)
    JOIN core.products    p  USING (product_id)
    JOIN core.categories  c  USING (category_id)
    WHERE o.status = 'completed'
    GROUP BY p.product_id, p.product_name, c.category_name
) t
WHERE rnk <= 10
ORDER BY rnk, product_id;

\echo '--- Q5 validate: sản phẩm chưa từng bán (LEFT JOIN, không bị lọt vào top)'
SELECT p.status, COUNT(*) AS products_never_sold
FROM core.products p
LEFT JOIN core.order_items oi ON oi.product_id = p.product_id
WHERE oi.order_item_id IS NULL
GROUP BY p.status
ORDER BY 2 DESC;

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q6. Có bao nhiêu khách hàng chưa từng mua hàng, phân bố theo thành phố nào? [LEFT JOIN]'
-- METRIC : COUNT customer không có order
-- GRAIN  : 1 dòng / city (NULL -> 'unknown')
-- SOURCE : core.customers LEFT JOIN core.orders
-- FILTER : o.order_id IS NULL (lọc bảng phải ở WHERE chỉ dùng IS NULL)
-- ---------------------------------------------------------------------
SELECT COALESCE(c.city, 'unknown')                                   AS city,
       COUNT(*)                                                      AS customers_no_order,
       COUNT(*) FILTER (WHERE c.status = 'inactive')                 AS of_which_inactive
FROM core.customers c
LEFT JOIN core.orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL
GROUP BY 1
ORDER BY 2 DESC, 1;

\echo '--- Q6 validate: COUNT(*) vs COUNT(o.order_id) sau LEFT JOIN; buyers + non-buyers = 1000'
SELECT COUNT(*)                                       AS rows_after_left_join,
       COUNT(o.order_id)                              AS matched_orders,
       COUNT(DISTINCT c.customer_id) FILTER (WHERE o.order_id IS NOT NULL) AS buyers,
       COUNT(DISTINCT c.customer_id) FILTER (WHERE o.order_id IS NULL)     AS non_buyers,
       COUNT(DISTINCT c.customer_id)                  AS total_customers
FROM core.customers c
LEFT JOIN core.orders o ON o.customer_id = c.customer_id;

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q7. Top 10 khách hàng theo doanh thu? [JOIN customers–orders]'
-- METRIC : revenue = SUM(order_total) (an toàn vì KHÔNG join order_items),
--          orders = COUNT(DISTINCT order_id), aov
-- GRAIN  : 1 dòng / customer
-- SOURCE : core.customers ⋈ core.orders
-- FILTER : status = 'completed'; DENSE_RANK xử lý đồng hạng
-- ---------------------------------------------------------------------
SELECT *
FROM (
    SELECT DENSE_RANK() OVER (ORDER BY SUM(o.order_total) DESC) AS rnk,
           c.customer_id,
           c.full_name,
           COALESCE(c.customer_segment, 'unknown') AS segment,
           COALESCE(c.city, 'unknown')             AS city,
           COUNT(DISTINCT o.order_id)              AS orders,
           SUM(o.order_total)                      AS revenue,
           ROUND(AVG(o.order_total), 2)            AS aov
    FROM core.customers c
    JOIN core.orders o USING (customer_id)
    WHERE o.status = 'completed'
    GROUP BY c.customer_id, c.full_name, c.customer_segment, c.city
) t
WHERE rnk <= 10
ORDER BY rnk;

\echo '--- Q7 validate: kiểm tra tay khách hạng 1 - từng đơn completed'
WITH top1 AS (
    SELECT customer_id FROM core.orders WHERE status = 'completed'
    GROUP BY customer_id ORDER BY SUM(order_total) DESC LIMIT 1
)
SELECT o.order_id, o.order_date::date AS order_day, o.order_total
FROM core.orders o JOIN top1 USING (customer_id)
WHERE o.status = 'completed'
ORDER BY o.order_date;

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q8. Tỷ lệ thanh toán thành công theo phương thức? Đơn nào chưa có payment? [LEFT JOIN]'
-- METRIC : payment_success_rate = success / payments (%)
-- GRAIN  : 1 dòng / payment_method (+ dòng tổng bằng GROUPING SETS)
-- SOURCE : core.payments ; core.orders LEFT JOIN core.payments
-- ---------------------------------------------------------------------
SELECT COALESCE(payment_method, 'ALL')                                       AS payment_method,
       COUNT(*)                                                              AS payments,
       COUNT(*) FILTER (WHERE payment_status = 'success')                    AS success,
       COUNT(*) FILTER (WHERE payment_status = 'failed')                     AS failed,
       COUNT(*) FILTER (WHERE payment_status = 'pending')                    AS pending,
       COUNT(*) FILTER (WHERE payment_status = 'refunded')                   AS refunded,
       ROUND(100.0 * COUNT(*) FILTER (WHERE payment_status = 'success')
             / NULLIF(COUNT(*), 0), 2)                                       AS success_rate_pct
FROM core.payments
GROUP BY GROUPING SETS ((payment_method), ())
ORDER BY (payment_method IS NULL), success_rate_pct DESC;

\echo '--- Q8b: order chưa có payment theo trạng thái order'
SELECT o.status,
       COUNT(*)                                   AS orders,
       COUNT(p.payment_id)                        AS with_payment,
       COUNT(*) - COUNT(p.payment_id)             AS missing_payment
FROM core.orders o
LEFT JOIN core.payments p ON p.order_id = o.order_id
GROUP BY o.status
ORDER BY missing_payment DESC;

\echo '--- Q8 validate: payments + order thiếu payment = 5000 order (1 payment / order)'
SELECT (SELECT COUNT(*) FROM core.payments)                                    AS payments,
       (SELECT COUNT(*) FROM core.orders o
         WHERE NOT EXISTS (SELECT 1 FROM core.payments p WHERE p.order_id = o.order_id)) AS orders_without_payment,
       (SELECT COUNT(*) FROM core.orders)                                      AS orders;

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q9. Kênh bán hàng nào hiệu quả nhất (doanh thu, AOV, tỷ lệ hủy)?'
-- METRIC : orders, completed, revenue, aov, cancel_rate, revenue share
-- GRAIN  : 1 dòng / channel
-- SOURCE : core.orders
-- FILTER : revenue/aov chỉ tính completed (FILTER), cancel_rate trên mọi order
-- ---------------------------------------------------------------------
SELECT channel,
       COUNT(*)                                                         AS all_orders,
       COUNT(*) FILTER (WHERE status = 'completed')                     AS completed_orders,
       SUM(order_total) FILTER (WHERE status = 'completed')             AS revenue,
       ROUND(AVG(order_total) FILTER (WHERE status = 'completed'), 2)   AS aov,
       ROUND(100.0 * COUNT(*) FILTER (WHERE status = 'cancelled') / COUNT(*), 2) AS cancel_rate_pct,
       ROUND(100.0 * SUM(order_total) FILTER (WHERE status = 'completed')
             / SUM(SUM(order_total) FILTER (WHERE status = 'completed')) OVER (), 2) AS revenue_share_pct
FROM core.orders
GROUP BY channel
ORDER BY revenue DESC;

\echo '--- Q9 validate: tổng các kênh = tổng toàn bộ'
SELECT COUNT(*)                                             AS all_orders,
       SUM(order_total) FILTER (WHERE status = 'completed') AS revenue
FROM core.orders;

-- ---------------------------------------------------------------------
\echo ''
\echo '=== Q10. Đối soát: Revenue / AOV có khớp giữa orders, order_items và payments không?'
-- METRIC : revenue, aov tính theo 3 nguồn; độ lệch
-- GRAIN  : 1 dòng / phép kiểm
-- SOURCE : orders; orders ⋈ order_items ⋈ products ⋈ categories; orders ⋈ payments
--          (đi qua đủ đường JOIN tới category để chắc INNER JOIN không làm rơi dòng)
-- ---------------------------------------------------------------------
WITH from_orders AS (
    SELECT COUNT(*) AS n, SUM(order_total) AS revenue
    FROM core.orders WHERE status = 'completed'
), from_items AS (
    SELECT COUNT(DISTINCT o.order_id) AS n,
           SUM(oi.quantity * oi.unit_price - oi.discount_amount) AS revenue
    FROM core.orders o
    JOIN core.order_items oi USING (order_id)
    JOIN core.products    p  USING (product_id)
    JOIN core.categories  c  USING (category_id)
    WHERE o.status = 'completed'
), from_payments AS (
    SELECT COUNT(DISTINCT o.order_id) AS n, SUM(p.amount) AS revenue
    FROM core.orders o JOIN core.payments p USING (order_id)
    WHERE o.status = 'completed' AND p.payment_status = 'success'
)
SELECT 'orders.order_total'   AS source, n AS completed_orders, revenue, ROUND(revenue / n, 2) AS aov FROM from_orders
UNION ALL
SELECT 'items⋈products⋈categories', n, revenue, ROUND(revenue / n, 2) FROM from_items
UNION ALL
SELECT 'payments (success)',  n, revenue, ROUND(revenue / n, 2) FROM from_payments;

\echo '--- Q10b: lỗi nhân bản dòng khi JOIN 1:N (SUM order_total SAU khi join order_items)'
SELECT (SELECT COUNT(*) FROM core.orders WHERE status = 'completed')                  AS orders_before_join,
       COUNT(*)                                                                       AS rows_after_join_items,
       SUM(o.order_total)                                                             AS wrong_revenue_after_join,
       (SELECT SUM(order_total) FROM core.orders WHERE status = 'completed')          AS correct_revenue,
       ROUND(SUM(o.order_total) / (SELECT SUM(order_total) FROM core.orders WHERE status = 'completed'), 2)
                                                                                      AS inflation_factor
FROM core.orders o
JOIN core.order_items oi USING (order_id)
WHERE o.status = 'completed';

\echo '--- Q10c: kiểm tra chất lượng (kỳ vọng tất cả = 0)'
SELECT
    (SELECT COUNT(*) - COUNT(DISTINCT order_id) FROM core.orders)                  AS duplicate_order_pk,
    (SELECT COUNT(*) FROM core.orders o JOIN (
         SELECT order_id, SUM(quantity * unit_price - discount_amount) AS net
         FROM core.order_items GROUP BY order_id) i USING (order_id)
      WHERE o.order_total <> i.net)                                                AS order_total_mismatch,
    (SELECT COUNT(*) FROM core.orders o JOIN core.payments p USING (order_id)
      WHERE o.status = 'completed' AND p.payment_status <> 'success')              AS completed_not_paid,
    (SELECT COUNT(*) FROM core.orders o
      WHERE o.status = 'completed'
        AND NOT EXISTS (SELECT 1 FROM core.payments p WHERE p.order_id = o.order_id)) AS completed_no_payment;

\echo '--- Q10d: sample 5 order bằng tay (order_total vs từng item)'
SELECT o.order_id, o.order_total, oi.order_item_id, oi.quantity, oi.unit_price, oi.discount_amount,
       oi.quantity * oi.unit_price - oi.discount_amount AS item_net,
       SUM(oi.quantity * oi.unit_price - oi.discount_amount) OVER (PARTITION BY o.order_id) AS order_items_sum
FROM core.orders o
JOIN core.order_items oi USING (order_id)
WHERE o.order_id IN ('ORD000001', 'ORD001000', 'ORD002500', 'ORD004000', 'ORD005000')
ORDER BY o.order_id, oi.order_item_id;
