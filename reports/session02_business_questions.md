# Lab 2 – 10 Business Questions (Session 02)

- SQL: [`sql/student/02_business_questions.sql`](../sql/student/02_business_questions.sql)
- Output chạy thật: [`docs/evidence/session02/02-business-questions.txt`](../docs/evidence/session02/02-business-questions.txt)
- Dữ liệu: dataset seed (01/01/2026 – 30/06/2026, giờ Việt Nam), xem [`data/seed/`](../data/seed/README.md)

**Định nghĩa dùng chung:** Revenue = doanh thu net của order `completed`
(`SUM(order_total)` ở grain order, hoặc `SUM(quantity * unit_price - discount_amount)` ở grain item);
AOV = Revenue / số order completed. Đơn vị: VND.

| # | Nhóm | Câu hỏi | Metric | Grain | Bảng nguồn | Kỹ thuật |
|---|---|---|---|---|---|---|
| Q1 | Filter + aggregate | Doanh thu, số đơn, AOV theo tháng | SUM, COUNT, AVG | tháng | orders | WHERE, GROUP BY |
| Q2 | Filter + aggregate | Đơn ≥ 20 triệu từ 01/05/2026 chiếm bao nhiêu % doanh thu | COUNT/SUM FILTER, % | tháng | orders | WHERE ngày, FILTER |
| Q3 | Filter + aggregate | Phân khúc khách hàng nào doanh thu/AOV cao nhất | customers, buyers, revenue, AOV | segment | customers, orders | LEFT JOIN, COALESCE, HAVING |
| Q4 | JOIN report | Doanh thu & lợi nhuận gộp theo category | SUM item net, % | category | orders ⋈ order_items ⋈ products ⋈ categories | **JOIN 4 bảng**, window % |
| Q5 | JOIN report | Top 10 sản phẩm theo doanh thu net | net revenue, units | product | orders ⋈ order_items ⋈ products ⋈ categories | **JOIN 4 bảng**, RANK |
| Q6 | JOIN report | Khách hàng chưa từng mua hàng theo thành phố | COUNT | city | customers ⟕ orders | LEFT JOIN + IS NULL |
| Q7 | Top | Top 10 khách hàng theo doanh thu | revenue, COUNT DISTINCT order, AOV | customer | customers ⋈ orders | **JOIN**, DENSE_RANK |
| Q8 | Payment | Tỷ lệ thanh toán thành công theo phương thức; order thiếu payment | success rate % | payment_method / order status | payments; orders ⟕ payments | FILTER, GROUPING SETS, LEFT JOIN |
| Q9 | Channel | Kênh nào hiệu quả nhất | revenue, AOV, cancel rate, share | channel | orders | FILTER, window % |
| Q10 | Reconcile | Revenue/AOV có khớp giữa orders, order_items, payments | revenue, AOV, độ lệch | phép kiểm | orders ⋈ order_items ⋈ products ⋈ categories; orders ⋈ payments | **JOIN 4 bảng**, CTE, đối soát, fan-out |

Checkpoint slide: ✅ 10 câu · ✅ ≥ 3 truy vấn JOIN nhiều bảng (Q4, Q5, Q10 – JOIN 4 bảng; thêm Q3, Q6, Q7, Q8 JOIN 2 bảng) ·
✅ truy vấn đối soát revenue/AOV (Q1, Q4, Q9 validate + Q10).

---

## Kết quả & nhận xét

### Q1. Doanh thu, số đơn, AOV theo tháng

| Tháng | Orders | Revenue | AOV |
|---|---:|---:|---:|
| 2026-01 | 510 | 4,420,706,000 | 8,668,051 |
| 2026-02 | 499 | 4,392,232,000 | 8,802,068 |
| 2026-03 | 670 | 5,706,187,000 | 8,516,697 |
| 2026-04 | 747 | 7,855,542,000 | 10,516,120 |
| 2026-05 | 615 | 5,719,344,000 | 9,299,746 |
| 2026-06 | 559 | 4,509,546,000 | 8,067,166 |

Tháng 4 cao nhất cả về số đơn lẫn AOV. Số đơn completed tháng 5–6 giảm một phần vì
đơn cuối kỳ còn đang `pending/confirmed/shipped`.
**Validate:** tổng 6 tháng = 32,603,557,000 = tổng toàn kỳ.

### Q2. Đơn giá trị cao (≥ 20 triệu) từ 01/05/2026

| Tháng | Completed | Đơn ≥ 20tr | Doanh thu đơn ≥ 20tr | % doanh thu |
|---|---:|---:|---:|---:|
| 2026-05 | 615 | 68 | 3,136,222,000 | 54.84 % |
| 2026-06 | 559 | 56 | 2,277,236,000 | 50.50 % |

