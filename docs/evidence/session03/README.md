# Lab 3 – Minh chứng chạy

Đề: [`labs/session_03.md`](../../../labs/session_03.md) ·
SQL: [`03_exercises_advanced.sql`](../../../sql/student/03_exercises_advanced.sql) ·
Log: [`03-exercises-advanced.txt`](03-exercises-advanced.txt) ·
Nhận xét: [`reports/session03_customer_analytics.md`](../../../reports/session03_customer_analytics.md)

| Bước trong lab | Mục trong SQL và log |
|---|---|
| 1. Refactor bằng CTE | TODO 1: báo cáo tháng, 6 CTE |
| 2. Window functions và ranking | TODO 3: DENSE_RANK theo category; 3b: so sánh ROW_NUMBER / RANK / DENSE_RANK |
| 3. Running total theo thời gian | TODO 2: lũy kế, month-to-date, trung bình 7 ngày (180 ngày) |
| 4. Customer analytics / RFM-like | TODO 4: first_purchase, recency, frequency, monetary; 4b: nhóm khách |
| 5. Cohort analysis | TODO 5: cohort_month × activity_month; 5b: ma trận retention |

| Checkpoint | Kết quả |
|---|---|
| Không có lỗi blocking | `exit=0`, script bật `ON_ERROR_STOP` nên gặp lỗi sẽ dừng ngay |
| Kết quả đối soát được | 16/16 phép kiểm tra PASS (cuối log) |
| Source/config/log đúng thư mục | `sql/student/`, `labs/`, `docs/evidence/session03/`, `reports/` |
