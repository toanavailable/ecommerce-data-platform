-- =====================================================================
-- Lab 1: DDL OLTP theo docs/business_requirements.md + docs/data_contract.md
-- File     : sql/student/01_create_oltp.sql
-- Database : ecommerce (PostgreSQL 16) - schema core - 6 bảng
-- ERD      : database/ecommerce_oltp.dbml
--
-- Chạy:  docker compose exec -T postgres psql -U de_user -d ecommerce \
--          -v ON_ERROR_STOP=1 -f /sql/student/01_create_oltp.sql
-- Script idempotent (IF NOT EXISTS / CREATE OR REPLACE): chạy lại không lỗi.
-- Không nạp seed data ở Lab 1.
-- Session 02: thêm categories.parent_category_id, orders.shipping_city, orders.order_total
--   để khớp seed chính thức (scripts/bootstrap.sh DROP schema core rồi chạy lại file này).
--
-- Quan hệ (cha 1 ── N con):
--   categories 1 ── N categories    categories.parent_category_id -> categories (Session 02)
--   categories 1 ── N products      products.category_id   -> categories
--   customers  1 ── N orders        orders.customer_id     -> customers
--   orders     1 ── N order_items   order_items.order_id   -> orders
--   products   1 ── N order_items   order_items.product_id -> products
--   orders     1 ── N payments      payments.order_id      -> orders
--   orders N ── M products tách qua bảng trung gian order_items.
--
-- Data contract:
--   ID     mã nghiệp vụ làm PK: CUS000001, CAT001, PRD000001, ORD000001,
--          ITM00000001, PAY000001  -> VARCHAR + CHECK định dạng
--   Time   TIMESTAMPTZ
--   Money  NUMERIC(14,2), VND
--   Enum   VARCHAR + CHECK theo danh mục trong contract
--   Audit  source_system, ingested_at, created_at, updated_at (mọi bảng)
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS core;

-- ---------------------------------------------------------------------
-- 1. categories (cha của products)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.categories (
    category_id    VARCHAR(10)  NOT NULL,
    category_name  VARCHAR(100) NOT NULL,
    parent_category_id VARCHAR(10),          -- Session 02 (seed): danh mục cha, NULL = cấp gốc
    source_system  VARCHAR(50)  NOT NULL DEFAULT 'manual',
    ingested_at    TIMESTAMPTZ  NOT NULL DEFAULT now(),
    created_at     TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT pk_categories PRIMARY KEY (category_id),
    CONSTRAINT fk_categories_parent FOREIGN KEY (parent_category_id)
        REFERENCES core.categories (category_id),
    CONSTRAINT uq_categories_name UNIQUE (category_name),
    CONSTRAINT ck_categories_id_format CHECK (category_id ~ '^CAT[0-9]{3}$'),
    CONSTRAINT ck_categories_not_self_parent CHECK (parent_category_id <> category_id),
    CONSTRAINT ck_categories_updated_after_created CHECK (updated_at >= created_at)
);

-- ---------------------------------------------------------------------
-- 2. customers (cha của orders)
--    Rule 1: customer_id duy nhất; email hợp lệ, không trùng
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.customers (
    customer_id       VARCHAR(12)  NOT NULL,
    full_name         VARCHAR(150) NOT NULL,
    email             VARCHAR(200) NOT NULL,
    phone             VARCHAR(20),
    city              VARCHAR(100),
    customer_segment  VARCHAR(30)  NOT NULL,
    status            VARCHAR(20)  NOT NULL DEFAULT 'active',
    source_system     VARCHAR(50)  NOT NULL DEFAULT 'manual',
    ingested_at       TIMESTAMPTZ  NOT NULL DEFAULT now(),
    created_at        TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at        TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT pk_customers PRIMARY KEY (customer_id),
    CONSTRAINT uq_customers_email UNIQUE (email),
    CONSTRAINT ck_customers_id_format CHECK (customer_id ~ '^CUS[0-9]{6}$'),
    CONSTRAINT ck_customers_email_format CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
    CONSTRAINT ck_customers_status CHECK (status IN ('active', 'inactive')),
    CONSTRAINT ck_customers_updated_after_created CHECK (updated_at >= created_at)
);

-- ---------------------------------------------------------------------
-- 3. products (con của categories, cha của order_items)
--    Rule 2: thuộc 1 category; giá bán và giá vốn không âm
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.products (
    product_id     VARCHAR(12)   NOT NULL,
    category_id    VARCHAR(10)   NOT NULL,
    product_name   VARCHAR(200)  NOT NULL,
    unit_price     NUMERIC(14,2) NOT NULL,
    cost_price     NUMERIC(14,2) NOT NULL,
    status         VARCHAR(20)   NOT NULL DEFAULT 'active',
    source_system  VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at    TIMESTAMPTZ   NOT NULL DEFAULT now(),
    created_at     TIMESTAMPTZ   NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CONSTRAINT pk_products PRIMARY KEY (product_id),
    CONSTRAINT fk_products_category FOREIGN KEY (category_id)
        REFERENCES core.categories (category_id),
    CONSTRAINT ck_products_id_format CHECK (product_id ~ '^PRD[0-9]{6}$'),
    CONSTRAINT ck_products_unit_price CHECK (unit_price >= 0),
    CONSTRAINT ck_products_cost_price CHECK (cost_price >= 0),
    CONSTRAINT ck_products_status CHECK (status IN ('active', 'inactive', 'discontinued')),
    CONSTRAINT ck_products_updated_after_created CHECK (updated_at >= created_at)
);