~10% số đơn tạo ra hơn 50% doanh thu → doanh thu phụ thuộc mạnh vào đơn giá trị cao.
**Validate:** đếm trực tiếp bằng WHERE = 124 = 68 + 56.

### Q3. Phân khúc khách hàng (HAVING ≥ 100 đơn)

| Segment | Customers | Buyers | Completed orders | Revenue | AOV |
|---|---:|---:|---:|---:|---:|
| regular | 597 | 543 | 2,114 | 19,630,047,000 | 9,285,737 |
| vip | 136 | 121 | 986 | 8,462,960,000 | 8,583,124 |
| new | 249 | 203 | 441 | 3,795,750,000 | 8,607,143 |

`regular` đóng góp 60% doanh thu. `vip` có tần suất mua cao nhất (~8 đơn/khách) nhưng AOV không cao hơn.
Nhóm `unknown` (18 khách NULL segment) bị HAVING loại vì < 100 đơn.
**Validate:** 982 có segment + 18 NULL = 1,000 (COUNT(col) bỏ qua NULL).

### Q4. Doanh thu theo category (JOIN 4 bảng)

| Category | Orders | Units | Revenue | % | Gross profit |
|---|---:|---:|---:|---:|---:|
| Computers & Accessories | 907 | 1,456 | 12,499,513,000 | 38.34 | 3,290,172,000 |
| Electronics | 836 | 1,296 | 11,080,385,000 | 33.99 | 3,254,795,000 |
| Sports & Outdoors | 852 | 1,321 | 3,857,846,000 | 11.83 | 1,533,679,000 |
| Home & Kitchen | 863 | 1,379 | 1,891,962,000 | 5.80 | 627,641,000 |
| Toys & Kids | 1,234 | 2,085 | 1,135,403,000 | 3.48 | 318,851,000 |
| Fashion | 710 | 1,109 | 702,970,000 | 2.16 | 195,259,000 |
| Beauty | 762 | 1,172 | 586,318,000 | 1.80 | 186,705,000 |
| Health | 442 | 653 | 374,678,000 | 1.15 | 108,954,000 |
| Books | 725 | 1,123 | 252,189,000 | 0.77 | 80,895,000 |
| Grocery | 934 | 1,508 | 222,293,000 | 0.68 | 64,763,000 |

2 category công nghệ chiếm 72% doanh thu; `Toys & Kids` bán nhiều đơn nhất nhưng giá trị thấp.
**Validate:** tổng các category = SUM(order_total) completed = 32,603,557,000.

### Q5. Top 10 sản phẩm (JOIN 4 bảng)

| # | Product | Category | Units | Orders | Net revenue |
|---:|---|---|---:|---:|---:|
| 1 | PRD000141 Orbit Earbuds 35 | Electronics | 495 | 337 | 3,761,187,000 |
| 2 | PRD000070 Pro Keyboard 17 | Computers & Accessories | 73 | 56 | 3,179,944,000 |
| 3 | PRD000385 Sprint Dumbbell 42 | Sports & Outdoors | 581 | 415 | 2,779,631,000 |
| 4 | PRD000330 Ultra Monitor 49 | Computers & Accessories | 91 | 56 | 2,531,639,000 |
| 5 | PRD000021 Nova Camera 90 | Electronics | 41 | 28 | 1,275,541,000 |
| 6 | PRD000120 Gaming Mouse 49 | Computers & Accessories | 58 | 42 | 946,150,000 |
| 7 | PRD000201 Zen Smartwatch 55 | Electronics | 45 | 32 | 905,147,000 |
| 8 | PRD000181 Pulse Earbuds 88 | Electronics | 119 | 93 | 867,315,000 |
| 9 | PRD000420 X Laptop 33 | Computers & Accessories | 43 | 25 | 723,745,000 |
| 10 | PRD000100 Ultra Webcam 70 | Computers & Accessories | 17 | 14 | 656,156,000 |

Có 2 kiểu sản phẩm top: bán số lượng lớn (Earbuds, Dumbbell) và giá cao bán ít (Keyboard, Monitor).
**Validate:** 28 sản phẩm chưa từng bán (26 active, 2 inactive) – tìm bằng LEFT JOIN.

### Q6. Khách hàng chưa từng mua hàng (LEFT JOIN)

80 khách chưa mua, nhiều nhất ở Hà Nội (28) và TP.HCM (25); chỉ 3 khách trong số đó `inactive`
→ 77 khách active là tệp cần kích hoạt (remarketing).
**Validate:** LEFT JOIN ra 5,080 dòng = 5,000 order khớp + 80 dòng NULL; `COUNT(*)` ≠ `COUNT(o.order_id)`;
920 buyers + 80 non-buyers = 1,000.

