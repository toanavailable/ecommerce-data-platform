# Session 02 – Minh chứng nạp dataset seed

Chạy trên database **trống** (`docker compose down -v`), theo thứ tự:
`01_create_oltp.sql` → `02_schema_update.sql` → `02_load_seed.sql` → `02_validate_seed.sql`.

| Bước | Log | Kết quả |
|---|---|---|
| Cập nhật schema | [`02-schema-update.txt`](02-schema-update.txt) | timezone `Asia/Ho_Chi_Minh`, thêm `orders.order_total NUMERIC(14,2)` |
| Nạp seed | [`02-load-seed.txt`](02-load-seed.txt) | `COPY 10 / 1000 / 500 / 5000 / 12717 / 4517`, < 1 giây |
| Nạp lại lần 2 | [`02-load-seed-rerun.txt`](02-load-seed-rerun.txt) | số dòng không đổi → không duplicate |
| Kiểm chứng | [`02-validate-seed.txt`](02-validate-seed.txt) | 6/6 số dòng PASS, 9/9 check toàn vẹn PASS |

## Checkpoint "Nạp seed thành công: 1k customers, 5k orders, >10k items"

| Bảng | Slide | Thực tế |
|---|---:|---:|
| customers | 1,000 | 1,000 |
| products | 500 | 500 |
| orders | 5,000 | 5,000 |
| order_items | 12,717 | 12,717 |
| payments | 4,517 | 4,517 |

## Baseline đối soát cho Lab 2

| KPI | Giá trị |
|---|---:|
| Completed orders | 3,600 |
| Total revenue (completed, `SUM(order_total)`) | 32,603,557,000.00 VND |
| AOV | 9,056,543.61 VND |
| Active customers (có order completed) | 885 |
| Payment success rate | 92.94 % |
| Revenue tính từ `order_items` | 32,603,557,000.00 VND (khớp) |

## Lab 2 – 10 business questions

- SQL: [`sql/student/02_business_questions.sql`](../../../sql/student/02_business_questions.sql)
- Output: [`02-business-questions.txt`](02-business-questions.txt) (exit 0, không có `ERROR`)
- Báo cáo kết quả + nhận xét: [`reports/session02_business_questions.md`](../../../reports/session02_business_questions.md)

| Checkpoint cuối Buổi 2 | Trạng thái |
|---|---|
| Nạp seed thành công: 1k customers, 5k orders, >10k items | ✅ (bảng trên) |
| Hoàn thành 10 business questions | ✅ Q1–Q10 |
| Ít nhất 3 truy vấn JOIN nhiều bảng | ✅ Q4, Q5, Q10 (JOIN 4 bảng orders–order_items–products–categories) + Q3, Q6, Q7, Q8 (2 bảng) |
| Có truy vấn đối soát cho revenue/AOV | ✅ Q10: orders = order_items = payments = 32,603,557,000; AOV 9,056,543.61 |
| Commit `session-02: business sql analytics` | ✅ |