-- ---------------------------------------------------------------------
-- 4. orders (con của customers, cha của order_items và payments)
--    Rule 3: thuộc đúng 1 customer.  Rule 5: trạng thái order
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.orders (
    order_id       VARCHAR(12)  NOT NULL,
    customer_id    VARCHAR(12)  NOT NULL,
    order_date     TIMESTAMPTZ  NOT NULL,
    status         VARCHAR(20)  NOT NULL DEFAULT 'pending',
    shipping_city  VARCHAR(100),                       -- Session 02 (seed)
    channel        VARCHAR(20)  NOT NULL,
    order_total    NUMERIC(14,2) NOT NULL,             -- Session 02 (seed): tổng tiền net; không DEFAULT để quên nhập thì báo lỗi
    source_system  VARCHAR(50)  NOT NULL DEFAULT 'manual',
    ingested_at    TIMESTAMPTZ  NOT NULL DEFAULT now(),
    created_at     TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ  NOT NULL DEFAULT now(),
    CONSTRAINT pk_orders PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id)
        REFERENCES core.customers (customer_id),
    CONSTRAINT ck_orders_id_format CHECK (order_id ~ '^ORD[0-9]{6}$'),
    CONSTRAINT ck_orders_status CHECK (status IN ('pending', 'confirmed', 'shipped', 'completed', 'cancelled')),
    CONSTRAINT ck_orders_channel CHECK (channel IN ('web', 'mobile_app', 'social')),
    CONSTRAINT ck_orders_order_total CHECK (order_total >= 0),
    CONSTRAINT ck_orders_updated_after_created CHECK (updated_at >= created_at)
);

-- ---------------------------------------------------------------------
-- 5. order_items (bảng trung gian orders N-M products)
--    Rule 4: quantity > 0; discount >= 0 và <= gross amount (quantity * unit_price)
--    unit_price là giá tại thời điểm mua (giá products có thể đổi sau này).
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.order_items (
    order_item_id    VARCHAR(12)   NOT NULL,
    order_id         VARCHAR(12)   NOT NULL,
    product_id       VARCHAR(12)   NOT NULL,
    quantity         INTEGER       NOT NULL,
    unit_price       NUMERIC(14,2) NOT NULL,
    discount_amount  NUMERIC(14,2) NOT NULL DEFAULT 0,
    source_system    VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at      TIMESTAMPTZ   NOT NULL DEFAULT now(),
    created_at       TIMESTAMPTZ   NOT NULL DEFAULT now(),
    updated_at       TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CONSTRAINT pk_order_items PRIMARY KEY (order_item_id),
    CONSTRAINT fk_order_items_order FOREIGN KEY (order_id)
        REFERENCES core.orders (order_id),
    CONSTRAINT fk_order_items_product FOREIGN KEY (product_id)
        REFERENCES core.products (product_id),
    CONSTRAINT ck_order_items_id_format CHECK (order_item_id ~ '^ITM[0-9]{8}$'),
    CONSTRAINT ck_order_items_quantity CHECK (quantity > 0),
    CONSTRAINT ck_order_items_unit_price CHECK (unit_price >= 0),
    CONSTRAINT ck_order_items_discount CHECK (discount_amount >= 0 AND discount_amount <= quantity * unit_price),
    CONSTRAINT ck_order_items_updated_after_created CHECK (updated_at >= created_at)
);

-- ---------------------------------------------------------------------
-- 6. payments (con của orders)
--    Rule 6: trạng thái payment.  Rule 7: tham chiếu order tồn tại (FK)
--    và payment_date >= order_date (liên bảng -> trigger bên dưới)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS core.payments (
    payment_id      VARCHAR(12)   NOT NULL,
    order_id        VARCHAR(12)   NOT NULL,
    payment_date    TIMESTAMPTZ   NOT NULL,
    payment_method  VARCHAR(20)   NOT NULL,
    payment_status  VARCHAR(20)   NOT NULL DEFAULT 'pending',
    amount          NUMERIC(14,2) NOT NULL,
    source_system   VARCHAR(50)   NOT NULL DEFAULT 'manual',
    ingested_at     TIMESTAMPTZ   NOT NULL DEFAULT now(),
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CONSTRAINT pk_payments PRIMARY KEY (payment_id),
    CONSTRAINT fk_payments_order FOREIGN KEY (order_id)
        REFERENCES core.orders (order_id),
    CONSTRAINT ck_payments_id_format CHECK (payment_id ~ '^PAY[0-9]{6}$'),
    CONSTRAINT ck_payments_method CHECK (payment_method IN ('cash', 'bank_transfer', 'card', 'e_wallet')),
    CONSTRAINT ck_payments_status CHECK (payment_status IN ('pending', 'success', 'failed', 'refunded')),
    CONSTRAINT ck_payments_amount CHECK (amount >= 0),
    CONSTRAINT ck_payments_updated_after_created CHECK (updated_at >= created_at)
);

