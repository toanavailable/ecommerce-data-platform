-- Buổi 3: SQL nâng cao cho KPI & Customer Analytics
-- Cần seed đã nạp (bash scripts/bootstrap.sh). Chạy:
--   docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/03_exercises_advanced.sql
--
-- Quy ước (giống Lab 2): Revenue = SUM(order_total) của order 'completed'.
-- Kết quả mỗi TODO nằm trong một TEMP VIEW để phần đối soát cuối file kiểm tra đúng truy vấn đã
-- trình bày. View tự mất khi đóng session, không làm thay đổi schema core.
\set ON_ERROR_STOP on
\pset null '-'
SET timezone = 'Asia/Ho_Chi_Minh';

-- =====================================================================
-- TODO 1: Refactor business report bằng CTE nhiều bước.
-- Báo cáo tháng: gộp các truy vấn rời của Lab 2 (revenue/AOV, units, payment, category).
-- GRAIN: 1 dòng / tháng. Mỗi CTE chỉ làm 1 việc và đưa về grain order hoặc tháng TRƯỚC khi join,
-- nên order_total không bị nhân bản theo số item.
-- =====================================================================
CREATE OR REPLACE TEMP VIEW v_monthly_report AS
WITH completed_orders AS (          -- 1 dòng / order
    SELECT order_id, customer_id, order_total,
           date_trunc('month', order_date)::date AS month
    FROM core.orders
    WHERE status = 'completed'
),
order_units AS (                    -- 1 dòng / order
    SELECT order_id, SUM(quantity) AS units, SUM(discount_amount) AS discount
    FROM core.order_items
    GROUP BY order_id
),
order_paid AS (                     -- 1 dòng / order
    SELECT order_id, SUM(amount) AS paid_amount
    FROM core.payments
    WHERE payment_status = 'success'
    GROUP BY order_id
),
monthly AS (                        -- 1 dòng / tháng
    SELECT co.month,
           COUNT(*)                         AS orders,
           COUNT(DISTINCT co.customer_id)   AS customers,
           SUM(ou.units)                    AS units,
           SUM(ou.discount)                 AS discount,
           SUM(co.order_total)              AS revenue,
           COALESCE(SUM(op.paid_amount), 0) AS paid_revenue
    FROM completed_orders co
    JOIN order_units ou USING (order_id)
    LEFT JOIN order_paid op USING (order_id)
    GROUP BY co.month
),
category_rank AS (                  -- xếp hạng category trong từng tháng
    SELECT co.month, c.category_name,
           RANK() OVER (PARTITION BY co.month
                        ORDER BY SUM(oi.quantity * oi.unit_price - oi.discount_amount) DESC) AS rnk
    FROM completed_orders co
    JOIN core.order_items oi USING (order_id)
    JOIN core.products    p  USING (product_id)
    JOIN core.categories  c  USING (category_id)
    GROUP BY co.month, c.category_name
),
top_category AS (                   -- 1 dòng / tháng (string_agg phòng khi đồng hạng)
    SELECT month, string_agg(category_name, ', ' ORDER BY category_name) AS top_category
    FROM category_rank
    WHERE rnk = 1
    GROUP BY month
)
SELECT m.month, m.orders, m.customers, m.units, m.discount, m.revenue,
       ROUND(m.revenue / m.orders, 2) AS aov,
       ROUND(100.0 * (m.revenue - LAG(m.revenue) OVER w) / NULLIF(LAG(m.revenue) OVER w, 0), 2) AS mom_pct,
       m.paid_revenue,
       ROUND(100.0 * m.paid_revenue / NULLIF(m.revenue, 0), 2) AS paid_pct,
       t.top_category
FROM monthly m
JOIN top_category t USING (month)
WINDOW w AS (ORDER BY m.month);

\echo ''
\echo '=== TODO 1: Business report theo tháng (CTE nhiều bước)'
SELECT * FROM v_monthly_report ORDER BY month;

