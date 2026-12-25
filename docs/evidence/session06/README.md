# Lab 6 – Minh chứng chạy

Đề: [`labs/session_06.md`](../../../labs/session_06.md) ·
Code: [`src/api_client.py`](../../../src/api_client.py), [`src/load_postgres.py`](../../../src/load_postgres.py),
[`src/state.py`](../../../src/state.py), [`src/ingest_api.py`](../../../src/ingest_api.py) ·
Test: [`tests/test_session06.py`](../../../tests/test_session06.py)

```bash
docker compose up -d --build postgres mock-api
python -m src.ingest_api                      # full
python -m src.ingest_api --incremental        # chỉ record có updated_at > watermark
python -m src.ingest_api --from-raw <run_id>  # nạp lại đúng payload RAW cũ, không gọi API
```

## Luồng một run

```
API (5 endpoint, cha trước con)
 └─ mỗi trang lưu NGUYÊN VĂN -> data/raw/<run_id>/<endpoint>/page_NNNN.json  + manifest.json (sha256, số record)
      └─ đọc lại từ RAW -> normalize() (Buổi 5) -> có lỗi parse thì dừng
           └─ upsert 5 bảng core trong MỘT transaction
                └─ commit xong mới ghi watermark -> metadata/pipeline_state.json
```

| Bước trong lab | Cách làm | Minh chứng |
|---|---|---|
| 1. Khám phá API | `/health`, key đúng/sai, `page`, `page_size` (tối đa 500), `updated_after` (so sánh `>`) | [`06-api-explore.txt`](06-api-explore.txt) |
| 2. HTTP client | `X-API-Key` từ `.env`, timeout tách `(connect=3.05s, read=10s)`, `raise_for_status`; retry tối đa 3 lần (chờ 0.5s, 1s, 2s, hoặc đúng `Retry-After` của server, tối đa 60s) chỉ với timeout / mất kết nối / 429 / 5xx; 401, 400, 404 dừng ngay | [`06-errors.txt`](06-errors.txt), test retry trong [`06-pytest.txt`](06-pytest.txt) |
| 3. Pagination | Lặp tới `has_next=false`; số record lấy được phải bằng `total`; chặn tối đa 10.000 trang | [`06-run1-full.txt`](06-run1-full.txt): 1 + 1 + 6 + 16 + 6 trang |
| 4. RAW first | Ghi từng trang ngay khi nhận, trước normalize; `manifest.json` không chứa API key | [`06-raw-artifacts.txt`](06-raw-artifacts.txt), RAW mẫu thật: [`raw_sample/`](raw_sample/README.md) |
| 5. Upsert | COPY vào bảng tạm → `INSERT ... ON CONFLICT (pk) DO UPDATE ... WHERE t.updated_at <= EXCLUDED.updated_at AND (cột) IS DISTINCT FROM (cột mới)` | [`06-run1-full.txt`](06-run1-full.txt) |
| 6. Idempotency | Chạy lại cùng API và nạp lại đúng RAW run 1: 0 insert, 0 update, số dòng core không đổi | [`06-run2-rerun.txt`](06-run2-rerun.txt), [`06-run3-replay-raw.txt`](06-run3-replay-raw.txt), [`06-core-counts.txt`](06-core-counts.txt) |
| 7. Checkpoint | Watermark `max(updated_at)` từng resource trong [`metadata/pipeline_state.json`](../../../metadata/pipeline_state.json) | [`06-run4-incremental.txt`](06-run4-incremental.txt): 0 record mới |

## Kết quả trên database `ecommerce`

| Bảng | Trước | Run 1 | Run 2 (gọi API lại) | Run 3 (replay RAW) | Run 4 (incremental) | Trùng PK |
|---|---:|---|---|---|---|---:|
| customers | 1,000 | +50 mới, 50 cập nhật → 1,050 | 0 / 0 | 0 / 0 | 0 record | 0 |
| products | 500 | +20 mới, 30 cập nhật → 520 | 0 / 0 | 0 / 0 | 0 record | 0 |
| orders | 5,000 | +600 → 5,600 | 0 / 0 | 0 / 0 | 0 record | 0 |
| order_items | 12,717 | +1,533 → 14,250 | 0 / 0 | 0 / 0 | 0 record | 0 |
| payments | 4,517 | +536 → 5,053 | 0 / 0 | 0 / 0 | 0 record | 0 |

(0 / 0 = 0 insert / 0 update.) RAW của run 1: `data/raw/20261222T140214-eb295b/` (30 trang + manifest; `data/raw/` không commit, bản chép mẫu nằm ở [`raw_sample/`](raw_sample/README.md)).

Sau khi nạp, chạy lại `sql/student/04_data_mart.sql`: mart Lab 4 vẫn **15/15 PASS**
(14,250 item, 5,600 order; revenue completed 52,445,273,000 = 48,077,944,000 cũ + 4,367,329,000 ngày 01/07).

## Checkpoint của đề

| Checkpoint | Kết quả |
|---|---|
| API sai key trả lỗi; code xử lý exception rõ ràng | HTTP 401 → `ApiError`, log `ERROR`, exit 1, không retry. Thiếu key trong `.env` cũng báo rõ |
| Pagination lấy đủ records | 100 / 50 / 600 / 1,533 / 536 = `total` của API |
| Có RAW JSON artifact | 30 file `page_NNNN.json` nguyên văn + `manifest.json`; mẫu đẩy lên Git ở [`raw_sample/`](raw_sample/README.md), sha256 khớp manifest |
| Rerun không tạo duplicate PK | Trùng PK = 0; số dòng core giữ nguyên sau run 2, 3, 4 |

## Đã thử thêm (trên database tạm `lab6_test`, đã xóa)

| Tình huống | Kết quả |
|---|---|
| Sửa `status` 1 order trong core rồi nạp lại RAW | 1 update, core trở về đúng như nguồn |
| Core có bản mới hơn (`updated_at` 05/07) rồi nạp RAW cũ | 0 update, không ghi đè bản mới |
| `--incremental --lookback-minutes 120` | Lấy lại 36 orders, 26 payments ở biên watermark; 0 insert, 0 update |
| API không chạy | Retry 3 lần rồi exit 1, không ghi gì |

## Thiết kế watermark

- **Giá trị:** `watermark_updated_at` = `max(updated_at)` của record đã nạp thành công, lưu riêng từng resource, theo UTC.
- **Lần sau:** `--incremental` gửi `updated_after=<watermark>`. API so sánh `>`, nên record đúng bằng watermark (đã nạp) không bị lấy lại.
- **Chỉ ghi sau khi commit.** Run lỗi thì giữ watermark cũ, lần sau lấy lại từ đó.
- **Chỉ tăng, không giảm.** Lần replay RAW (`--from-raw`) không cập nhật watermark.
- **Record đến muộn:** nếu nguồn ghi một record có `updated_at` nhỏ hơn watermark sau khi ta đã chạy, chế độ `>` sẽ bỏ sót. `--lookback-minutes N` lùi watermark N phút; bị trùng cũng không sao vì upsert idempotent.
- **Buổi 8:** đưa vào `pipeline.py`, gắn với run_id, retry cả run và lịch chạy.
