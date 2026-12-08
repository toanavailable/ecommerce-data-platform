# Lab 2 – 10 Business Questions: kết quả & nhận xét

- SQL: [`sql/student/02_exercises_basic.sql`](../sql/student/02_exercises_basic.sql) (TODO 1–10 của khóa học)
- Output đầy đủ: [`docs/evidence/session02/02-step4-business-questions.txt`](../docs/evidence/session02/02-step4-business-questions.txt)
- Đối soát: [`sql/student/02_reconciliation.sql`](../sql/student/02_reconciliation.sql) → [`02-step5-reconciliation.txt`](../docs/evidence/session02/02-step5-reconciliation.txt)
- Dữ liệu: seed chính thức `data/seed/*` – đơn từ 01/01/2026 đến 29/06/2026 (giờ VN)

**Quy ước:** Revenue = doanh thu net của order `completed` = `SUM(order_total)`
(ở grain item: `SUM(quantity * unit_price - discount_amount)`); AOV = Revenue / số order completed. Đơn vị VND.

| TODO | Câu hỏi | Metric | Grain | Bảng nguồn | Filter |
|---|---|---|---|---|---|
| 1 | Khách hàng active theo city | COUNT | city | customers | status = active |
| 2 | Top 10 sản phẩm unit_price cao nhất | unit_price | product | products ⋈ categories | – |
| 3 | Số đơn theo ngày và status | COUNT | (ngày, status) | orders | – |
| 4 | Revenue/AOV completed theo tháng | SUM, AVG | tháng | orders | completed |
| 5 | Revenue theo category | SUM item net | category | orders ⋈ order_items ⋈ products ⋈ categories (+ danh mục cha) | completed |
| 6 | Top 10 customers theo revenue | SUM(order_total), COUNT DISTINCT | customer | customers ⋈ orders | completed |
| 7 | Top 10 products theo quantity | SUM(quantity) | product | orders ⋈ order_items ⋈ products ⋈ categories | completed |
| 8 | Payment success rate | success / payments | toàn bộ, method | payments | – |
| 9 | Revenue theo channel | SUM, AVG, % | channel | orders | completed |
| 10 | Đối soát SUM(order_total) vs item net | SUM, chênh lệch | toàn bộ, status, order | orders, order_items | – |

---

### TODO 1. Khách hàng active theo city

| City | Active | | City | Active |
|---|---:|---|---|---:|
| Vinh | 109 | | Quang Ninh | 92 |
| Bac Ninh | 107 | | Da Nang | 91 |
| Ho Chi Minh City | 106 | | Hue | 91 |
| Hai Phong | 96 | | Nha Trang | 88 |
| Can Tho | 94 | | Hanoi | 82 |

**Validate:** 10 city, tổng = 956 khách active (44 inactive bị loại).

### TODO 2. Top 10 sản phẩm có unit_price cao nhất

| # | Product | Category | unit_price | Status |
|---:|---|---|---:|---|
| 1 | PRD000073 | Kitchen | 7,990,000 | active |
| 2 | PRD000268 | Accessories | 7,970,000 | active |
| 3 | PRD000412 | Furniture | 7,960,000 | active |
| 4 | PRD000297 | Skincare | 7,950,000 | active |
| 5 | PRD000300 | Sportswear | 7,920,000 | active |
| 6 | PRD000072 | Personal Care | 7,900,000 | discontinued |
| 7 | PRD000338 | Accessories | 7,870,000 | discontinued |
| 8 | PRD000361 | Accessories | 7,860,000 | active |
| 9 | PRD000173 | Skincare | 7,850,000 | active |
| 9 | PRD000241 | Lifestyle | 7,850,000 | active |

**Validate:** có 2 sản phẩm đồng giá 7,850,000 (đồng hạng 9) và cả 2 đều nằm trong top 10 → LIMIT không cắt mất ai.
Lưu ý top 10 có 2 sản phẩm `discontinued`; nếu câu hỏi là "đang bán" thì thêm `WHERE status = 'active'` (xem 2.4 ở bước 2).

### TODO 3. Số đơn theo ngày và status

707 dòng (ngày, status) trên 180 ngày; output đầy đủ trong log, kèm bảng pivot 1 dòng/ngày.
**Validate:** tổng mọi dòng = 5,000 order.

### TODO 4. Revenue/AOV completed theo tháng

