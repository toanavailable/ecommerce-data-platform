-- =====================================================================
-- Lab 4: Sales Data Mart (Star Schema, schema mart)
-- Cần seed đã nạp vào core (bash scripts/bootstrap.sh). Chạy:
--   docker compose exec -T postgres psql -U de_user -d ecommerce -f /sql/student/04_data_mart.sql
--
-- File gồm: A. DDL   B. Load dimension -> fact   C. KPI từ mart   D. 5 đối soát OLTP <-> mart
-- Chạy lại file này = refresh mart: DDL dùng IF NOT EXISTS, load dùng ON CONFLICT (upsert).
-- Có đối soát nào FAIL thì script dừng với exit code khác 0.
-- Thiết kế và ERD: docs/data_mart_design.md, database/sales_mart.dbml
-- =====================================================================
\set ON_ERROR_STOP on
\pset null '-'
SET timezone = 'Asia/Ho_Chi_Minh';   -- date_key tính theo ngày giờ VN, giống Lab 2 và Lab 3

-- =====================================================================
-- TODO: Xác định grain trước khi viết DDL
--   Process : SALES (một sản phẩm xuất hiện trong một đơn hàng)
--   Grain   : 1 dòng fact_sales = 1 core.order_items
--   Dims    : date (ngày đặt hàng), customer, product, payment_method, order_status
--   Facts   : quantity, gross_amount, discount_amount, net_amount  (đều cộng dồn được)
--             + unit_price: giá tại lúc mua, KHÔNG cộng dồn (dùng AVG hoặc SUM(gross)/SUM(quantity))
--   Order có N item -> N dòng fact, nên số đơn phải dùng COUNT(DISTINCT order_id).
--   Fact giữ MỌI trạng thái đơn; Revenue = SUM(net_amount) của đơn 'completed'.
-- =====================================================================

-- =====================================================================
-- A. DDL
-- TODO: Tạo dim_date, dim_customer, dim_product, dim_payment_method, dim_order_status
-- =====================================================================
CREATE SCHEMA IF NOT EXISTS mart;

CREATE TABLE IF NOT EXISTS mart.dim_date (
    date_key     INT         PRIMARY KEY,            -- YYYYMMDD
    full_date    DATE        NOT NULL UNIQUE,
    day_num      SMALLINT    NOT NULL,
    month_num    SMALLINT    NOT NULL,
    quarter_num  SMALLINT    NOT NULL,
    year_num     SMALLINT    NOT NULL,
    day_of_week  SMALLINT    NOT NULL,               -- ISO: 1 = thứ Hai ... 7 = Chủ nhật
    is_weekend   BOOLEAN     NOT NULL
);

-- SCD Type 1: chỉ giữ trạng thái hiện tại. Không đưa email, phone vào mart (không cần cho phân tích).
CREATE TABLE IF NOT EXISTS mart.dim_customer (
    customer_sk       BIGSERIAL    PRIMARY KEY,
    customer_id       VARCHAR(12)  NOT NULL UNIQUE,  -- natural key
    full_name         VARCHAR(150) NOT NULL,
    city              VARCHAR(100),
    customer_segment  VARCHAR(30)  NOT NULL,
    customer_status   VARCHAR(20)  NOT NULL
);

-- Denormalize: category nằm luôn trong dim_product, truy vấn không cần join thêm bảng.
CREATE TABLE IF NOT EXISTS mart.dim_product (
    product_sk     BIGSERIAL    PRIMARY KEY,
    product_id     VARCHAR(12)  NOT NULL UNIQUE,     -- natural key
    product_name   VARCHAR(200) NOT NULL,
    category_id    VARCHAR(10)  NOT NULL,
    category_name  VARCHAR(100) NOT NULL
);

CREATE TABLE IF NOT EXISTS mart.dim_payment_method (
    payment_method_sk  BIGSERIAL   PRIMARY KEY,
    payment_method     VARCHAR(20) NOT NULL UNIQUE   -- có thêm 'unknown' cho đơn chưa có payment
);

