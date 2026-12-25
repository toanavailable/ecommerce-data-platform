# Lab 7 – Minh chứng chạy

Đề: [`labs/session_07.md`](../../../labs/session_07.md) ·
Code: [`src/validators/`](../../../src/validators/) (schema, business, integrity), [`src/quality_report.py`](../../../src/quality_report.py),
[`src/validate_batch.py`](../../../src/validate_batch.py) ·
Test: [`tests/test_validators_public.py`](../../../tests/test_validators_public.py), [`tests/test_session07.py`](../../../tests/test_session07.py)

```bash
docker compose up -d postgres
python -m src.validate_batch --no-load        # chỉ validate + reject + report
python -m src.validate_batch                  # validate + upsert phần valid + report
python -m pytest -q tests/test_validators_public.py
```

## Luồng một run

```
data/dirty/day_2026-07-02/  (RAW, chỉ đọc: sha256 trước/sau phải giống nhau)
 └─ schema: thiếu cột bắt buộc ở dataset nào -> dừng cả run, không load gì
     └─ theo thứ tự cha -> con: customers, products, orders, order_items, payments
         ├─ business rules + duplicate PK      (split_valid_invalid)
         ├─ cross-table: FK, payment chronology, email unique   (split_cross_table_invalid)
         │     FK hợp lệ = có trong CORE hoặc trong phần VALID của batch
         ├─ reject -> data/reject/<run_id>/<dataset>_rejected.csv  (giá trị GỐC + error_code + error_message)
         └─ valid  -> upsert core (load_postgres Lab 6), 5 bảng chung MỘT transaction
 └─ DQ report -> reports/dq/dq_report_<run_id>.csv + reports/dq/dq_history.csv (kiểm tra Input = Valid + Rejected)
```

## Bước 1 – Blind profiling (trước khi viết rule)

Chạy profile của Buổi 5 và kiểm tra FK với seed và batch 01/07: [`07-blind-profiling.txt`](07-blind-profiling.txt).

| Dataset | Bất thường tìm được |
|---|---|
| customers (40) | 1 email `not-an-email`; 1 `full_name` rỗng; `CUS000003` xuất hiện 2 lần với tên và email khác nhau; status `UNKNOWN` |
| products (30) | `unit_price = -1000`; `CAT999` không tồn tại; `PRD000004` xuất hiện 2 lần, khác category và giá |
| orders (100) | `order_date = 'bad-date'`; status `done`; `ORD005004` xuất hiện 2 lần, khác customer và tổng tiền; `CUS999999` không tồn tại |
| order_items (220) | `quantity = 0`; `discount_amount = -1`; `ORD999999` và `PRD999999` không tồn tại |
| payments (90) | `amount = -500`; status `paid`; `ORD999999` không tồn tại; 1 payment ngày 2025-01-01, trước ngày đặt hàng |

## Các bước 2–8

| Bước | Cách làm | File |
|---|---|---|
| 2. Schema | Tên cột chuẩn hóa nhẹ (`' Order Date '` → `order_date`), không tự đổi tên khác. Thiếu cột bắt buộc → `ValueError` ghi rõ dataset và cột, run dừng trước khi load. Cột lạ chỉ cảnh báo. | [`schema_validator.py`](../../../src/validators/schema_validator.py) |
| 3. Business rules | Required, kiểu dữ liệu, email, enum, tiền ≥ 0, quantity > 0 và nguyên, 0 ≤ discount ≤ quantity × unit_price, `updated_at ≥ created_at`, độ dài VARCHAR, định dạng ID theo CHECK của core | [`business_validator.py`](../../../src/validators/business_validator.py) |
| 4. Cross-table | product → category, order → customer, item → order/product, payment → order, `payment_date ≥ order_date`, email không trùng customer khác | [`integrity_validator.py`](../../../src/validators/integrity_validator.py) |
| 5. Duplicate PK | Cùng PK mà nội dung khác → reject **cả hai** (`DUPLICATE_ID`), không tự chọn. Giống hệt nhau → giữ 1, phần thừa `DUPLICATE_ROW` | `business_validator.py` |
| 6. Valid/reject split | Reject lưu giá trị gốc theo từng run, RAW không bị sửa (sha256 kiểm tra) | [`validate_batch.py`](../../../src/validate_batch.py), mẫu: [`reject_run1/`](reject_run1/) |
| 7. DQ report | input, valid, rejected, valid_rate, inserted/updated/unchanged, top_error, error_counts; sai invariant → `ValueError`, không ghi report | [`quality_report.py`](../../../src/quality_report.py), [`dq_report_…csv`](dq_report_20261225T215018-cf7dbf.csv) |
| 8. Pytest | 4 public + 33 test riêng của Lab 7 = **37 passed**; cả repo **67 passed** | [`07-pytest.txt`](07-pytest.txt) |

### Fix, reject, quarantine hay fail?

| Hành vi | Khi nào | Ví dụ trong batch |
|---|---|---|
| **Fix** (normalize Buổi 5) | Lỗi format sửa được chắc chắn | khoảng trắng, `' COMPLETED '` → `completed`, `Mobile App` → `mobile_app`, email viết hoa |
| **Reject dòng** | Dòng vi phạm rule, không có cách sửa chắc chắn | `done`, `paid`, `not-an-email`, giá âm, `bad-date`. Không đoán `paid` = `success` |
| **Quarantine** | Dữ liệu mơ hồ, cần điều tra | 2 dòng cùng PK khác nội dung: reject cả hai |
| **Fail run** | Vi phạm contract critical | thiếu cột bắt buộc ([`07-schema-fail.txt`](07-schema-fail.txt): exit 1, core không đổi) |

### Error code

