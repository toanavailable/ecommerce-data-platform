-- Buổi 2: 10 business questions
-- Chạy:  docker compose exec -T postgres psql -U de_user -d ecommerce \
--          -f /sql/student/02_exercises_basic.sql
-- Quy ước: Revenue = doanh thu net của order 'completed' = SUM(orders.order_total)
--          (ở grain item: SUM(quantity * unit_price - discount_amount)); AOV = Revenue / số order completed.
-- Mỗi TODO ghi METRIC · GRAIN · SOURCE · FILTER và có truy vấn VALIDATE đi kèm.
\pset null '(null)'
SET timezone = 'Asia/Ho_Chi_Minh';  -- hiển thị/cắt ngày theo giờ VN (data contract +07:00)

-- TODO 1: Tổng số khách hàng active theo city
-- METRIC: COUNT(*) customer · GRAIN: 1 dòng / city · SOURCE: core.customers · FILTER: status = 'active'
\echo '=== TODO 1: Tổng số khách hàng active theo city'
SELECT city,
       count(*) AS active_customers
FROM core.customers
WHERE status = 'active'
GROUP BY city
ORDER BY active_customers DESC, city;

\echo '--- TODO 1 validate: tổng các city = tổng khách active'
SELECT (SELECT count(*) FROM core.customers WHERE status = 'active') AS total_active,
       (SELECT count(DISTINCT city) FROM core.customers WHERE status = 'active') AS cities;

-- TODO 2: Top 10 sản phẩm có unit_price cao nhất
-- METRIC: unit_price · GRAIN: 1 dòng / product · SOURCE: core.products ⋈ core.categories
-- Đồng giá xếp theo product_id; RANK() cho thấy có đồng hạng hay không.
\echo '=== TODO 2: Top 10 sản phẩm có unit_price cao nhất'
SELECT RANK() OVER (ORDER BY p.unit_price DESC) AS price_rank,
       p.product_id,
       p.product_name,
       c.category_name,
       p.unit_price,
       p.status
FROM core.products p
JOIN core.categories c USING (category_id)
ORDER BY p.unit_price DESC, p.product_id
LIMIT 10;

\echo '--- TODO 2 validate: có sản phẩm nào đồng giá với vị trí thứ 10 nhưng bị LIMIT cắt không?'
SELECT count(*) AS products_at_10th_price
FROM core.products
WHERE unit_price = (SELECT unit_price FROM core.products ORDER BY unit_price DESC, product_id OFFSET 9 LIMIT 1);

-- TODO 3: Số đơn theo ngày và status
-- METRIC: COUNT(*) order · GRAIN: 1 dòng / (ngày, status) · SOURCE: core.orders
\echo '=== TODO 3: Số đơn theo ngày và status'
SELECT order_date::date AS order_day,
       status,
       count(*)         AS orders
FROM core.orders
GROUP BY order_date::date, status
ORDER BY order_day, status;

\echo '--- TODO 3 (dạng pivot, 1 dòng / ngày) - 10 ngày đầu'
SELECT order_date::date                               AS order_day,
       count(*)                                       AS total,
       count(*) FILTER (WHERE status = 'pending')     AS pending,
       count(*) FILTER (WHERE status = 'confirmed')   AS confirmed,
       count(*) FILTER (WHERE status = 'shipped')     AS shipped,
       count(*) FILTER (WHERE status = 'completed')   AS completed,
       count(*) FILTER (WHERE status = 'cancelled')   AS cancelled
FROM core.orders
GROUP BY 1
ORDER BY 1
LIMIT 10;

\echo '--- TODO 3 validate: tổng số đơn mọi (ngày, status) = 5000'
SELECT sum(orders) AS total_orders, count(*) AS day_status_rows, count(DISTINCT order_day) AS days
FROM (SELECT order_date::date AS order_day, status, count(*) AS orders
      FROM core.orders GROUP BY 1, 2) t;

-- TODO 4: Revenue/AOV của completed orders theo tháng
-- METRIC: revenue = SUM(order_total), AOV = AVG(order_total) · GRAIN: 1 dòng / tháng
-- SOURCE: core.orders · FILTER: status = 'completed'
\echo '=== TODO 4: Revenue/AOV của completed orders theo tháng'
SELECT date_trunc('month', order_date)::date AS month,
       count(*)                              AS completed_orders,
       sum(order_total)                      AS revenue,
       round(avg(order_total), 2)            AS aov
FROM core.orders
WHERE status = 'completed'
GROUP BY 1
ORDER BY 1;

\echo '--- TODO 4 validate: tổng toàn kỳ, AOV = revenue / orders'
SELECT count(*)                                AS completed_orders,
       sum(order_total)                        AS revenue,
       round(sum(order_total) / count(*), 2)   AS aov
FROM core.orders
WHERE status = 'completed';