CREATE TABLE IF NOT EXISTS mart.dim_order_status (
    order_status_sk  BIGSERIAL   PRIMARY KEY,
    order_status     VARCHAR(20) NOT NULL UNIQUE
);

-- TODO: Tạo fact_sales
-- Mọi khóa dimension đều NOT NULL: thiếu dimension thì load báo lỗi, không âm thầm mất dòng.
-- Mart tạo từ bản cũ (chưa có unit_price): fact dựng lại được hoàn toàn từ core,
-- nên xóa bảng để CREATE bên dưới tạo lại theo cấu trúc mới; dimension giữ nguyên.
DO $$
BEGIN
    IF to_regclass('mart.fact_sales') IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'mart' AND table_name = 'fact_sales' AND column_name = 'unit_price')
    THEN
        RAISE NOTICE 'mart.fact_sales thiếu cột unit_price: xóa để tạo lại';
        DROP TABLE mart.fact_sales;
    END IF;
END $$;

CREATE TABLE IF NOT EXISTS mart.fact_sales (
    sales_key          BIGSERIAL     PRIMARY KEY,
    order_item_id      VARCHAR(16)   NOT NULL UNIQUE, -- giữ đúng grain + làm khóa cho ON CONFLICT
    order_id           VARCHAR(12)   NOT NULL,        -- degenerate dimension, dùng COUNT(DISTINCT)
    date_key           INT           NOT NULL REFERENCES mart.dim_date (date_key),
    customer_sk        BIGINT        NOT NULL REFERENCES mart.dim_customer (customer_sk),
    product_sk         BIGINT        NOT NULL REFERENCES mart.dim_product (product_sk),
    payment_method_sk  BIGINT        NOT NULL REFERENCES mart.dim_payment_method (payment_method_sk),
    order_status_sk    BIGINT        NOT NULL REFERENCES mart.dim_order_status (order_status_sk),
    quantity           INT           NOT NULL CHECK (quantity > 0),
    unit_price         NUMERIC(14,2) NOT NULL CHECK (unit_price >= 0),  -- giá tại lúc mua (order_items), không cộng dồn
    gross_amount       NUMERIC(14,2) NOT NULL CHECK (gross_amount >= 0),
    discount_amount    NUMERIC(14,2) NOT NULL CHECK (discount_amount >= 0),
    net_amount         NUMERIC(14,2) NOT NULL,
    CONSTRAINT ck_fact_sales_gross CHECK (gross_amount = quantity * unit_price),
    CONSTRAINT ck_fact_sales_net   CHECK (net_amount = gross_amount - discount_amount)
);

CREATE INDEX IF NOT EXISTS idx_fact_sales_order_id          ON mart.fact_sales (order_id);
CREATE INDEX IF NOT EXISTS idx_fact_sales_date_key          ON mart.fact_sales (date_key);
CREATE INDEX IF NOT EXISTS idx_fact_sales_customer_sk       ON mart.fact_sales (customer_sk);
CREATE INDEX IF NOT EXISTS idx_fact_sales_product_sk        ON mart.fact_sales (product_sk);

-- =====================================================================
-- B. LOAD / REFRESH: dimension trước, fact sau (fact cần surrogate key)
-- Một transaction: lỗi giữa chừng thì mart giữ nguyên dữ liệu của lần load trước.
-- Điều kiện IS DISTINCT FROM: chỉ ghi lại dòng thực sự thay đổi.
-- =====================================================================
\echo ''
\echo '=== B. LOAD (số dòng INSERT = dòng mới + dòng có thay đổi)'
-- REPEATABLE READ: mọi câu lệnh đọc cùng một thời điểm của core, kể cả khi OLTP đang ghi.
BEGIN ISOLATION LEVEL REPEATABLE READ;

