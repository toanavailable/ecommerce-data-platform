-- =====================================================================
-- Verify sau khi chạy 01_create_oltp.sql
-- Chạy: psql -U de_user -d ecommerce -f sql/student/verify_schema.sql
-- =====================================================================

\echo '== 1. Database đang kết nối'
SELECT version();
SELECT current_database();

\echo '== 2. Danh sách bảng trong schema core (kỳ vọng 7 bảng)'
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'core' AND table_type = 'BASE TABLE'
ORDER BY table_name;

\echo '== 3. Primary key của từng bảng'
SELECT tc.table_name, kcu.column_name AS pk_column
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON kcu.constraint_name = tc.constraint_name AND kcu.table_schema = tc.table_schema
WHERE tc.table_schema = 'core' AND tc.constraint_type = 'PRIMARY KEY'
ORDER BY tc.table_name;

\echo '== 4. Foreign key (bảng con -> bảng cha)'
SELECT conrelid::regclass  AS child_table,
       confrelid::regclass AS parent_table,
       pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE contype = 'f' AND connamespace = 'core'::regnamespace
ORDER BY 1, 2;

\echo '== 5. Số CHECK constraint mỗi bảng'
SELECT conrelid::regclass AS table_name, count(*) AS check_constraints
FROM pg_constraint
WHERE contype = 'c' AND connamespace = 'core'::regnamespace
GROUP BY 1 ORDER BY 1;

\echo '== 6. Danh mục order_status'
SELECT order_status_id, status_code, status_name, is_final
FROM core.order_status ORDER BY sort_order;

\echo '== 7. Business rule liên bảng: payment_date không trước order_date (kỳ vọng 0 dòng)'
SELECT p.payment_code, p.payment_date, o.order_code, o.order_date
FROM core.payments p
JOIN core.orders o ON o.order_id = p.order_id
WHERE p.payment_date < o.order_date;