-- =====================================================================
-- TODO 2: Running revenue theo ngày.
-- GRAIN: 1 dòng / ngày. Sinh lịch đầy đủ rồi LEFT JOIN để ngày không có đơn vẫn hiện (revenue = 0);
-- nếu không, trung bình "7 dòng" sẽ không còn là 7 ngày.
-- Khai báo ROWS rõ ràng: mặc định của ORDER BY trong window là RANGE, gộp các dòng cùng giá trị.
-- =====================================================================
CREATE OR REPLACE TEMP VIEW v_running_revenue AS
WITH daily AS (
    SELECT order_date::date AS day, COUNT(*) AS orders, SUM(order_total) AS revenue
    FROM core.orders
    WHERE status = 'completed'
    GROUP BY 1
),
calendar AS (
    SELECT generate_series(MIN(day), MAX(day), interval '1 day')::date AS day
    FROM daily
),
filled AS (
    SELECT c.day, COALESCE(d.orders, 0) AS orders, COALESCE(d.revenue, 0) AS revenue
    FROM calendar c
    LEFT JOIN daily d USING (day)
)
SELECT day, orders, revenue,
       SUM(revenue) OVER (ORDER BY day
                          ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_revenue,
       SUM(revenue) OVER (PARTITION BY date_trunc('month', day) ORDER BY day
                          ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS month_to_date,
       -- 6 ngày đầu chưa đủ cửa sổ 7 ngày -> NULL thay vì trung bình thiếu ngày
       CASE WHEN ROW_NUMBER() OVER (ORDER BY day) >= 7
            THEN ROUND(AVG(revenue) OVER (ORDER BY day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2)
       END AS avg_7d
FROM filled;

\echo ''
\echo '=== TODO 2: Running revenue theo ngày'
SELECT * FROM v_running_revenue ORDER BY day;

-- =====================================================================
-- TODO 3: DENSE_RANK product trong từng category.
-- GRAIN: 1 dòng / product đã bán. Xếp theo net revenue của order completed.
-- =====================================================================
CREATE OR REPLACE TEMP VIEW v_product_rank AS
WITH product_sales AS (
    SELECT p.category_id, p.product_id, p.product_name,
           SUM(oi.quantity)                                      AS units,
           SUM(oi.quantity * oi.unit_price - oi.discount_amount) AS revenue
    FROM core.orders o
    JOIN core.order_items oi USING (order_id)
    JOIN core.products    p  USING (product_id)
    WHERE o.status = 'completed'
    GROUP BY p.category_id, p.product_id, p.product_name
)
SELECT c.category_name, s.product_id, s.product_name, s.units, s.revenue,
       DENSE_RANK() OVER (PARTITION BY s.category_id ORDER BY s.revenue DESC) AS revenue_rank,
       ROUND(100.0 * s.revenue / SUM(s.revenue) OVER (PARTITION BY s.category_id), 2) AS pct_of_category
FROM product_sales s
JOIN core.categories c USING (category_id);

\echo ''
\echo '=== TODO 3: Top 3 product theo revenue trong từng category (DENSE_RANK)'
SELECT * FROM v_product_rank
WHERE revenue_rank <= 3
ORDER BY category_name, revenue_rank, product_id;

\echo '--- TODO 3b: ROW_NUMBER / RANK / DENSE_RANK khác nhau khi đồng hạng (category Kitchen, theo units)'
SELECT product_id, units,
       ROW_NUMBER() OVER (ORDER BY units DESC, product_id) AS row_number,
       RANK()       OVER (ORDER BY units DESC)             AS rank,
       DENSE_RANK() OVER (ORDER BY units DESC)             AS dense_rank
FROM v_product_rank
WHERE category_name = 'Kitchen'
ORDER BY units DESC, product_id
LIMIT 12;

-- =====================================================================
-- TODO 4: first_purchase, recency, frequency, monetary.
-- GRAIN: 1 dòng / customer có >= 1 order completed.
-- Mốc tính recency = ngày có order completed cuối cùng trong dữ liệu (2026-06-29), KHÔNG dùng now(),
-- để chạy lại lúc nào cũng ra cùng kết quả.
-- Điểm 1-5 dùng CUME_DIST thay NTILE: NTILE có thể cho 2 khách cùng frequency điểm khác nhau.
-- =====================================================================
CREATE OR REPLACE TEMP VIEW v_customer_rfm AS
WITH as_of AS (
    SELECT MAX(order_date)::date AS as_of_date FROM core.orders WHERE status = 'completed'
),
customer_metrics AS (
    SELECT o.customer_id,
           MIN(o.order_date)::date                  AS first_purchase,
           MAX(o.order_date)::date                  AS last_purchase,
           a.as_of_date - MAX(o.order_date)::date   AS recency_days,
           COUNT(*)                                 AS frequency,
           SUM(o.order_total)                       AS monetary
    FROM core.orders o
    CROSS JOIN as_of a
    WHERE o.status = 'completed'
    GROUP BY o.customer_id, a.as_of_date
),
scored AS (
    SELECT *,
           CEIL(5 * CUME_DIST() OVER (ORDER BY recency_days DESC))::int AS r,  -- mua càng gần điểm càng cao
           CEIL(5 * CUME_DIST() OVER (ORDER BY frequency))::int         AS f,
           CEIL(5 * CUME_DIST() OVER (ORDER BY monetary))::int          AS m
    FROM customer_metrics
)
SELECT s.customer_id, c.full_name, c.customer_segment,
       s.first_purchase, s.last_purchase, s.recency_days, s.frequency, s.monetary,
       s.r, s.f, s.m,
       CASE
           WHEN s.r >= 4 AND s.f >= 4 AND s.m >= 4 THEN 'Champions'
           WHEN s.r >= 3 AND s.f >= 4              THEN 'Loyal'
           WHEN s.r <= 2 AND (s.f >= 4 OR s.m >= 4) THEN 'At risk'
           WHEN s.r >= 4                           THEN 'Recent'
           WHEN s.r <= 2                           THEN 'Hibernating'
           ELSE 'Needs attention'
       END AS rfm_group
FROM scored s
JOIN core.customers c USING (customer_id);

\echo ''
\echo '=== TODO 4: RFM - 20 khách có monetary cao nhất'
SELECT * FROM v_customer_rfm ORDER BY monetary DESC, customer_id LIMIT 20;

\echo '--- TODO 4b: tổng hợp theo nhóm RFM'
SELECT rfm_group,
       COUNT(*)                    AS customers,
       ROUND(AVG(recency_days), 1) AS avg_recency_days,
       ROUND(AVG(frequency), 2)    AS avg_frequency,
       ROUND(AVG(monetary), 0)     AS avg_monetary,
       SUM(monetary)               AS revenue,
       ROUND(100.0 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 2) AS revenue_pct
FROM v_customer_rfm
GROUP BY rfm_group
ORDER BY revenue DESC;

-- =====================================================================
-- TODO 5: cohort_month × activity_month.
-- cohort_month  = tháng có order completed ĐẦU TIÊN; activity_month = tháng có order completed.
-- GRAIN: 1 dòng / (cohort_month, activity_month). Đếm DISTINCT customer, không đếm order.
-- =====================================================================
CREATE OR REPLACE TEMP VIEW v_cohort AS
WITH activity AS (                  -- 1 dòng / (customer, tháng có mua)
    SELECT customer_id,
           date_trunc('month', order_date)::date AS activity_month,
           SUM(order_total) AS revenue
    FROM core.orders
    WHERE status = 'completed'
    GROUP BY 1, 2
),
with_cohort AS (
    SELECT *, MIN(activity_month) OVER (PARTITION BY customer_id) AS cohort_month
    FROM activity
),
cohort_size AS (
    SELECT cohort_month, COUNT(DISTINCT customer_id) AS cohort_customers
    FROM with_cohort
    GROUP BY cohort_month
)
SELECT w.cohort_month, w.activity_month,
       ((EXTRACT(YEAR FROM w.activity_month) - EXTRACT(YEAR FROM w.cohort_month)) * 12
        + EXTRACT(MONTH FROM w.activity_month) - EXTRACT(MONTH FROM w.cohort_month))::int AS month_number,
       s.cohort_customers,
       COUNT(DISTINCT w.customer_id) AS active_customers,
       ROUND(100.0 * COUNT(DISTINCT w.customer_id) / s.cohort_customers, 2) AS retention_pct,
       SUM(w.revenue) AS revenue
FROM with_cohort w
JOIN cohort_size s USING (cohort_month)
GROUP BY w.cohort_month, w.activity_month, s.cohort_customers;

\echo ''
\echo '=== TODO 5: cohort_month x activity_month'
SELECT * FROM v_cohort ORDER BY cohort_month, activity_month;

\echo '--- TODO 5b: ma trận retention % (M0 = tháng mua đầu tiên; "-" = chưa có dữ liệu)'
SELECT cohort_month, MAX(cohort_customers) AS customers,
       MAX(retention_pct) FILTER (WHERE month_number = 0) AS m0,
       MAX(retention_pct) FILTER (WHERE month_number = 1) AS m1,
       MAX(retention_pct) FILTER (WHERE month_number = 2) AS m2,
       MAX(retention_pct) FILTER (WHERE month_number = 3) AS m3,
       MAX(retention_pct) FILTER (WHERE month_number = 4) AS m4,
       MAX(retention_pct) FILTER (WHERE month_number = 5) AS m5
FROM v_cohort
GROUP BY cohort_month
ORDER BY cohort_month;

-- =====================================================================
-- PHẦN BỔ SUNG theo "Hướng dẫn thực hành Lab 3" (bản 14/12/2026): Lab 3.2, 3.5, 3.1 + 3.8
-- =====================================================================

-- =====================================================================
-- Lab 3.2: Window function giữ nguyên dòng.
-- GRAIN: 1 dòng / order completed. GROUP BY sẽ gộp còn 1 dòng; SUM() OVER () giữ đủ mọi order và chỉ
-- thêm cột tổng. LIMIT chỉ giới hạn hiển thị, window vẫn tính trên toàn bộ order completed.
-- =====================================================================
CREATE OR REPLACE TEMP VIEW v_order_with_total AS
SELECT order_id, customer_id, order_total,
       SUM(order_total) OVER () AS total_completed_revenue,
       ROUND(100.0 * order_total / SUM(order_total) OVER (), 4) AS pct_of_total
FROM core.orders
WHERE status = 'completed';

\echo ''
\echo '=== Lab 3.2: SUM() OVER () giữ nguyên từng order (20 dòng đầu)'
SELECT * FROM v_order_with_total ORDER BY order_id LIMIT 20;

-- =====================================================================
-- Lab 3.5: LAG / LEAD và MoM growth.
-- GRAIN: 1 dòng / tháng. Tháng đầu không có prev, tháng cuối không có next -> NULL.
-- LAG/LEAD lấy DÒNG liền kề, chỉ đúng là "tháng trước/sau" khi dữ liệu không hổng tháng
-- (kiểm tra ở phần đối soát). NULLIF tránh chia cho 0.
-- =====================================================================
CREATE OR REPLACE TEMP VIEW v_mom_growth AS
WITH monthly AS (                   -- 1 dòng / tháng
    SELECT date_trunc('month', order_date)::date AS month, SUM(order_total) AS revenue
    FROM core.orders
    WHERE status = 'completed'
    GROUP BY 1
),
with_neighbors AS (
    SELECT month, revenue,
           LAG(revenue)  OVER (ORDER BY month) AS prev_revenue,
           LEAD(revenue) OVER (ORDER BY month) AS next_revenue
    FROM monthly
)
SELECT month, revenue, prev_revenue, next_revenue,
       revenue - prev_revenue AS delta,
       ROUND(100.0 * (revenue - prev_revenue) / NULLIF(prev_revenue, 0), 2) AS mom_growth_pct
FROM with_neighbors;

\echo ''
\echo '=== Lab 3.5: LAG / LEAD và MoM growth'
SELECT * FROM v_mom_growth ORDER BY month;

-- =====================================================================
-- Lab 3.1 + 3.8: Daily KPI dataset cho dashboard (CTE nhiều bước).
-- GRAIN: 1 dòng / report_date (ngày có ít nhất 1 order completed).
-- METRIC:
--   total_orders, total_revenue, average_order_value : order completed, theo order_date
--   active_customers     : số khách KHÁC NHAU có order completed trong ngày
--   new_customers        : khách có order completed ĐẦU TIÊN đúng ngày đó
--   payment_success_rate : payment success / mọi payment, neo theo PAYMENT_DATE (không phải order_date)
-- Không lấy trung bình payment_success_rate các ngày để ra tỷ lệ toàn kỳ: mỗi ngày có số payment khác nhau.
-- =====================================================================
CREATE OR REPLACE TEMP VIEW v_daily_kpi AS
WITH completed AS (                 -- 1 dòng / order completed
    SELECT order_id, customer_id, order_date::date AS report_date, order_total
    FROM core.orders
    WHERE status = 'completed'
),
first_purchase AS (                 -- 1 dòng / customer
    SELECT customer_id, MIN(report_date) AS first_purchase_date
    FROM completed
    GROUP BY customer_id
),
daily_orders AS (                   -- 1 dòng / ngày
    SELECT c.report_date,
           COUNT(*)                      AS total_orders,
           SUM(c.order_total)            AS total_revenue,
           COUNT(DISTINCT c.customer_id) AS active_customers,
           COUNT(DISTINCT c.customer_id)
               FILTER (WHERE fp.first_purchase_date = c.report_date) AS new_customers,
           ROUND(AVG(c.order_total), 2)  AS average_order_value
    FROM completed c
    JOIN first_purchase fp USING (customer_id)
    GROUP BY c.report_date
),
daily_payments AS (                 -- 1 dòng / ngày thanh toán
    SELECT payment_date::date AS report_date,
           ROUND(100.0 * COUNT(*) FILTER (WHERE payment_status = 'success')
                 / NULLIF(COUNT(*), 0), 2) AS payment_success_rate
    FROM core.payments
    GROUP BY 1
)
SELECT d.report_date, d.total_orders, d.total_revenue, d.active_customers, d.new_customers,
       d.average_order_value, p.payment_success_rate
FROM daily_orders d
LEFT JOIN daily_payments p USING (report_date);   -- giữ cả ngày không có payment

\echo ''
\echo '=== Lab 3.8: Daily KPI dataset'
SELECT * FROM v_daily_kpi ORDER BY report_date;

-- =====================================================================
-- ĐỐI SOÁT: so kết quả các view ở trên với số tính trực tiếp từ bảng gốc
-- =====================================================================
\echo ''
\echo '=== ĐỐI SOÁT (mọi dòng phải PASS)'
WITH base AS (
    SELECT COUNT(*) AS orders, SUM(order_total) AS revenue, COUNT(DISTINCT customer_id) AS customers
    FROM core.orders WHERE status = 'completed'
),
checks (check_name, actual, expected) AS (
    SELECT 'TODO 1 tổng orders các tháng', (SELECT SUM(orders) FROM v_monthly_report), orders FROM base
    UNION ALL
    SELECT 'TODO 1 tổng revenue các tháng', (SELECT SUM(revenue) FROM v_monthly_report), revenue FROM base
    UNION ALL
    SELECT 'TODO 1 paid_revenue = payment success của order completed',
           (SELECT SUM(paid_revenue) FROM v_monthly_report),
           (SELECT SUM(p.amount) FROM core.payments p JOIN core.orders o USING (order_id)
             WHERE o.status = 'completed' AND p.payment_status = 'success')
    UNION ALL
    SELECT 'TODO 2 running_revenue ngày cuối = revenue',
           (SELECT running_revenue FROM v_running_revenue ORDER BY day DESC LIMIT 1), revenue FROM base
    UNION ALL
    SELECT 'TODO 2 số ngày liên tục, không hổng',
           (SELECT COUNT(*) FROM v_running_revenue), (SELECT MAX(day) - MIN(day) + 1 FROM v_running_revenue)
    UNION ALL
    SELECT 'TODO 2 month_to_date cuối tháng lệch revenue tháng (TODO 1)',
           (SELECT COUNT(*) FROM (SELECT date_trunc('month', day)::date AS month, MAX(month_to_date) AS mtd
                                  FROM v_running_revenue GROUP BY 1) x
             JOIN v_monthly_report r USING (month) WHERE x.mtd <> r.revenue), 0
    UNION ALL
    SELECT 'TODO 3 tổng revenue các product = revenue', (SELECT SUM(revenue) FROM v_product_rank), revenue FROM base
    UNION ALL
    SELECT 'TODO 3 số category có hạng 1 = số category có bán',
           (SELECT COUNT(DISTINCT category_name) FROM v_product_rank WHERE revenue_rank = 1),
           (SELECT COUNT(DISTINCT category_name) FROM v_product_rank)
    UNION ALL
    SELECT 'TODO 4 số customer = buyer completed', (SELECT COUNT(*) FROM v_customer_rfm), customers FROM base
    UNION ALL
    SELECT 'TODO 4 tổng frequency = orders', (SELECT SUM(frequency) FROM v_customer_rfm), orders FROM base
    UNION ALL
    SELECT 'TODO 4 tổng monetary = revenue', (SELECT SUM(monetary) FROM v_customer_rfm), revenue FROM base
    UNION ALL
    SELECT 'TODO 4 điểm R/F/M ngoài khoảng 1-5',
           (SELECT COUNT(*) FROM v_customer_rfm
             WHERE r NOT BETWEEN 1 AND 5 OR f NOT BETWEEN 1 AND 5 OR m NOT BETWEEN 1 AND 5), 0
    UNION ALL
    SELECT 'TODO 5 tổng khách M0 các cohort = buyer completed',
           (SELECT SUM(active_customers) FROM v_cohort WHERE month_number = 0), customers FROM base
    UNION ALL
    SELECT 'TODO 5 tổng revenue ma trận = revenue', (SELECT SUM(revenue) FROM v_cohort), revenue FROM base
    UNION ALL
    SELECT 'TODO 5 M0 phải = 100% (số cohort sai)',
           (SELECT COUNT(*) FROM v_cohort WHERE month_number = 0 AND retention_pct <> 100), 0
    UNION ALL
    SELECT 'TODO 5 khách active các cohort lệch customers tháng (TODO 1)',
           (SELECT COUNT(*) FROM (SELECT activity_month AS month, SUM(active_customers) AS n
                                  FROM v_cohort GROUP BY 1) x
             JOIN v_monthly_report r USING (month) WHERE x.n <> r.customers), 0
    UNION ALL
    SELECT 'Lab 3.2 số dòng = số order completed (không bị gộp)',
           (SELECT COUNT(*) FROM v_order_with_total), orders FROM base
    UNION ALL
    SELECT 'Lab 3.2 số dòng có cột tổng khác revenue',
           (SELECT COUNT(*) FROM v_order_with_total t WHERE t.total_completed_revenue <> b.revenue), 0 FROM base b
    UNION ALL
    SELECT 'Lab 3.5 số tháng liên tục, không hổng',
           (SELECT COUNT(*) FROM v_mom_growth),
           (SELECT COUNT(*) FROM generate_series((SELECT MIN(month) FROM v_mom_growth)::timestamp,
                                                 (SELECT MAX(month) FROM v_mom_growth)::timestamp, interval '1 month'))
    UNION ALL
    SELECT 'Lab 3.5 prev/next lệch revenue tháng liền kề (tháng đầu, cuối phải NULL)',
           (SELECT COUNT(*) FROM v_mom_growth g
             LEFT JOIN v_mom_growth p ON p.month = (g.month - interval '1 month')::date
             LEFT JOIN v_mom_growth n ON n.month = (g.month + interval '1 month')::date
             WHERE g.prev_revenue IS DISTINCT FROM p.revenue OR g.next_revenue IS DISTINCT FROM n.revenue), 0
    UNION ALL
    SELECT 'Lab 3.5 mom_growth_pct lệch mom_pct của TODO 1',
           (SELECT COUNT(*) FROM v_mom_growth g JOIN v_monthly_report r USING (month)
             WHERE g.mom_growth_pct IS DISTINCT FROM r.mom_pct), 0
    UNION ALL
    SELECT 'Lab 3.8 mỗi report_date đúng 1 dòng',
           (SELECT COUNT(*) FROM v_daily_kpi), (SELECT COUNT(DISTINCT report_date) FROM v_daily_kpi)
    UNION ALL
    SELECT 'Lab 3.8 tổng total_orders = orders', (SELECT SUM(total_orders) FROM v_daily_kpi), orders FROM base
    UNION ALL
    SELECT 'Lab 3.8 tổng total_revenue = revenue', (SELECT SUM(total_revenue) FROM v_daily_kpi), revenue FROM base
    UNION ALL
    SELECT 'Lab 3.8 tổng new_customers = buyer completed',
           (SELECT SUM(new_customers) FROM v_daily_kpi), customers FROM base
    UNION ALL
    SELECT 'Lab 3.8 ngày vi phạm new <= active <= orders',
           (SELECT COUNT(*) FROM v_daily_kpi
             WHERE new_customers > active_customers OR active_customers > total_orders), 0
    UNION ALL
    SELECT 'Lab 3.8 ngày có payment_success_rate ngoài 0-100',
           (SELECT COUNT(*) FROM v_daily_kpi WHERE payment_success_rate NOT BETWEEN 0 AND 100), 0
)
SELECT check_name, actual, expected,
       CASE WHEN actual = expected THEN 'PASS' ELSE 'FAIL' END AS result
FROM checks;