\echo '--- 1. dim_date (sinh lịch 2025-2027, không phụ thuộc source)'
INSERT INTO mart.dim_date (date_key, full_date, day_num, month_num, quarter_num, year_num, day_of_week, is_weekend)
SELECT to_char(d, 'YYYYMMDD')::int, d::date,
       EXTRACT(DAY FROM d), EXTRACT(MONTH FROM d), EXTRACT(QUARTER FROM d), EXTRACT(YEAR FROM d),
       EXTRACT(ISODOW FROM d), EXTRACT(ISODOW FROM d) IN (6, 7)
FROM generate_series(timestamp '2025-01-01', timestamp '2027-12-31', interval '1 day') AS d
ON CONFLICT (date_key) DO NOTHING;

\echo '--- 2. dim_customer'
INSERT INTO mart.dim_customer AS t (customer_id, full_name, city, customer_segment, customer_status)
SELECT customer_id, full_name, city, customer_segment, status
FROM core.customers
ORDER BY customer_id
ON CONFLICT (customer_id) DO UPDATE
SET full_name = EXCLUDED.full_name, city = EXCLUDED.city,
    customer_segment = EXCLUDED.customer_segment, customer_status = EXCLUDED.customer_status
WHERE (t.full_name, t.city, t.customer_segment, t.customer_status)
      IS DISTINCT FROM (EXCLUDED.full_name, EXCLUDED.city, EXCLUDED.customer_segment, EXCLUDED.customer_status);

\echo '--- 3. dim_product (kèm category)'
INSERT INTO mart.dim_product AS t (product_id, product_name, category_id, category_name)
SELECT p.product_id, p.product_name, c.category_id, c.category_name
FROM core.products p
JOIN core.categories c USING (category_id)
ORDER BY p.product_id
ON CONFLICT (product_id) DO UPDATE
SET product_name = EXCLUDED.product_name, category_id = EXCLUDED.category_id, category_name = EXCLUDED.category_name
WHERE (t.product_name, t.category_id, t.category_name)
      IS DISTINCT FROM (EXCLUDED.product_name, EXCLUDED.category_id, EXCLUDED.category_name);

\echo '--- 4. dim_payment_method, dim_order_status'
INSERT INTO mart.dim_payment_method (payment_method)
SELECT 'unknown'
UNION
SELECT payment_method FROM core.payments
ORDER BY 1
ON CONFLICT (payment_method) DO NOTHING;

INSERT INTO mart.dim_order_status (order_status)
SELECT DISTINCT status FROM core.orders
ORDER BY 1
ON CONFLICT (order_status) DO NOTHING;

\echo '--- 5. fact_sales: xóa item không còn ở nguồn, rồi upsert'
DELETE FROM mart.fact_sales f
WHERE NOT EXISTS (SELECT 1 FROM core.order_items oi WHERE oi.order_item_id = f.order_item_id);

WITH latest_payment AS (            -- 1 dòng / order: payment gần nhất, để join không nhân dòng fact
    SELECT DISTINCT ON (order_id) order_id, payment_method
    FROM core.payments
    ORDER BY order_id, payment_date DESC, payment_id DESC
)
INSERT INTO mart.fact_sales AS t
       (order_item_id, order_id, date_key, customer_sk, product_sk, payment_method_sk, order_status_sk,
        quantity, unit_price, gross_amount, discount_amount, net_amount)
SELECT oi.order_item_id, oi.order_id,
       dd.date_key, dc.customer_sk, dp.product_sk, dpm.payment_method_sk, dos.order_status_sk,
       oi.quantity,
       oi.unit_price,
       oi.quantity * oi.unit_price,
       oi.discount_amount,
       oi.quantity * oi.unit_price - oi.discount_amount