-- ---------------------------------------------------------------------
-- Rule 7 (liên bảng): payment_date >= order_date
-- CHECK chỉ so được cột trong cùng 1 dòng -> dùng trigger BEFORE INSERT/UPDATE.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION core.fn_payments_date_not_before_order()
RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_order_date TIMESTAMPTZ;
BEGIN
    SELECT order_date INTO v_order_date FROM core.orders WHERE order_id = NEW.order_id;
    -- order không tồn tại: để FK fk_payments_order báo lỗi
    IF v_order_date IS NOT NULL AND NEW.payment_date < v_order_date THEN
        RAISE EXCEPTION 'payment_date (%) must be >= order_date (%) for order %',
            NEW.payment_date, v_order_date, NEW.order_id
            USING ERRCODE = 'check_violation',
                  CONSTRAINT = 'ck_payments_date_not_before_order';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_payments_date_not_before_order
    BEFORE INSERT OR UPDATE OF payment_date, order_id ON core.payments
    FOR EACH ROW EXECUTE FUNCTION core.fn_payments_date_not_before_order();

-- ---------------------------------------------------------------------
-- Index
--   * cột FK: PostgreSQL không tự tạo index cho FK -> join / xóa cha chậm
--   * updated_at: rule 8 nạp dữ liệu mới theo updated_at (incremental load)
--   * order_date / payment_date: lọc theo ngày cho KPI daily / monthly
--   * orders.status: hầu hết KPI lọc status = 'completed'
-- ---------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_products_category_id     ON core.products    (category_id);
CREATE INDEX IF NOT EXISTS idx_orders_customer_id       ON core.orders      (customer_id);
CREATE INDEX IF NOT EXISTS idx_order_items_order_id     ON core.order_items (order_id);
CREATE INDEX IF NOT EXISTS idx_order_items_product_id   ON core.order_items (product_id);
CREATE INDEX IF NOT EXISTS idx_payments_order_id        ON core.payments    (order_id);

CREATE INDEX IF NOT EXISTS idx_orders_status            ON core.orders      (status);
CREATE INDEX IF NOT EXISTS idx_orders_order_date        ON core.orders      (order_date);
CREATE INDEX IF NOT EXISTS idx_payments_payment_date    ON core.payments    (payment_date);

CREATE INDEX IF NOT EXISTS idx_customers_updated_at     ON core.customers   (updated_at);
CREATE INDEX IF NOT EXISTS idx_products_updated_at      ON core.products    (updated_at);
CREATE INDEX IF NOT EXISTS idx_orders_updated_at        ON core.orders      (updated_at);
CREATE INDEX IF NOT EXISTS idx_order_items_updated_at   ON core.order_items (updated_at);
CREATE INDEX IF NOT EXISTS idx_payments_updated_at      ON core.payments    (updated_at);

-- =====================================================================
-- VERIFICATION QUERIES (chỉ đọc)
-- Kiểm tra bản ghi sai bị từ chối: sql/student/01_test_constraints.sql
-- =====================================================================

-- V1. Đúng 6 bảng trong schema core (kỳ vọng: table_count = 6)
SELECT count(*) AS table_count,
       string_agg(table_name, ', ' ORDER BY table_name) AS tables
FROM information_schema.tables
WHERE table_schema = 'core' AND table_type = 'BASE TABLE';

-- V2. Mỗi bảng có PK (kỳ vọng: 6 dòng)
SELECT conrelid::regclass AS table_name, conname AS pk_name,
       pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE contype = 'p' AND connamespace = 'core'::regnamespace
ORDER BY 1;

-- V3. Quan hệ FK con -> cha (kỳ vọng: 6 dòng = 5 FK Lab 1 + categories.parent_category_id)
SELECT conrelid::regclass  AS child_table,
       confrelid::regclass AS parent_table,
       conname             AS fk_name,
       pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE contype = 'f' AND connamespace = 'core'::regnamespace
ORDER BY 1, 2;

-- V4. Số UNIQUE / CHECK mỗi bảng
SELECT conrelid::regclass AS table_name,
       count(*) FILTER (WHERE contype = 'u') AS unique_constraints,
       count(*) FILTER (WHERE contype = 'c') AS check_constraints
FROM pg_constraint
WHERE connamespace = 'core'::regnamespace
GROUP BY 1
ORDER BY 1;

-- V5. Index trong schema core
SELECT tablename, indexname
FROM pg_indexes
WHERE schemaname = 'core'
ORDER BY tablename, indexname;
