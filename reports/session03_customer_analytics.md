# Lab 3 – KPI & Customer Analytics: kết quả và nhận xét

- SQL: [`sql/student/03_exercises_advanced.sql`](../sql/student/03_exercises_advanced.sql)
- Output đầy đủ: [`docs/evidence/session03/03-exercises-advanced.txt`](../docs/evidence/session03/03-exercises-advanced.txt)
- Dữ liệu: seed chính thức, đơn từ 01/01/2026 đến 29/06/2026 (giờ VN), đơn vị VND

**Quy ước:** chỉ tính order `completed`; Revenue = `SUM(order_total)`, giống Lab 2.

## TODO 1. Báo cáo tháng (CTE nhiều bước)

| Tháng | Orders | Customers | Revenue | AOV | So tháng trước | Đã thu tiền | Top category |
|---|---:|---:|---:|---:|---:|---:|---|
| 2026-01 | 654 | 479 | 8,231,711,000 | 12,586,714 | – | 88.92 % | Skincare |
| 2026-02 | 590 | 439 | 7,058,655,000 | 11,963,822 | −14.25 % | 87.88 % | Phones |
| 2026-03 | 712 | 497 | 8,998,721,500 | 12,638,654 | +27.48 % | 87.35 % | Skincare |
| 2026-04 | 623 | 464 | 7,801,828,500 | 12,522,999 | −13.30 % | 88.30 % | Kitchen |
| 2026-05 | 675 | 469 | 8,230,727,000 | 12,193,670 | +5.50 % | 84.48 % | Phones |
| 2026-06 | 626 | 466 | 7,756,301,000 | 12,390,257 | −5.76 % | 86.78 % | Skincare |

Doanh thu lên xuống chủ yếu theo số đơn, AOV ít thay đổi. Tháng 5 có tỷ lệ đã thu tiền thấp nhất.
Item và payment được gộp về 1 dòng/order trước khi join, nên `order_total` không bị nhân bản.

## TODO 2. Running revenue theo ngày

180 ngày liên tục, lũy kế đến 29/06 là **48,077,944,000**, bằng tổng revenue.
Có thêm lũy kế trong tháng và trung bình 7 ngày; 6 ngày đầu để trống vì chưa đủ 7 ngày.

## TODO 3. DENSE_RANK product trong từng category

Xếp theo net revenue, lấy hạng 1–3 của 15 category (45 dòng trong log). Hạng 1 của mỗi category chiếm
khoảng 5–10 % doanh thu category đó, tức là không category nào phụ thuộc vào một sản phẩm.

Xếp theo revenue không có đồng hạng, nên phần 3b dùng units của Kitchen để thấy khác biệt:
ba sản phẩm cùng 34 units đều hạng 6, sản phẩm kế tiếp là hạng 9 với `RANK` và hạng 7 với `DENSE_RANK`.

## TODO 4. first_purchase, recency, frequency, monetary

973 khách có ít nhất 1 đơn completed.

- **Recency** tính đến 30/06/2026 (ngày sau đơn cuối trong dữ liệu), không dùng `now()`, để chạy lại ra cùng kết quả.
- **Điểm 1–5** dùng `CUME_DIST` thay `NTILE(5)`, vì `NTILE` có thể cho hai khách cùng frequency điểm khác nhau.
- **Tên nhóm và ngưỡng** là quy ước tự đặt cho bài lab, không phải định nghĩa của doanh nghiệp.

| Nhóm | Khách | Recency TB (ngày) | Frequency TB | Monetary TB | % revenue |
|---|---:|---:|---:|---:|---:|
| Champions | 213 | 10.5 | 6.08 | 82,869,622 | 36.71 |
| At risk | 158 | 67.9 | 4.75 | 60,076,089 | 19.74 |
| Loyal | 171 | 23.0 | 4.95 | 54,245,652 | 19.29 |
| Hibernating | 227 | 90.7 | 2.11 | 24,502,678 | 11.57 |
| Recent | 113 | 11.7 | 2.56 | 28,050,916 | 6.59 |
| Needs attention | 91 | 32.2 | 2.43 | 32,162,907 | 6.09 |

213 khách Champions (22 % số khách) tạo ra 37 % doanh thu. Nhóm nên ưu tiên giữ chân là **At risk**:
158 khách từng mua nhiều, chiếm gần 20 % doanh thu, nhưng trung bình đã 68 ngày chưa mua lại.

## TODO 5. Cohort analysis

Cohort = tháng có đơn completed **đầu tiên**. Số trong bảng là % khách của cohort có mua trong tháng thứ n.

| Cohort | Khách | M0 | M1 | M2 | M3 | M4 | M5 |
|---|---:|---:|---:|---:|---:|---:|---:|
| 2026-01 | 479 | 100 | 45.93 | 50.10 | 45.09 | 47.39 | 47.60 |
| 2026-02 | 219 | 100 | 45.21 | 47.95 | 41.10 | 50.68 | |
| 2026-03 | 158 | 100 | 52.53 | 51.90 | 44.30 | | |
| 2026-04 | 60 | 100 | 46.67 | 43.33 | | | |
| 2026-05 | 42 | 100 | 38.10 | | | | |
| 2026-06 | 15 | 100 | | | | | |

Retention dao động quanh 40–50 % và không giảm dần theo thời gian.

**Giới hạn khi đọc bảng này:**
- Mọi khách đều đăng ký trong năm 2025 nhưng dữ liệu đơn chỉ bắt đầu từ 01/2026. "Đơn đầu tiên" là đơn đầu tiên
  **trong dữ liệu**, nên cohort tháng 1 có thể lẫn khách cũ, và cohort nhỏ dần không có nghĩa là khách mới đang giảm.
- Cohort tháng 5 và 6 chỉ có 42 và 15 khách, quá ít để kết luận.
- Nếu tính theo đơn đầu tiên ở **mọi trạng thái** thay vì completed, 143 khách sẽ chuyển sang cohort khác.

## Đối soát

16/16 phép kiểm tra PASS: tổng theo tháng, theo ngày, theo product, theo khách và theo cohort đều bằng
48,077,944,000; số khách RFM và tổng M0 của các cohort đều bằng 973.
