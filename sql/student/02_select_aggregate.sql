-- =====================================================================
-- Lab 2 - Bước 2: SELECT / WHERE / NULL / ORDER BY
--         Bước 3: Aggregate, GROUP BY, HAVING
-- Chạy:  docker compose exec -T postgres psql -U de_user -d ecommerce \
--          -f /sql/student/02_select_aggregate.sql
-- =====================================================================
\pset null '(null)'
SET timezone = 'Asia/Ho_Chi_Minh';  -- hiển thị/cắt ngày theo giờ VN (data contract +07:00)

-- =====================================================================
-- BƯỚC 2. SELECT / WHERE / NULL / ORDER BY
-- =====================================================================

\echo '== 2.1 SELECT + alias: chọn đúng grain đầu ra (1 dòng / order), 10 đơn mới nhất'
SELECT order_id,
       customer_id,
       order_date::date AS order_day,
       order_total      AS revenue
FROM core.orders
ORDER BY order_date DESC, order_id
LIMIT 10;

\echo '== 2.2 WHERE: đơn completed từ 01/05/2026, giá trị >= 1,000,000 (lọc TRƯỚC khi aggregate)'
SELECT order_id, customer_id, order_date, order_total
FROM core.orders
WHERE status = 'completed'
  AND order_date >= '2026-05-01'
  AND order_total >= 1000000
ORDER BY order_total DESC, order_id
LIMIT 10;

\echo '-- 2.2 số dòng thỏa điều kiện (để đối chiếu)'
SELECT count(*) AS matched_orders
FROM core.orders
WHERE status = 'completed' AND order_date >= '2026-05-01' AND order_total >= 1000000;

\echo '== 2.3 NULL: "= NULL" luôn ra 0 dòng, phải dùng IS NULL'
SELECT
    (SELECT count(*) FROM core.categories WHERE parent_category_id = NULL)      AS wrong_eq_null,
    (SELECT count(*) FROM core.categories WHERE parent_category_id IS NULL)     AS root_categories,
    (SELECT count(*) FROM core.categories WHERE parent_category_id IS NOT NULL) AS child_categories;

\echo '-- 2.3 COALESCE: hiển thị danh mục gốc thay vì NULL'
SELECT category_id, category_name,
       COALESCE(parent_category_id, '(root)') AS parent_category_id
FROM core.categories
ORDER BY COALESCE(parent_category_id, category_id), parent_category_id NULLS FIRST, category_id;

\echo '-- 2.3 COUNT(*) vs COUNT(column): COUNT(column) bỏ qua NULL'
SELECT count(*)                  AS categories,
       count(parent_category_id) AS with_parent
FROM core.categories;

\echo '-- 2.3 Cột có thể NULL trong customers / orders'
SELECT
    (SELECT count(*) FROM core.customers WHERE phone IS NULL)            AS customers_phone_null,
    (SELECT count(*) FROM core.customers WHERE city IS NULL)             AS customers_city_null,
    (SELECT count(*) FROM core.customers WHERE customer_segment IS NULL) AS customers_segment_null,
    (SELECT count(*) FROM core.orders    WHERE shipping_city IS NULL)    AS orders_shipping_city_null;

\echo '== 2.4 ORDER BY nhiều cột: sản phẩm đang bán, giá cao -> thấp, cùng giá xếp theo product_id'
SELECT product_id, product_name, category_id, unit_price, status
FROM core.products
WHERE status = 'active'
ORDER BY unit_price DESC, product_id
LIMIT 10;

-- =====================================================================
-- BƯỚC 3. AGGREGATE, GROUP BY, HAVING
-- =====================================================================

\echo '== 3.1 Aggregate toàn bảng orders: COUNT / SUM / AVG / MIN / MAX / COUNT DISTINCT / FILTER'
SELECT count(*)                                             AS orders,
       count(DISTINCT customer_id)                          AS customers_with_order,
       sum(order_total)                                     AS gross_order_value,
       round(avg(order_total), 2)                           AS avg_order_value_all,
       min(order_total)                                     AS min_order,
       max(order_total)                                     AS max_order,
       count(*) FILTER (WHERE status = 'completed')         AS completed_orders,
       sum(order_total) FILTER (WHERE status = 'completed') AS completed_revenue
FROM core.orders;

\echo '== 3.2 GROUP BY status: grain đổi từ 1 dòng/order thành 1 dòng/status'
SELECT status,
       count(*)                   AS orders,
       sum(order_total)           AS order_value,
       round(avg(order_total), 2) AS avg_order_value,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS pct_orders
FROM core.orders
GROUP BY status
ORDER BY orders DESC;

\echo '== 3.3 GROUP BY 2 cột: segment x channel (completed)'
SELECT c.customer_segment, o.channel,
       count(*)           AS orders,
       sum(o.order_total) AS revenue
FROM core.orders o
JOIN core.customers c USING (customer_id)
WHERE o.status = 'completed'
GROUP BY c.customer_segment, o.channel
ORDER BY c.customer_segment, revenue DESC;

\echo '== 3.4 HAVING: khách có >= 10 đơn completed (WHERE lọc dòng, HAVING lọc nhóm)'
SELECT customer_id,
       count(*)           AS completed_orders,
       sum(order_total)   AS revenue
FROM core.orders
WHERE status = 'completed'          -- lọc dòng nguồn TRƯỚC GROUP BY
GROUP BY customer_id
HAVING count(*) >= 10               -- lọc nhóm SAU aggregate
ORDER BY completed_orders DESC, revenue DESC, customer_id;

\echo '-- 3.4 số khách thỏa HAVING'
SELECT count(*) AS customers_10plus_orders
FROM (SELECT customer_id FROM core.orders WHERE status = 'completed'
      GROUP BY customer_id HAVING count(*) >= 10) t;

\echo '== 3.5 HAVING trên metric: shipping_city có revenue completed > 4.7 tỷ'
SELECT shipping_city,
       count(*)           AS completed_orders,
       sum(order_total)   AS revenue
FROM core.orders
WHERE status = 'completed'
GROUP BY shipping_city
HAVING sum(order_total) > 4700000000
ORDER BY revenue DESC;
