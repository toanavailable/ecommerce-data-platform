-- =====================================================================
-- Lab 1 - Kiểm chứng: bản ghi sai phải bị constraint từ chối
-- Chạy:  docker compose exec -T postgres psql -U de_user -d ecommerce \
--          -f /sql/student/01_test_constraints.sql
--
-- Toàn bộ chạy trong 1 transaction và ROLLBACK ở cuối -> không để lại dữ liệu
-- (Lab 1 không nạp seed data). Mỗi câu sai bọc trong SAVEPOINT.
-- Kỳ vọng: mỗi TEST in ra ERROR ... violates ... constraint.
-- =====================================================================

\set ON_ERROR_STOP off
BEGIN;

\echo '== Dữ liệu hợp lệ dùng làm bảng cha (sẽ ROLLBACK)'
INSERT INTO core.categories (category_id, category_name)
VALUES ('CAT001', 'Electronics');
INSERT INTO core.customers (customer_id, full_name, email, city, customer_segment)
VALUES ('CUS000001', 'Nguyen Van An', 'an.nguyen@example.com', 'Ha Noi', 'retail');
INSERT INTO core.products (product_id, category_id, product_name, unit_price, cost_price)
VALUES ('PRD000001', 'CAT001', 'Smartphone X', 10000000, 8000000);
INSERT INTO core.orders (order_id, customer_id, order_date, status, channel, order_total)
VALUES ('ORD000001', 'CUS000001', '2026-12-01 10:00:00+07', 'confirmed', 'web', 9500000);
INSERT INTO core.order_items (order_item_id, order_id, product_id, quantity, unit_price, discount_amount)
VALUES ('ITM00000001', 'ORD000001', 'PRD000001', 1, 10000000, 500000);
INSERT INTO core.payments (payment_id, order_id, payment_date, payment_method, payment_status, amount)
VALUES ('PAY000001', 'ORD000001', '2026-12-01 10:05:00+07', 'card', 'success', 9500000);

SELECT 'categories' AS table_name, count(*) FROM core.categories
UNION ALL SELECT 'customers', count(*) FROM core.customers
UNION ALL SELECT 'products', count(*) FROM core.products
UNION ALL SELECT 'orders', count(*) FROM core.orders
UNION ALL SELECT 'order_items', count(*) FROM core.order_items
UNION ALL SELECT 'payments', count(*) FROM core.payments;

\echo ''
\echo '== TEST 01 [CHECK] quantity = 0 (rule 4)'
SAVEPOINT t;
INSERT INTO core.order_items (order_item_id, order_id, product_id, quantity, unit_price)
VALUES ('ITM00000002', 'ORD000001', 'PRD000001', 0, 10000000);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 02 [CHECK] discount vượt gross amount (rule 4)'
SAVEPOINT t;
INSERT INTO core.order_items (order_item_id, order_id, product_id, quantity, unit_price, discount_amount)
VALUES ('ITM00000003', 'ORD000001', 'PRD000001', 1, 100000, 200000);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 03 [CHECK] giá bán âm (rule 2)'
SAVEPOINT t;
INSERT INTO core.products (product_id, category_id, product_name, unit_price, cost_price)
VALUES ('PRD000002', 'CAT001', 'Bad price', -1, 0);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 04 [CHECK] order status ngoài danh mục (rule 5)'
SAVEPOINT t;
INSERT INTO core.orders (order_id, customer_id, order_date, status, channel, order_total)
VALUES ('ORD000002', 'CUS000001', '2026-12-02 09:00:00+07', 'delivered', 'web', 100000);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 05 [CHECK] payment status ngoài danh mục (rule 6)'
SAVEPOINT t;
INSERT INTO core.payments (payment_id, order_id, payment_date, payment_method, payment_status, amount)
VALUES ('PAY000002', 'ORD000001', '2026-12-01 11:00:00+07', 'card', 'done', 100);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 06 [CHECK] payment amount âm'
SAVEPOINT t;
INSERT INTO core.payments (payment_id, order_id, payment_date, payment_method, payment_status, amount)
VALUES ('PAY000003', 'ORD000001', '2026-12-01 11:00:00+07', 'cash', 'success', -50000);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 07 [TRIGGER] payment_date trước order_date (rule 7)'
SAVEPOINT t;
INSERT INTO core.payments (payment_id, order_id, payment_date, payment_method, payment_status, amount)
VALUES ('PAY000004', 'ORD000001', '2026-11-30 08:00:00+07', 'cash', 'success', 100000);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 08 [FK] payment tham chiếu order không tồn tại (rule 7)'
SAVEPOINT t;
INSERT INTO core.payments (payment_id, order_id, payment_date, payment_method, payment_status, amount)
VALUES ('PAY000005', 'ORD999999', '2026-12-01 11:00:00+07', 'cash', 'success', 100000);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 09 [FK] order của customer không tồn tại (rule 3)'
SAVEPOINT t;
INSERT INTO core.orders (order_id, customer_id, order_date, channel, order_total)
VALUES ('ORD000003', 'CUS999999', '2026-12-02 09:00:00+07', 'web', 100000);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 10 [UNIQUE] email trùng (rule 1)'
SAVEPOINT t;
INSERT INTO core.customers (customer_id, full_name, email, customer_segment)
VALUES ('CUS000002', 'Tran Thi Binh', 'an.nguyen@example.com', 'retail');
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 11 [PK] customer_id trùng (rule 1, rerun không tạo duplicate)'
SAVEPOINT t;
INSERT INTO core.customers (customer_id, full_name, email, customer_segment)
VALUES ('CUS000001', 'Duplicate', 'dup@example.com', 'retail');
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 12 [CHECK] ID sai định dạng data contract'
SAVEPOINT t;
INSERT INTO core.categories (category_id, category_name)
VALUES ('CAT0001', 'Wrong id format');
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 13 [CHECK] email sai định dạng (rule 1)'
SAVEPOINT t;
INSERT INTO core.customers (customer_id, full_name, email, customer_segment)
VALUES ('CUS000004', 'Bad Email', 'not-an-email', 'retail');
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 14 [NOT NULL] order thiếu channel'
SAVEPOINT t;
INSERT INTO core.orders (order_id, customer_id, order_date, channel, order_total)
VALUES ('ORD000004', 'CUS000001', '2026-12-02 09:00:00+07', NULL, 100000);
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 15 [NOT NULL] order quên nhập order_total (không tự thành 0)'
SAVEPOINT t;
INSERT INTO core.orders (order_id, customer_id, order_date, channel)
VALUES ('ORD000005', 'CUS000001', '2026-12-02 09:00:00+07', 'web');
ROLLBACK TO SAVEPOINT t;

\echo ''
\echo '== TEST 16 [NOT NULL] customer thiếu customer_segment'
SAVEPOINT t;
INSERT INTO core.customers (customer_id, full_name, email)
VALUES ('CUS000005', 'No Segment', 'no.segment@example.com');
ROLLBACK TO SAVEPOINT t;

ROLLBACK;
\echo ''
\echo '== Đã ROLLBACK toàn bộ: schema core vẫn trống (0 dòng mỗi bảng)'
SELECT 'categories' AS table_name, count(*) FROM core.categories
UNION ALL SELECT 'customers', count(*) FROM core.customers
UNION ALL SELECT 'products', count(*) FROM core.products
UNION ALL SELECT 'orders', count(*) FROM core.orders
UNION ALL SELECT 'order_items', count(*) FROM core.order_items
UNION ALL SELECT 'payments', count(*) FROM core.payments;