| Tháng | Completed | Revenue | AOV |
|---|---:|---:|---:|
| 2026-01 | 654 | 8,231,711,000 | 12,586,714.07 |
| 2026-02 | 590 | 7,058,655,000 | 11,963,822.03 |
| 2026-03 | 712 | 8,998,721,500 | 12,638,653.79 |
| 2026-04 | 623 | 7,801,828,500 | 12,522,999.20 |
| 2026-05 | 675 | 8,230,727,000 | 12,193,669.63 |
| 2026-06 | 626 | 7,756,301,000 | 12,390,257.19 |
| **Tổng** | **3,880** | **48,077,944,000** | **12,391,222.68** |

Tháng 3 cao nhất, tháng 2 thấp nhất (cũng là tháng ít ngày nhất). AOV ổn định trong khoảng 11.96–12.64 triệu.
**Validate:** tổng 6 tháng = revenue toàn kỳ; AVG(order_total) = revenue / orders.

### TODO 5. Revenue theo category (JOIN 4 bảng)

| Category | Danh mục cha | Orders | Units | Revenue |
|---|---|---:|---:|---:|
| Skincare | Beauty | 824 | 1,217 | 4,776,238,500 |
| Kitchen | Home & Living | 813 | 1,163 | 4,192,039,000 |
| Phones | Electronics | 675 | 967 | 3,818,082,500 |
| Fitness | Sports | 587 | 819 | 3,648,597,000 |
| Personal Care | Beauty | 604 | 818 | 3,518,033,500 |
| Home Decor | Home & Living | 680 | 978 | 3,289,578,000 |
| Technology | Books | 667 | 962 | 3,020,981,000 |
| Makeup | Beauty | 672 | 946 | 3,013,922,500 |
| Outdoor | Sports | 630 | 879 | 2,873,363,500 |
| Sportswear | Sports | 501 | 685 | 2,816,603,500 |
| Computers | Electronics | 625 | 871 | 2,810,318,000 |
| Accessories | Electronics | 558 | 771 | 2,809,430,000 |
| Furniture | Home & Living | 525 | 727 | 2,726,178,000 |
| Business | Books | 485 | 660 | 2,460,435,500 |
| Lifestyle | Books | 426 | 566 | 2,304,143,500 |

Gộp lên danh mục cha: Beauty 23.52% · Home & Living 21.23% · Electronics 19.63% · Sports 19.42% · Books 16.19%.
Sản phẩm chỉ gắn với 15 danh mục con; 5 danh mục gốc không có sản phẩm trực tiếp.
**Validate:** tổng 15 category = SUM(order_total) completed = 48,077,944,000 (JOIN không làm mất/nhân dòng).

### TODO 6. Top 10 customers theo revenue

| # | Customer | Segment | City | Orders | Revenue | AOV |
|---:|---|---|---|---:|---:|---:|
| 1 | CUS000736 Gordon Rogers | Standard | Nha Trang | 10 | 173,654,000 | 17,365,400 |
| 2 | CUS000475 Carla Lee | Standard | Hue | 8 | 164,104,000 | 20,513,000 |
| 3 | CUS000271 Cindy Blair | Standard | Nha Trang | 9 | 150,793,500 | 16,754,833 |
| 4 | CUS000568 Reginald Austin | Silver | Can Tho | 8 | 150,558,500 | 18,819,813 |
| 5 | CUS000646 Ashley Small | Standard | Vinh | 9 | 150,469,500 | 16,718,833 |
| 6 | CUS000304 Roberto Moon | Standard | Ho Chi Minh City | 10 | 150,294,000 | 15,029,400 |
| 7 | CUS000575 Jessica Marquez | Gold | Nha Trang | 11 | 148,920,000 | 13,538,182 |
| 8 | CUS000094 David Marquez | Standard | Vinh | 8 | 148,882,000 | 18,610,250 |
| 9 | CUS000838 Nicole Clark | Standard | Hanoi | 7 | 143,993,000 | 20,570,429 |
| 10 | CUS000920 Linda Ward | Gold | Ho Chi Minh City | 6 | 143,088,000 | 23,848,000 |

7/10 khách top là `Standard` – phân khúc chưa phản ánh giá trị thực → gợi ý xét lại tiêu chí phân khúc.
Revenue dùng `SUM(order_total)` an toàn vì **không** join `order_items`.
**Validate:** liệt kê tay 10 đơn của CUS000736, tổng = 173,654,000.

### TODO 7. Top 10 products theo quantity (đơn completed)

