# Lab 5 – Minh chứng chạy

Đề: [`labs/session_05.md`](../../../labs/session_05.md) ·
Code: [`src/`](../../../src/) · Test: [`tests/test_session05.py`](../../../tests/test_session05.py)

Lệnh: `python -m src.ingest_files` (batch `data/incremental/day_2026-07-01`), `python -m pytest -v tests/test_session05.py`.

| Bước trong lab | Code | Minh chứng |
|---|---|---|
| 1. Đọc CSV/JSON | `src/extract_files.py`: `read_dataset()`, `read_folder()` | [`05-ingest-run.txt`](05-ingest-run.txt): 5 dòng `read ...` |
| 2. Profiling | `profile()`: rows, columns, missing theo cột, duplicate rows (thêm key `duplicates` giống đáp án), duplicate key | [`reports/session05_profile.csv`](../../../reports/session05_profile.csv), bảng cuối của [`05-ingest-run.txt`](05-ingest-run.txt) |
| 3. Normalize | `src/transform.py`: `normalize()`, `parse_failures()` | [`05-staging-sample.txt`](05-staging-sample.txt), test normalize trong [`05-pytest.txt`](05-pytest.txt) |
| 4. Config | `src/config.py`: đọc `.env` ở gốc repo, mật khẩu và API key không có giá trị mặc định, ẩn khỏi `repr` | — |
| 5. Logging & exception | `src/logger.py`; `src/ingest_files.py` bắt lỗi, log kèm ngữ cảnh, exit code 1 | [`05-pipeline.log`](05-pipeline.log) (bản sao `logs/pipeline.log`) |
| 6. Evidence | thư mục này | 17/17 test PASS |

## Checkpoint

| Checkpoint | Kết quả |
|---|---|
| Đọc được 5 dataset | customers, products, orders, order_items (CSV), payments (JSON) |
| Profile row counts đúng với batch sạch | 100 / 50 / 600 / 1,533 / 536; missing 0, duplicate rows 0, duplicate key 0 |
| `normalize()` không sửa RAW/source | Test `test_normalize_does_not_modify_input`; SHA-256 của 5 file nguồn khớp trước và sau khi chạy |
| Log có timestamp, level, message | `2026-12-18T23:44:49+0700 \| INFO \| ingest \| ...` |

## Quy tắc normalize

| Nhóm cột | Xử lý |
|---|---|
| Tên cột | trim, chữ thường, khoảng trắng / gạch ngang → `_` |
| Mọi cột chuỗi | trim, gộp khoảng trắng; `''`, `null`, `none`, `n/a` → missing |
| `*_id` | chữ hoa |
| `email` | chữ thường |
| `phone` | bỏ khoảng trắng, dấu chấm, gạch; giữ số 0 đầu (đọc file dạng chuỗi) |
| `status`, `payment_status`, `payment_method`, `channel`, `source_system` | chữ thường, `Bank Transfer` → `bank_transfer` |
| `customer_segment` | Title case như core (`Gold`) |
| Tiền | `to_numeric(errors='coerce')`, 2 chữ số thập phân |
| `quantity` | số nguyên; `1.5` → lỗi parse, không làm tròn |
| Ngày giờ | có offset → đổi về UTC; không có offset → hiểu là giờ VN rồi đổi về UTC; sai → NaT |

Giá trị không parse được không bị đoán: thành NaN/NaT và được đếm ở cột `parse_failures`.
Batch 01/07 sạch nên `parse_failures = 0`; các trường hợp bẩn được kiểm bằng test.
Kiểm tra nghiệp vụ (email hợp lệ, enum đúng danh sách, khóa ngoại) để Buổi 7.

## Lỗi được bắt (đã thử)

| Tình huống | Log | Exit |
|---|---|---|
| Thư mục batch không tồn tại | `ERROR \| ingest \| missing input: không tìm thấy thư mục batch` | 1 |
| Thiếu 1 dataset | `missing input: ...: thiếu dataset ['customers']` | 1 |
| JSON hỏng | `bad input: payments_daily.json: JSON không hợp lệ` | 1 |
