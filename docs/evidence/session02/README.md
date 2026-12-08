# Lab 2 – Minh chứng chạy

Đề: [`labs/session_02.md`](../../../labs/session_02.md) · Material: `data/seed/*` (seed chính thức),
`sql/student/02_exercises_basic.sql` · Báo cáo kết quả: [`reports/session02_business_questions.md`](../../../reports/session02_business_questions.md)

| Bước trong lab | SQL | Log chạy | Kết quả |
|---|---|---|---|
| 1. Nạp seed data và kiểm tra số dòng | `scripts/bootstrap.sh` + [`02_validate_seed.sql`](../../../sql/student/02_validate_seed.sql) | [`02-bootstrap.txt`](02-bootstrap.txt), [`02-step1-validate-seed.txt`](02-step1-validate-seed.txt) | `COPY 20/1000/500/5000/12717/4517`, 6/6 bảng + 6/6 check toàn vẹn PASS |
| 2. SELECT/WHERE/NULL/ORDER BY | [`02_select_aggregate.sql`](../../../sql/student/02_select_aggregate.sql) (phần 2.x) | [`02-step2-3-select-aggregate.txt`](02-step2-3-select-aggregate.txt) | alias/grain, WHERE nhiều điều kiện, `= NULL` vs `IS NULL`, COALESCE, ORDER BY nhiều cột |
| 3. Aggregate, GROUP BY, HAVING | [`02_select_aggregate.sql`](../../../sql/student/02_select_aggregate.sql) (phần 3.x) | như trên | COUNT/SUM/AVG/MIN/MAX/COUNT DISTINCT/FILTER, GROUP BY 1–2 cột, HAVING trên COUNT và SUM |
| 4. JOIN và 10 business questions | [`02_exercises_basic.sql`](../../../sql/student/02_exercises_basic.sql) (TODO 1–10) | [`02-step4-business-questions.txt`](02-step4-business-questions.txt) | 10/10 câu chạy, mỗi câu có validate; JOIN 4 bảng ở TODO 5, 7 |
| 5. Đối soát kết quả | [`02_reconciliation.sql`](../../../sql/student/02_reconciliation.sql) | [`02-step5-reconciliation.txt`](02-step5-reconciliation.txt) | 12/12 check PASS |

Cả 5 log đều kết thúc `exit=0` và không có `ERROR` / `FAIL`.

## Checkpoint của lab

| Checkpoint | Trạng thái |
|---|---|
| Không có lỗi blocking | ✅ `bootstrap.sh` chạy thẳng với `01_create_oltp.sql` của sinh viên; 4 script SQL exit 0 |
| Kết quả chạy đối soát được | ✅ Revenue completed = **48,077,944,000** khớp giữa tháng / category / customer / channel; SUM(order_total) = SUM(item net) = 61,706,432,000 |
| Source/config/log được lưu đúng thư mục | ✅ SQL ở `sql/student/`, seed ở `data/seed/`, script ở `scripts/`, log ở `docs/evidence/session02/` |

## Checkpoint cuối Buổi 2 (slide)

| Checkpoint | Trạng thái |
|---|---|
| Nạp seed thành công: 1k customers, 5k orders, >10k items | ✅ 1,000 / 5,000 / 12,717 |
| Hoàn thành 10 business questions | ✅ TODO 1–10 |
| Ít nhất 3 truy vấn JOIN nhiều bảng | ✅ TODO 5, TODO 7 (orders–order_items–products–categories), TODO 5b (+ self-join danh mục cha), TODO 2 / TODO 6 (2 bảng) |
| Có truy vấn đối soát cho revenue/AOV | ✅ TODO 4 validate, TODO 10, `02_reconciliation.sql` |
| Commit `session-02: ...` | ✅ |