| # | Product | Category | Units | Orders | Net revenue |
|---:|---|---|---:|---:|---:|
| 1 | PRD000289 | Kitchen | 55 | 38 | 199,996,500 |
| 2 | PRD000185 | Makeup | 45 | 34 | 30,996,000 |
| 3 | PRD000375 | Skincare | 45 | 30 | 208,005,000 |
| 4 | PRD000251 | Skincare | 43 | 30 | 30,954,000 |
| 5 | PRD000309 | Home Decor | 43 | 26 | 297,192,000 |
| 6 | PRD000360 | Computers | 43 | 31 | 160,792,000 |
| 7 | PRD000018 | Technology | 42 | 28 | 62,465,000 |
| 8 | PRD000428 | Outdoor | 41 | 29 | 219,912,000 |
| 9 | PRD000189 | Makeup | 40 | 26 | 22,905,500 |
| 10 | PRD000226 | Sportswear | 40 | 30 | 194,427,000 |

Bán nhiều chưa chắc doanh thu cao (PRD000185: 45 units nhưng chỉ 31 triệu).
**Validate:** có **3** sản phẩm cùng 40 units ở vị trí thứ 10 nhưng `LIMIT 10` chỉ giữ 2 (đồng hạng xếp theo
`product_id`). Nếu muốn giữ cả đồng hạng: dùng `RANK() ... WHERE rnk <= 10`.
Giả định: chỉ tính đơn `completed` (cùng phạm vi với Revenue).

### TODO 8. Payment success rate

**89.77 %** (4,055 / 4,517 payment).

| Method | Payments | Success | Failed | Pending | Refunded | Success rate |
|---|---:|---:|---:|---:|---:|---:|
| card | 1,127 | 1,027 | 60 | 32 | 8 | 91.13 % |
| bank_transfer | 1,127 | 1,013 | 80 | 22 | 12 | 89.88 % |
| cash | 1,114 | 999 | 65 | 41 | 9 | 89.68 % |
| e_wallet | 1,149 | 1,016 | 71 | 46 | 16 | 88.42 % |

**Validate:** 4,055 + 276 + 141 + 45 = 4,517 (ROLLUP).

### TODO 9. Revenue theo channel

| Channel | Completed | Revenue | AOV | % |
|---|---:|---:|---:|---:|
| mobile_app | 1,740 | 21,663,594,500 | 12,450,341.67 | 45.06 |
| web | 1,740 | 21,452,921,000 | 12,329,264.94 | 44.62 |
| social | 400 | 4,961,428,500 | 12,403,571.25 | 10.32 |

mobile_app và web ngang nhau (~45%), social chỉ ~10% nhưng AOV tương đương → có dư địa tăng trưởng.
**Validate:** tổng 3 channel = 48,077,944,000.

### TODO 10. Đối soát SUM(order_total) với tổng item net amount

| Status | Orders | SUM(order_total) | SUM(item net) | Chênh lệch | Order lệch |
|---|---:|---:|---:|---:|---:|
| cancelled | 246 | 2,986,191,500 | 2,986,191,500 | 0 | 0 |
| completed | 3,880 | 48,077,944,000 | 48,077,944,000 | 0 | 0 |
| confirmed | 266 | 3,129,764,500 | 3,129,764,500 | 0 | 0 |
| pending | 147 | 1,835,276,500 | 1,835,276,500 | 0 | 0 |
| shipped | 461 | 5,677,255,500 | 5,677,255,500 | 0 | 0 |
| **ALL** | **5,000** | **61,706,432,000** | **61,706,432,000** | **0** | **0** |

Khớp tuyệt đối ở cả tổng lẫn từng order; không có order nào thiếu item.
Item net được tổng hợp ở grain order **trước** khi join với `orders` để không nhân bản `order_total`.

---

## Bước 5 – Đối soát & phát hiện

- 12/12 check PASS: tổng theo tháng / category / customer / channel đều = 48,077,944,000; AOV = revenue/orders;
  success rate tính 2 cách bằng nhau; COUNT order trước/sau JOIN không đổi; `payments.amount = order_total`.
- **Lỗi JOIN 1:N:** `SUM(order_total)` sau khi join `order_items` → 3,880 order thành 9,933 dòng,
  revenue bị thổi lên 149,118,692,500 (**×3.10**).
- **Phát hiện dữ liệu:** 367 order `completed` (4,687,855,500 VND) **chưa có payment** và 122 order completed
  có payment `failed/pending/refunded` → revenue theo payment success (41,956,514,500) thấp hơn revenue theo order.
  Cần làm rõ với nghiệp vụ trước khi báo cáo doanh thu "đã thu tiền".