FROM core.order_items oi
JOIN core.orders o USING (order_id)
LEFT JOIN latest_payment lp USING (order_id)
-- LEFT JOIN dimension: thiếu khóa -> NULL -> vi phạm NOT NULL -> load dừng thay vì mất dòng
LEFT JOIN mart.dim_date           dd  ON dd.full_date       = o.order_date::date
LEFT JOIN mart.dim_customer       dc  ON dc.customer_id     = o.customer_id
LEFT JOIN mart.dim_product        dp  ON dp.product_id      = oi.product_id
LEFT JOIN mart.dim_payment_method dpm ON dpm.payment_method = COALESCE(lp.payment_method, 'unknown')
LEFT JOIN mart.dim_order_status   dos ON dos.order_status   = o.status
ORDER BY oi.order_item_id
ON CONFLICT (order_item_id) DO UPDATE
SET order_id = EXCLUDED.order_id, date_key = EXCLUDED.date_key, customer_sk = EXCLUDED.customer_sk,
    product_sk = EXCLUDED.product_sk, payment_method_sk = EXCLUDED.payment_method_sk,
    order_status_sk = EXCLUDED.order_status_sk, quantity = EXCLUDED.quantity, unit_price = EXCLUDED.unit_price,
    gross_amount = EXCLUDED.gross_amount, discount_amount = EXCLUDED.discount_amount,
    net_amount = EXCLUDED.net_amount
WHERE (t.order_id, t.date_key, t.customer_sk, t.product_sk, t.payment_method_sk, t.order_status_sk,
       t.quantity, t.unit_price, t.gross_amount, t.discount_amount, t.net_amount)
      IS DISTINCT FROM
      (EXCLUDED.order_id, EXCLUDED.date_key, EXCLUDED.customer_sk, EXCLUDED.product_sk,
       EXCLUDED.payment_method_sk, EXCLUDED.order_status_sk,
       EXCLUDED.quantity, EXCLUDED.unit_price, EXCLUDED.gross_amount, EXCLUDED.discount_amount, EXCLUDED.net_amount);

COMMIT;
ANALYZE mart.dim_date, mart.dim_customer, mart.dim_product, mart.dim_payment_method, mart.dim_order_status, mart.fact_sales;

\echo '--- Số dòng trong mart'
SELECT 'dim_date' AS table_name, COUNT(*) AS rows FROM mart.dim_date
UNION ALL SELECT 'dim_customer',       COUNT(*) FROM mart.dim_customer
UNION ALL SELECT 'dim_product',        COUNT(*) FROM mart.dim_product
UNION ALL SELECT 'dim_payment_method', COUNT(*) FROM mart.dim_payment_method
UNION ALL SELECT 'dim_order_status',   COUNT(*) FROM mart.dim_order_status
UNION ALL SELECT 'fact_sales',         COUNT(*) FROM mart.fact_sales;

-- =====================================================================
-- C. KPI TỪ MART (chỉ đọc schema mart)
-- Revenue = SUM(net_amount) đơn completed; Orders = COUNT(DISTINCT order_id); AOV = Revenue / Orders
-- =====================================================================
\echo ''
\echo '=== C1. Revenue, orders, AOV theo tháng'
SELECT d.year_num, d.month_num,
       SUM(f.net_amount)          AS revenue,
       COUNT(DISTINCT f.order_id) AS orders,
       ROUND(SUM(f.net_amount) / COUNT(DISTINCT f.order_id), 2) AS aov,
       SUM(f.quantity)            AS units
FROM mart.fact_sales f
JOIN mart.dim_date d         USING (date_key)
JOIN mart.dim_order_status s USING (order_status_sk)
WHERE s.order_status = 'completed'
GROUP BY d.year_num, d.month_num
ORDER BY 1, 2;

\echo '=== C2. Revenue theo category'
SELECT p.category_name,
       SUM(f.gross_amount)    AS gross,
       SUM(f.discount_amount) AS discount,
       SUM(f.net_amount)      AS revenue,
       ROUND(100.0 * SUM(f.net_amount) / SUM(SUM(f.net_amount)) OVER (), 2) AS revenue_pct
FROM mart.fact_sales f
JOIN mart.dim_product p      USING (product_sk)
JOIN mart.dim_order_status s USING (order_status_sk)
WHERE s.order_status = 'completed'
GROUP BY p.category_id, p.category_name
ORDER BY revenue DESC;

