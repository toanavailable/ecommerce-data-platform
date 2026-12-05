-- =====================================================================
-- Test: dữ liệu vi phạm business rule phải bị database chặn (Session 01 Bonus)
-- Chạy: psql -U de_user -d ecommerce -f sql/student/test_constraints.sql
--
-- Toàn bộ chạy trong 1 transaction và ROLLBACK ở cuối -> không để lại dữ liệu.
-- Mỗi câu INSERT/UPDATE sai được bọc trong SAVEPOINT để lỗi không làm hỏng transaction.
-- Kỳ vọng: mỗi test in ra ERROR ... violates check constraint / foreign key / not-null.
-- =====================================================================

\set ON_ERROR_STOP off
BEGIN;

\echo '== Chuẩn bị dữ liệu hợp lệ'
INSERT INTO core.categories (category_code, category_name)
VALUES ('CAT000001', 'Điện thoại');
INSERT INTO core.customers (customer_code, full_name, email, customer_segment, city)
VALUES ('CUS000001', 'Nguyễn Văn An', 'an.nguyen@example.com', 'new', 'Hà Nội');
INSERT INTO core.products (product_code, category_id, product_name, unit_price, cost_price)
SELECT 'PRD000001', category_id, 'Smartphone X', 10000000, 8000000
FROM core.categories WHERE category_code = 'CAT000001';
INSERT INTO core.orders (order_code, customer_id, order_status_id, order_date, channel, total_amount)
SELECT 'ORD000001', c.customer_id, s.order_status_id, NOW() - INTERVAL '1 day', 'web', 10000000
FROM core.customers c, core.order_status s
WHERE c.customer_code = 'CUS000001' AND s.status_code = 'pending';
\echo '-> 4 INSERT hợp lệ ở trên phải thành công (DEFAULT tự điền created_at, updated_at, status...)'
SELECT customer_code, status, source_system, created_at IS NOT NULL AS created_at_filled
FROM core.customers WHERE customer_code = 'CUS000001';

\echo ''
\echo '== TEST 1: payments.amount âm -> phải bị chặn (chk_payments_amount)'
SAVEPOINT t1;
INSERT INTO core.payments (payment_code, order_id, payment_method, payment_status, amount, payment_date)
SELECT 'PAY000001', order_id, 'cod', 'success', -50000, NOW()
FROM core.orders WHERE order_code = 'ORD000001';
ROLLBACK TO SAVEPOINT t1;

\echo ''
\echo '== TEST 2: order_items.quantity = 0 -> phải bị chặn (chk_order_items_quantity)'
SAVEPOINT t2;
INSERT INTO core.order_items (order_id, product_id, quantity, unit_price)
SELECT o.order_id, p.product_id, 0, 10000000
FROM core.orders o, core.products p
WHERE o.order_code = 'ORD000001' AND p.product_code = 'PRD000001';
ROLLBACK TO SAVEPOINT t2;

\echo ''
\echo '== TEST 3: order_date ở tương lai -> phải bị chặn (check_order_date)'
SAVEPOINT t3;
UPDATE core.orders SET order_date = NOW() + INTERVAL '30 days'
WHERE order_code = 'ORD000001';
ROLLBACK TO SAVEPOINT t3;

\echo ''
\echo '== TEST 4: orders.total_amount âm -> phải bị chặn (chk_orders_total_amount)'
SAVEPOINT t4;
UPDATE core.orders SET total_amount = -1 WHERE order_code = 'ORD000001';
ROLLBACK TO SAVEPOINT t4;

\echo ''
\echo '== TEST 5: discount lớn hơn giá trị dòng -> phải bị chặn (chk_order_items_discount)'
SAVEPOINT t5;
INSERT INTO core.order_items (order_id, product_id, quantity, unit_price, discount_amount)
SELECT o.order_id, p.product_id, 1, 100000, 200000
FROM core.orders o, core.products p
WHERE o.order_code = 'ORD000001' AND p.product_code = 'PRD000001';
ROLLBACK TO SAVEPOINT t5;

\echo ''
\echo '== TEST 6: payment_status ngoài danh mục -> phải bị chặn (chk_payments_status)'
SAVEPOINT t6;
INSERT INTO core.payments (payment_code, order_id, payment_method, payment_status, amount, payment_date)
SELECT 'PAY000002', order_id, 'cod', 'done', 100000, NOW()
FROM core.orders WHERE order_code = 'ORD000001';
ROLLBACK TO SAVEPOINT t6;

\echo ''
\echo '== TEST 7: order trỏ tới customer không tồn tại -> phải bị chặn (foreign key)'
SAVEPOINT t7;
INSERT INTO core.orders (order_code, customer_id, order_status_id, order_date, channel)
VALUES ('ORD000002', 999999, 1, NOW(), 'web');
ROLLBACK TO SAVEPOINT t7;

\echo ''
\echo '== TEST 8: customer thiếu email -> phải bị chặn (NOT NULL)'
SAVEPOINT t8;
INSERT INTO core.customers (customer_code, full_name, customer_segment)
VALUES ('CUS000002', 'Trần Thị Bình', 'vip');
ROLLBACK TO SAVEPOINT t8;

\echo ''
\echo '== TEST 9: email trùng -> phải bị chặn (UNIQUE)'
SAVEPOINT t9;
INSERT INTO core.customers (customer_code, full_name, email, customer_segment)
VALUES ('CUS000003', 'Lê Văn Cường', 'an.nguyen@example.com', 'regular');
ROLLBACK TO SAVEPOINT t9;

\echo ''
\echo '== TEST 10: dữ liệu HỢP LỆ vẫn insert được bình thường'
INSERT INTO core.order_items (order_id, product_id, quantity, unit_price, discount_amount)
SELECT o.order_id, p.product_id, 1, 10000000, 500000
FROM core.orders o, core.products p
WHERE o.order_code = 'ORD000001' AND p.product_code = 'PRD000001';
INSERT INTO core.payments (payment_code, order_id, payment_method, payment_status, amount, payment_date)
SELECT 'PAY000003', order_id, 'e_wallet', 'success', 9500000, NOW()
FROM core.orders WHERE order_code = 'ORD000001';

ROLLBACK;
\echo ''
\echo '== Đã ROLLBACK: database trở lại trạng thái trống'