### Q7. Top 10 khách hàng

| # | Customer | Segment | City | Orders | Revenue | AOV |
|---:|---|---|---|---:|---:|---:|
| 1 | CUS000163 Ngo Ngoc Hieu | regular | Can Tho | 4 | 323,060,000 | 80,765,000 |
| 2 | CUS000805 Pham Ngoc Vy | vip | Ha Noi | 13 | 271,559,000 | 20,889,154 |
| 3 | CUS000901 Duong Quoc Quynh | regular | Hue | 5 | 233,770,000 | 46,754,000 |
| 4 | CUS000608 Duong Ngoc Tam | regular | Da Nang | 8 | 205,050,000 | 25,631,250 |
| 5 | CUS000979 Ly Hoang Mai | regular | Bien Hoa | 6 | 202,351,000 | 33,725,167 |
| 6 | CUS000949 Tran Gia Quan | vip | Hai Phong | 13 | 201,589,000 | 15,506,846 |
| 7 | CUS000035 Hoang Bao Tam | vip | Quy Nhon | 9 | 175,123,000 | 19,458,111 |
| 8 | CUS000896 Tran Ngoc Tam | regular | Can Tho | 4 | 171,285,000 | 42,821,250 |
| 9 | CUS000075 Pham Kim Binh | vip | Ho Chi Minh | 11 | 169,798,000 | 15,436,182 |
| 10 | CUS000503 Dang Ngoc Vy | vip | Nha Trang | 12 | 165,720,000 | 13,810,000 |

Khách #1 chỉ 4 đơn nhưng có 1 đơn 227.7 triệu. Revenue dùng `SUM(order_total)` an toàn vì **không** join `order_items`.
**Validate:** liệt kê tay 4 đơn của khách #1: 28,199,000 + 691,000 + 227,674,000 + 66,496,000 = 323,060,000 ✔.

### Q8. Thanh toán

| Method | Payments | Success | Failed | Pending | Refunded | Success rate |
|---|---:|---:|---:|---:|---:|---:|
| card | 1,335 | 1,277 | 40 | 0 | 18 | 95.66 % |
| e_wallet | 1,339 | 1,274 | 46 | 0 | 19 | 95.15 % |
| bank_transfer | 934 | 883 | 25 | 13 | 13 | 94.54 % |
| cash | 909 | 764 | 39 | 89 | 17 | 84.05 % |
| **ALL** | **4,517** | **4,198** | **150** | **102** | **67** | **92.94 %** |

`cash` (COD) thấp nhất do 89 payment còn `pending` (đơn đang giao). 483 order chưa có payment
= 300 `pending` + 183 `cancelled`; không có order completed/shipped/confirmed nào thiếu payment.
**Validate:** 4,517 payment + 483 order thiếu payment = 5,000 order.

### Q9. Kênh bán hàng

| Channel | All orders | Completed | Revenue | AOV | Cancel rate | Revenue share |
|---|---:|---:|---:|---:|---:|---:|
| web | 2,239 | 1,570 | 14,051,635,000 | 8,950,086 | 9.11 % | 43.10 % |
| mobile_app | 1,992 | 1,468 | 13,716,061,000 | 9,343,366 | 7.48 % | 42.07 % |
| social | 769 | 562 | 4,835,861,000 | 8,604,735 | 6.11 % | 14.83 % |

`web` dẫn đầu doanh thu nhưng tỷ lệ hủy cao nhất; `mobile_app` có AOV cao nhất và tỷ lệ hủy thấp hơn web.
**Validate:** tổng các kênh = 5,000 order, revenue 32,603,557,000.

### Q10. Đối soát Revenue / AOV

| Nguồn | Completed orders | Revenue | AOV |
|---|---:|---:|---:|
| `orders.order_total` | 3,600 | 32,603,557,000 | 9,056,543.61 |
| `order_items ⋈ products ⋈ categories` (net) | 3,600 | 32,603,557,000 | 9,056,543.61 |
| `payments` (success) | 3,600 | 32,603,557,000 | 9,056,543.61 |

3 nguồn khớp tuyệt đối. Kiểm tra chất lượng: duplicate PK = 0, `order_total` lệch item = 0,
order completed chưa thanh toán = 0, order completed không có payment = 0; sample 5 order tính tay khớp.

**Bẫy JOIN 1:N (Q10b):** nếu `SUM(order_total)` **sau khi** join `order_items`, 3,600 order thành
9,146 dòng và doanh thu bị thổi lên 99,997,780,000 (**×3.07**) — đúng cảnh báo trong slide
"Không SUM(order_total) sau khi join order_items nếu chưa xử lý grain".
