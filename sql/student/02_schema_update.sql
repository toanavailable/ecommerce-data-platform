-- =====================================================================
-- Session 02 - Cập nhật schema trước khi nạp seed
--   1) Timezone database = Asia/Ho_Chi_Minh: order_date::date, date_trunc('month', ...)
--      tính theo giờ Việt Nam (mặc định UTC -> đơn 00:30 ngày 01/01 bị tính vào 31/12).
--   2) Thêm core.orders.order_total (slide Bài 2 dùng cho Revenue / AOV):
--      order_total = SUM(quantity * unit_price - discount_amount) của order_items
-- Idempotent: chạy lại không lỗi.
-- Chạy SAU 01_create_oltp.sql, TRƯỚC 02_load_seed.sql.
-- =====================================================================
\set ON_ERROR_STOP on

-- 1) Timezone mặc định cho mọi session mới (psql, DBeaver, Python) của database này
DO $$
BEGIN
    EXECUTE format('ALTER DATABASE %I SET timezone TO %L', current_database(), 'Asia/Ho_Chi_Minh');
END $$;
SET timezone TO 'Asia/Ho_Chi_Minh';  -- áp dụng ngay cho session hiện tại

-- 2) order_total
ALTER TABLE core.orders
    ADD COLUMN IF NOT EXISTS order_total NUMERIC(14,2) NOT NULL DEFAULT 0;

COMMENT ON COLUMN core.orders.order_total IS
    'Tổng tiền net (VND) = SUM(quantity * unit_price - discount_amount) của order_items';

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint
                   WHERE conname = 'ck_orders_order_total'
                     AND conrelid = 'core.orders'::regclass) THEN
        ALTER TABLE core.orders
            ADD CONSTRAINT ck_orders_order_total CHECK (order_total >= 0);
    END IF;
END $$;

-- Kiểm tra
SHOW timezone;
SELECT column_name, data_type, numeric_precision, numeric_scale, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'core' AND table_name = 'orders' AND column_name = 'order_total';