\echo '=== C3. Revenue theo customer segment'
SELECT c.customer_segment,
       COUNT(DISTINCT f.customer_sk) AS buyers,
       COUNT(DISTINCT f.order_id)    AS orders,
       SUM(f.net_amount)             AS revenue,
       ROUND(SUM(f.net_amount) / COUNT(DISTINCT f.customer_sk), 0) AS revenue_per_buyer
FROM mart.fact_sales f
JOIN mart.dim_customer c     USING (customer_sk)
JOIN mart.dim_order_status s USING (order_status_sk)
WHERE s.order_status = 'completed'
GROUP BY c.customer_segment
ORDER BY revenue DESC;

\echo '=== C4. Đơn completed theo payment method (method của payment gần nhất, KHÔNG có nghĩa là đã thu tiền)'
SELECT m.payment_method,
       COUNT(DISTINCT f.order_id) AS orders,
       SUM(f.net_amount)          AS revenue
FROM mart.fact_sales f
JOIN mart.dim_payment_method m USING (payment_method_sk)
JOIN mart.dim_order_status s   USING (order_status_sk)
WHERE s.order_status = 'completed'
GROUP BY m.payment_method
ORDER BY revenue DESC;

\echo '=== C5. Số đơn và giá trị đơn theo trạng thái (mọi đơn)'
SELECT s.order_status,
       COUNT(DISTINCT f.order_id) AS orders,
       SUM(f.net_amount)          AS net_amount
FROM mart.fact_sales f
JOIN mart.dim_order_status s USING (order_status_sk)
GROUP BY s.order_status
ORDER BY orders DESC;

-- =====================================================================
-- D. TODO: Viết 5 query đối soát OLTP <-> Data Mart (tolerance = 0)
-- =====================================================================
DROP TABLE IF EXISTS pg_temp.recon;
CREATE TEMP TABLE recon (id serial, check_name text, oltp numeric, mart numeric);

-- Đối soát 1: số lượng
INSERT INTO recon (check_name, oltp, mart)
SELECT v.check_name, v.oltp, v.mart
FROM (SELECT COUNT(*) AS items, COUNT(DISTINCT oi.order_id) AS orders,
             COUNT(DISTINCT o.customer_id) AS customers, COUNT(DISTINCT oi.product_id) AS products
      FROM core.order_items oi JOIN core.orders o USING (order_id)) a
CROSS JOIN
     (SELECT COUNT(*) AS items, COUNT(DISTINCT order_id) AS orders,
             COUNT(DISTINCT customer_sk) AS customers, COUNT(DISTINCT product_sk) AS products
      FROM mart.fact_sales) b
CROSS JOIN LATERAL (VALUES
    ('1. COUNT order_items = COUNT fact_sales', a.items,     b.items),
    ('1. Distinct order_id',                    a.orders,    b.orders),
    ('1. Distinct customer',                    a.customers, b.customers),
    ('1. Distinct product',                     a.products,  b.products)) AS v (check_name, oltp, mart);

-- Đối soát 2: khóa dimension. FK chỉ chứng minh khóa TỒN TẠI, nên kiểm tra thêm khóa trỏ ĐÚNG dòng nguồn.
INSERT INTO recon (check_name, oltp, mart)
SELECT '2. Fact thiếu dimension key (orphan)', 0, COUNT(*)
FROM mart.fact_sales f
LEFT JOIN mart.dim_date d            USING (date_key)
LEFT JOIN mart.dim_customer c        USING (customer_sk)
LEFT JOIN mart.dim_product p         USING (product_sk)
LEFT JOIN mart.dim_payment_method m  USING (payment_method_sk)
LEFT JOIN mart.dim_order_status s    USING (order_status_sk)
WHERE d.date_key IS NULL OR c.customer_sk IS NULL OR p.product_sk IS NULL
   OR m.payment_method_sk IS NULL OR s.order_status_sk IS NULL;