-- TODO 5: Revenue theo category
-- METRIC: SUM(quantity * unit_price - discount_amount) · GRAIN: 1 dòng / category
-- SOURCE: orders ⋈ order_items ⋈ products ⋈ categories (JOIN 4 bảng) · FILTER: status = 'completed'
\echo '=== TODO 5: Revenue theo category'
SELECT c.category_id,
       c.category_name,
       COALESCE(pc.category_name, '(root)')                    AS parent_category,
       count(DISTINCT o.order_id)                              AS orders,
       sum(oi.quantity)                                        AS units,
       sum(oi.quantity * oi.unit_price - oi.discount_amount)   AS revenue
FROM core.orders o
JOIN core.order_items oi USING (order_id)
JOIN core.products    p  USING (product_id)
JOIN core.categories  c  ON c.category_id = p.category_id
LEFT JOIN core.categories pc ON pc.category_id = c.parent_category_id
WHERE o.status = 'completed'
GROUP BY c.category_id, c.category_name, pc.category_name
ORDER BY revenue DESC;

\echo '--- TODO 5b: gộp lên danh mục cha (parent_category_id)'
SELECT COALESCE(pc.category_name, c.category_name)             AS parent_category,
       sum(oi.quantity * oi.unit_price - oi.discount_amount)   AS revenue,
       round(100.0 * sum(oi.quantity * oi.unit_price - oi.discount_amount)
             / sum(sum(oi.quantity * oi.unit_price - oi.discount_amount)) OVER (), 2) AS revenue_pct
FROM core.orders o
JOIN core.order_items oi USING (order_id)
JOIN core.products    p  USING (product_id)
JOIN core.categories  c  ON c.category_id = p.category_id
LEFT JOIN core.categories pc ON pc.category_id = c.parent_category_id
WHERE o.status = 'completed'
GROUP BY 1
ORDER BY revenue DESC;

\echo '--- TODO 5 validate: tổng revenue các category = SUM(order_total) completed'
SELECT (SELECT sum(oi.quantity * oi.unit_price - oi.discount_amount)
          FROM core.orders o JOIN core.order_items oi USING (order_id)
          JOIN core.products p USING (product_id) JOIN core.categories c USING (category_id)
         WHERE o.status = 'completed')                                        AS revenue_by_category,
       (SELECT sum(order_total) FROM core.orders WHERE status = 'completed')  AS revenue_orders;

-- TODO 6: Top 10 customers theo revenue
-- METRIC: SUM(order_total), COUNT(DISTINCT order_id) · GRAIN: 1 dòng / customer
-- SOURCE: customers ⋈ orders (KHÔNG join order_items -> SUM(order_total) không bị nhân bản)
-- FILTER: status = 'completed'
\echo '=== TODO 6: Top 10 customers theo revenue'
SELECT c.customer_id,
       c.full_name,
       c.customer_segment,
       c.city,
       count(DISTINCT o.order_id)  AS completed_orders,
       sum(o.order_total)          AS revenue,
       round(avg(o.order_total), 2) AS aov
FROM core.customers c
JOIN core.orders o USING (customer_id)
WHERE o.status = 'completed'
GROUP BY c.customer_id, c.full_name, c.customer_segment, c.city
ORDER BY revenue DESC, c.customer_id
LIMIT 10;

\echo '--- TODO 6 validate: tính tay khách hạng 1 từ từng đơn'
WITH top1 AS (
    SELECT customer_id FROM core.orders WHERE status = 'completed'
    GROUP BY customer_id ORDER BY sum(order_total) DESC, customer_id LIMIT 1
)
SELECT o.customer_id, count(*) AS orders, sum(o.order_total) AS revenue,
       string_agg(o.order_id || '=' || o.order_total, ', ' ORDER BY o.order_date) AS order_list
FROM core.orders o JOIN top1 USING (customer_id)
WHERE o.status = 'completed'
GROUP BY o.customer_id;

-- TODO 7: Top 10 products theo quantity
-- METRIC: SUM(quantity) · GRAIN: 1 dòng / product
-- SOURCE: orders ⋈ order_items ⋈ products ⋈ categories · FILTER: status = 'completed'
--   (cùng phạm vi với Revenue; số lượng của đơn hủy/chưa hoàn tất không tính là đã bán)
\echo '=== TODO 7: Top 10 products theo quantity'
SELECT p.product_id,
       p.product_name,
       c.category_name,
       sum(oi.quantity)                                        AS units_sold,
       count(DISTINCT o.order_id)                              AS orders,
       sum(oi.quantity * oi.unit_price - oi.discount_amount)   AS net_revenue
FROM core.orders o
JOIN core.order_items oi USING (order_id)
JOIN core.products    p  USING (product_id)
JOIN core.categories  c  ON c.category_id = p.category_id
WHERE o.status = 'completed'
GROUP BY p.product_id, p.product_name, c.category_name
ORDER BY units_sold DESC, p.product_id
LIMIT 10;