| Code | Ý nghĩa |
|---|---|
| `MISSING_REQUIRED` | Thiếu field bắt buộc (rỗng, `null`, `N/A` đều tính là thiếu) |
| `BAD_DATE` / `BAD_NUMBER` | Có giá trị nhưng không parse được |
| `INVALID_EMAIL` | Email sai mẫu (giống CHECK của core) |
| `INVALID_STATUS` | `status` / `payment_status` ngoài enum |
| `INVALID_CHANNEL` / `INVALID_PAYMENT_METHOD` | channel / payment_method ngoài enum |
| `NEGATIVE_PRICE` / `NEGATIVE_AMOUNT` / `NEGATIVE_DISCOUNT` | unit_price, cost_price / order_total, amount / discount âm |
| `INVALID_QUANTITY` | quantity ≤ 0 hoặc không phải số nguyên |
| `INVALID_DISCOUNT` | discount > quantity × unit_price |
| `INVALID_ID_FORMAT` | PK sai định dạng (CUS + 6 số…) |
| `UPDATED_BEFORE_CREATED` / `TEXT_TOO_LONG` | updated_at < created_at / vượt VARCHAR(n) |
| `DUPLICATE_ID` / `DUPLICATE_ROW` | PK trùng khác nội dung / dòng lặp giống hệt |
| `MISSING_REFERENCE` | FK không có trong core và cũng không có trong phần valid của batch |
| `PAYMENT_BEFORE_ORDER` | payment_date < order_date |
| `DUPLICATE_EMAIL` | email đã thuộc customer khác (core có `UNIQUE(email)`) |

Một dòng có thể có nhiều code, nối bằng `;`. `error_message` ghi giá trị gốc, ví dụ `status='done' không thuộc [...]`.

## Kết quả trên database `ecommerce` (đã có seed + batch 01/07)

[`07-run1-load.txt`](07-run1-load.txt), [`07-run2-rerun.txt`](07-run2-rerun.txt)

| Dataset | Input | Valid | Rejected | Mã lỗi | Insert / Update |
|---|---:|---:|---:|---|---|
| customers | 40 | 35 | 5 | DUPLICATE_ID ×2, INVALID_EMAIL, MISSING_REQUIRED, INVALID_STATUS | 0 / 0 |
| products | 30 | 26 | 4 | DUPLICATE_ID ×2, NEGATIVE_PRICE, MISSING_REFERENCE (CAT999) | 0 / 0 |
| orders | 100 | 95 | 5 | DUPLICATE_ID ×2, MISSING_REFERENCE (CUS999999), INVALID_STATUS, BAD_DATE | 0 / 0 |
| order_items | 220 | 216 | 4 | MISSING_REFERENCE ×2 (ORD999999, PRD999999), INVALID_QUANTITY, NEGATIVE_DISCOUNT | 0 / 0 |
| payments | 90 | 86 | 4 | MISSING_REFERENCE (ORD999999), INVALID_STATUS, NEGATIVE_AMOUNT, PAYMENT_BEFORE_ORDER | 0 / 0 |

- **Input = Valid + Rejected** đúng cả 5 dataset (`invariant_ok = True`). Tổng 480 dòng: 458 valid, 22 reject.
- **0 insert / 0 update:** các dòng valid giống hệt bản 01/07 đã có trong core. Run 2 cũng vậy, không tạo trùng.
- **Dòng lỗi không lọt vào core:** core vẫn giữ giá trị đúng, ví dụ `CUS000001` email `user0001@example.com`, `PRD000001` giá 1,039,500, không có `CUS999999`, `ORD999999`… ([`07-core-not-polluted.txt`](07-core-not-polluted.txt)).
- **Không trùng PK:** số dòng core giữ nguyên ([`07-core-counts.txt`](07-core-counts.txt)).
- **Payment chronology:** `PAY004521` của `ORD005005` có ngày 2025-01-01. Order này bị reject trong batch (`bad-date`), nên ngày đặt hàng lấy từ core (2026-07-01) và payment bị reject `PAYMENT_BEFORE_ORDER`.

### Thử thêm trên database tạm chỉ có seed (đã xóa)

[`07-seed-only-test.txt`](07-seed-only-test.txt): khi core chưa có batch 01/07, lỗi lan từ cha xuống con được bắt đúng.

| Dataset | Valid | Rejected | Ghi vào core |
|---|---:|---:|---|
| customers | 35 | 5 | 35 update |
| products | 26 | 4 | 26 update |
| orders | 90 | 10 | 90 insert (6 order trỏ tới customer mới của 01/07 không có trong core → `MISSING_REFERENCE`) |
| order_items | 189 | 31 | 189 insert (item của order bị reject → `MISSING_REFERENCE`) |
| payments | 81 | 9 | 81 insert |

Không dòng nào làm DB báo lỗi, cả batch không bị rollback.

## Checkpoint của đề

| Checkpoint | Kết quả |
|---|---|
| Dirty row không làm pipeline crash toàn batch | 22 dòng lỗi bị tách ra, 458 dòng valid vẫn được xử lý, exit 0. Rule mô phỏng đủ CHECK/FK/UNIQUE của core nên DB không gặp dòng lỗi |
| Reject có `error_code` đọc được | `error_code` + `error_message` + giá trị gốc + `record_no` ([`reject_run1/`](reject_run1/)) |
| Referential integrity và payment chronology được kiểm tra | 5 quan hệ FK + `payment_date ≥ order_date` |
| `pytest -q tests/test_validators_public.py` pass | 4 passed. Cả repo 67 passed |
| (slide) DQ report lưu theo run, có row counts | `reports/dq/dq_report_<run_id>.csv` + `dq_history.csv` |
| (slide) Không load invalid row vào CORE | Chỉ phần valid được upsert; đã kiểm tra bằng SQL |
