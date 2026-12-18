# Lab 4 – Minh chứng chạy

Đề: [`labs/session_04.md`](../../../labs/session_04.md) ·
SQL: [`04_data_mart.sql`](../../../sql/student/04_data_mart.sql) ·
Nhận xét: [`reports/session04_sales_mart.md`](../../../reports/session04_sales_mart.md)

| Bước trong lab | Minh chứng |
|---|---|
| 1. Process và grain | [`docs/data_mart_design.md`](../../data_mart_design.md) mục 1; đầu file SQL |
| 2. Thiết kế dimensions/fact | ERD trong [`docs/data_mart_design.md`](../../data_mart_design.md), [`sales_mart.dbml`](../../../database/sales_mart.dbml) |
| 3. DDL và load | [`04-data-mart-first-run.txt`](04-data-mart-first-run.txt) phần B; khóa và bảng: [`04-mart-schema.txt`](04-mart-schema.txt) |
| 4. KPI từ mart | [`04-data-mart-first-run.txt`](04-data-mart-first-run.txt) phần C1–C5 |
| 5. Đối soát OLTP ↔ mart | [`04-data-mart-first-run.txt`](04-data-mart-first-run.txt) phần D: 15/15 PASS |

| Checkpoint | Kết quả |
|---|---|
| OLTP và mart tạo hoàn toàn từ scripts | `scripts/bootstrap.sh`, rồi `04_data_mart.sql` |
| Đúng grain 1 dòng / order_item | 12,717 item = 12,717 dòng fact, `order_item_id` UNIQUE |
| KPI khớp, sai lệch 0 | `revenue_diff` và `orders_diff` = 0 ở cả 6 tháng |
| Không còn orphan dimension key | 0 |
| Refresh dimension → fact | [`04-data-mart-rerun.txt`](04-data-mart-rerun.txt): chạy lại ghi 0 dòng, vẫn 15/15 PASS |