\echo '--- TODO 7 validate: số sản phẩm đồng quantity với vị trí thứ 10'
WITH q AS (
    SELECT oi.product_id, sum(oi.quantity) AS units_sold
    FROM core.orders o JOIN core.order_items oi USING (order_id)
    WHERE o.status = 'completed' GROUP BY oi.product_id
)
SELECT (SELECT units_sold FROM q ORDER BY units_sold DESC, product_id OFFSET 9 LIMIT 1) AS units_at_10th,
       count(*) FILTER (WHERE units_sold = (SELECT units_sold FROM q ORDER BY units_sold DESC, product_id OFFSET 9 LIMIT 1)) AS products_with_that_qty
FROM q;

-- TODO 8: Payment success rate
-- METRIC: success / tổng payment (%) · GRAIN: toàn bộ + 1 dòng / payment_method · SOURCE: core.payments
\echo '=== TODO 8: Payment success rate'
SELECT ROUND(
    100.0 * COUNT(*) FILTER (WHERE payment_status = 'success')
    / NULLIF(COUNT(*), 0), 2
) AS payment_success_rate_pct
FROM core.payments;

\echo '--- TODO 8b: theo payment_method'
SELECT payment_method,
       count(*)                                             AS payments,
       count(*) FILTER (WHERE payment_status = 'success')   AS success,
       count(*) FILTER (WHERE payment_status = 'failed')    AS failed,
       count(*) FILTER (WHERE payment_status = 'pending')   AS pending,
       count(*) FILTER (WHERE payment_status = 'refunded')  AS refunded,
       round(100.0 * count(*) FILTER (WHERE payment_status = 'success') / NULLIF(count(*), 0), 2) AS success_rate_pct
FROM core.payments
GROUP BY payment_method
ORDER BY success_rate_pct DESC;

\echo '--- TODO 8 validate: success + failed + pending + refunded = tổng payment'
SELECT payment_status, count(*) AS payments
FROM core.payments
GROUP BY ROLLUP (payment_status)
ORDER BY payment_status NULLS LAST;

-- TODO 9: Revenue theo channel
-- METRIC: SUM(order_total), AOV, tỷ trọng · GRAIN: 1 dòng / channel · SOURCE: core.orders
-- FILTER: status = 'completed'
\echo '=== TODO 9: Revenue theo channel'
SELECT channel,
       count(*)                   AS completed_orders,
       sum(order_total)           AS revenue,
       round(avg(order_total), 2) AS aov,
       round(100.0 * sum(order_total) / sum(sum(order_total)) OVER (), 2) AS revenue_pct
FROM core.orders
WHERE status = 'completed'
GROUP BY channel
ORDER BY revenue DESC;

\echo '--- TODO 9 validate: tổng các channel = tổng revenue completed'
SELECT sum(order_total) AS revenue_total FROM core.orders WHERE status = 'completed';

-- TODO 10: Đối soát SUM(order_total) với tổng item net amount
-- METRIC: SUM(order_total) vs SUM(quantity * unit_price - discount_amount), chênh lệch
-- GRAIN: toàn bộ / theo status / theo order · SOURCE: orders, order_items
-- Tổng item tính ở grain order TRƯỚC khi join để không nhân bản order_total.
\echo '=== TODO 10: Đối soát SUM(order_total) với tổng item net amount'
WITH item_net AS (
    SELECT order_id, sum(quantity * unit_price - discount_amount) AS item_net_amount
    FROM core.order_items
    GROUP BY order_id
)
SELECT COALESCE(o.status, 'ALL')                       AS status,
       count(*)                                        AS orders,
       sum(o.order_total)                              AS sum_order_total,
       sum(i.item_net_amount)                          AS sum_item_net_amount,
       sum(o.order_total) - sum(i.item_net_amount)     AS diff,
       count(*) FILTER (WHERE o.order_total <> i.item_net_amount) AS mismatched_orders
FROM core.orders o
LEFT JOIN item_net i USING (order_id)
GROUP BY ROLLUP (o.status)
ORDER BY (o.status IS NULL), o.status;

\echo '--- TODO 10 validate: các order lệch (kỳ vọng 0 dòng) + order thiếu item'
WITH item_net AS (
    SELECT order_id, sum(quantity * unit_price - discount_amount) AS item_net_amount
    FROM core.order_items GROUP BY order_id
)
SELECT o.order_id, o.order_total, i.item_net_amount,
       o.order_total - COALESCE(i.item_net_amount, 0) AS diff
FROM core.orders o
LEFT JOIN item_net i USING (order_id)
WHERE i.order_id IS NULL OR o.order_total <> i.item_net_amount
ORDER BY abs(o.order_total - COALESCE(i.item_net_amount, 0)) DESC
LIMIT 20;