INSERT INTO recon (check_name, oltp, mart)
SELECT '2. Fact trỏ sai ngày/customer/product/status/payment', 0, COUNT(*)
FROM mart.fact_sales f
JOIN mart.dim_date d            USING (date_key)
JOIN mart.dim_customer c        USING (customer_sk)
JOIN mart.dim_product p         USING (product_sk)
JOIN mart.dim_payment_method m  USING (payment_method_sk)
JOIN mart.dim_order_status s    USING (order_status_sk)
JOIN core.order_items oi ON oi.order_item_id = f.order_item_id
JOIN core.orders o       ON o.order_id = oi.order_id
WHERE f.order_id <> oi.order_id OR d.full_date <> o.order_date::date OR c.customer_id <> o.customer_id
   OR p.product_id <> oi.product_id OR s.order_status <> o.status
   OR m.payment_method <> COALESCE((SELECT pay.payment_method FROM core.payments pay WHERE pay.order_id = o.order_id
                                    ORDER BY pay.payment_date DESC, pay.payment_id DESC LIMIT 1), 'unknown');

-- Đối soát 3: giá trị
INSERT INTO recon (check_name, oltp, mart)
SELECT v.check_name, v.oltp, v.mart
FROM (SELECT SUM(quantity) AS qty, SUM(quantity * unit_price) AS gross, SUM(discount_amount) AS discount,
             SUM(quantity * unit_price - discount_amount) AS net
      FROM core.order_items) a
CROSS JOIN
     (SELECT SUM(quantity) AS qty, SUM(gross_amount) AS gross, SUM(discount_amount) AS discount, SUM(net_amount) AS net
      FROM mart.fact_sales) b
CROSS JOIN LATERAL (VALUES
    ('3. SUM quantity', a.qty, b.qty), ('3. SUM gross', a.gross, b.gross),
    ('3. SUM discount', a.discount, b.discount), ('3. SUM net', a.net, b.net)) AS v (check_name, oltp, mart);

-- So từng dòng: SUM khớp vẫn có thể che lệch bù trừ giữa các item
INSERT INTO recon (check_name, oltp, mart)
SELECT '3. Item lệch quantity/unit_price/discount/net', 0, COUNT(*)
FROM core.order_items oi
JOIN mart.fact_sales f USING (order_item_id)
WHERE (oi.quantity, oi.unit_price, oi.discount_amount, oi.quantity * oi.unit_price - oi.discount_amount)
      IS DISTINCT FROM (f.quantity, f.unit_price, f.discount_amount, f.net_amount);

-- OLTP tính từ orders.order_total (grain order), mart tính từ item: hai đường tính độc lập
INSERT INTO recon (check_name, oltp, mart)
SELECT '3. Số order lệch order_total và SUM(net_amount)', 0, COUNT(*)
FROM core.orders o
FULL JOIN (SELECT order_id, SUM(net_amount) AS net FROM mart.fact_sales GROUP BY order_id) f USING (order_id)
WHERE o.order_total IS DISTINCT FROM f.net;

-- Đối soát 4: revenue và số đơn completed theo tháng
\echo ''
\echo '=== D4. Revenue và orders completed theo tháng: OLTP so với mart'
CREATE OR REPLACE TEMP VIEW recon_month AS
WITH oltp AS (
    SELECT date_trunc('month', order_date)::date AS month, SUM(order_total) AS revenue, COUNT(*) AS orders
    FROM core.orders WHERE status = 'completed' GROUP BY 1
),
dm AS (
    SELECT make_date(d.year_num, d.month_num, 1) AS month, SUM(f.net_amount) AS revenue,
           COUNT(DISTINCT f.order_id) AS orders
    FROM mart.fact_sales f
    JOIN mart.dim_date d         USING (date_key)
    JOIN mart.dim_order_status s USING (order_status_sk)
    WHERE s.order_status = 'completed' GROUP BY 1
)
SELECT month, oltp.revenue AS oltp_revenue, dm.revenue AS mart_revenue,
       COALESCE(dm.revenue, 0) - COALESCE(oltp.revenue, 0) AS revenue_diff,
       oltp.orders AS oltp_orders, dm.orders AS mart_orders,
       COALESCE(dm.orders, 0) - COALESCE(oltp.orders, 0) AS orders_diff
FROM oltp FULL JOIN dm USING (month);

SELECT * FROM recon_month ORDER BY month;

INSERT INTO recon (check_name, oltp, mart)
SELECT '4. Revenue completed toàn kỳ', SUM(oltp_revenue), SUM(mart_revenue) FROM recon_month
UNION ALL
SELECT '4. Số tháng lệch revenue hoặc orders', 0, COUNT(*) FROM recon_month WHERE revenue_diff <> 0 OR orders_diff <> 0;

-- Đối soát 5: xếp hạng category
\echo '=== D5. Top 5 category: OLTP so với mart'
CREATE OR REPLACE TEMP VIEW recon_category AS
WITH oltp AS (
    SELECT p.category_id, SUM(oi.quantity * oi.unit_price - oi.discount_amount) AS revenue
    FROM core.orders o JOIN core.order_items oi USING (order_id) JOIN core.products p USING (product_id)
    WHERE o.status = 'completed' GROUP BY 1
),
dm AS (
    SELECT p.category_id, SUM(f.net_amount) AS revenue
    FROM mart.fact_sales f JOIN mart.dim_product p USING (product_sk) JOIN mart.dim_order_status s USING (order_status_sk)
    WHERE s.order_status = 'completed' GROUP BY 1
),
o AS (SELECT *, RANK() OVER (ORDER BY revenue DESC) AS rnk FROM oltp),
m AS (SELECT *, RANK() OVER (ORDER BY revenue DESC) AS rnk FROM dm)
SELECT category_id, o.rnk AS oltp_rank, m.rnk AS mart_rank, o.revenue AS oltp_revenue, m.revenue AS mart_revenue
FROM o FULL JOIN m USING (category_id);

SELECT r.oltp_rank, r.mart_rank, c.category_name, r.oltp_revenue, r.mart_revenue
FROM recon_category r LEFT JOIN core.categories c USING (category_id)
WHERE LEAST(r.oltp_rank, r.mart_rank) <= 5
ORDER BY LEAST(r.oltp_rank, r.mart_rank), category_id;

INSERT INTO recon (check_name, oltp, mart)
SELECT '5. Số category lệch hạng hoặc revenue', 0, COUNT(*) FROM recon_category
WHERE oltp_rank IS DISTINCT FROM mart_rank OR oltp_revenue IS DISTINCT FROM mart_revenue;

\echo '=== Sample 5 order ngẫu nhiên: order_total (OLTP) so với SUM(net_amount) (mart)'
SELECT o.order_id, o.status, o.order_total, f.items, f.net AS mart_net, f.net - o.order_total AS diff
FROM (SELECT * FROM core.orders ORDER BY random() LIMIT 5) o
LEFT JOIN (SELECT order_id, COUNT(*) AS items, SUM(net_amount) AS net FROM mart.fact_sales GROUP BY order_id) f USING (order_id)
ORDER BY o.order_id;

\echo ''
\echo '=== D. TỔNG HỢP ĐỐI SOÁT (mọi dòng phải PASS)'
SELECT check_name, oltp, mart, CASE WHEN oltp = mart THEN 'PASS' ELSE 'FAIL' END AS result
FROM recon ORDER BY id;

DO $$
DECLARE n int;
BEGIN
    SELECT COUNT(*) INTO n FROM recon WHERE (oltp = mart) IS NOT TRUE;
    IF n > 0 THEN
        RAISE EXCEPTION 'Đối soát OLTP <-> mart: % phép kiểm tra FAIL', n;
    END IF;
END $$;
