# Lab 4 – Sales Data Mart: kết quả và nhận xét

- SQL: [`sql/student/04_data_mart.sql`](../sql/student/04_data_mart.sql)
- Thiết kế và ERD: [`docs/data_mart_design.md`](../docs/data_mart_design.md)
- Log: [`docs/evidence/session04/`](../docs/evidence/session04/README.md)

Mọi KPI dưới đây chỉ đọc từ schema `mart`. Revenue = `SUM(net_amount)` của đơn `completed`, đơn vị VND.

## KPI theo tháng

| Tháng | Revenue | Orders | AOV | Units |
|---|---:|---:|---:|---:|
| 2026-01 | 8,231,711,000 | 654 | 12,586,714 | 2,240 |
| 2026-02 | 7,058,655,000 | 590 | 11,963,822 | 1,911 |
| 2026-03 | 8,998,721,500 | 712 | 12,638,654 | 2,406 |
| 2026-04 | 7,801,828,500 | 623 | 12,522,999 | 2,127 |
| 2026-05 | 8,230,727,000 | 675 | 12,193,670 | 2,263 |
| 2026-06 | 7,756,301,000 | 626 | 12,390,257 | 2,082 |

Tổng 48,077,944,000 từ 3,880 đơn, trùng với Lab 2 và Lab 3.

## Theo category

| Hạng | Category | Revenue | Tỷ trọng |
|---:|---|---:|---:|
| 1 | Skincare | 4,776,238,500 | 9.93 % |
| 2 | Kitchen | 4,192,039,000 | 8.72 % |
| 3 | Phones | 3,818,082,500 | 7.94 % |
| 4 | Fitness | 3,648,597,000 | 7.59 % |
| 5 | Personal Care | 3,518,033,500 | 7.32 % |

Doanh thu trải đều trên 15 category, không category nào vượt 10 %.

## Theo customer segment

| Segment | Khách mua | Orders | Revenue | Revenue / khách |
|---|---:|---:|---:|---:|
| Standard | 549 | 2,255 | 28,241,059,000 | 51,440,909 |
| Silver | 233 | 899 | 10,975,640,000 | 47,105,751 |
| Gold | 147 | 571 | 6,854,916,500 | 46,632,085 |
| Platinum | 44 | 155 | 2,006,328,500 | 45,598,375 |

Khách Platinum **không** chi nhiều hơn khách Standard tính trên đầu người. Trong bộ dữ liệu này,
segment không phản ánh mức chi tiêu, nên không dùng segment thay cho RFM.

## Theo payment method

| Method | Orders | Revenue |
|---|---:|---:|
| e_wallet | 887 | 11,118,834,000 |
| bank_transfer | 870 | 10,943,505,500 |
| card | 874 | 10,940,254,000 |
| cash | 882 | 10,387,495,000 |
| unknown | 367 | 4,687,855,500 |

367 đơn completed (9.75 % doanh thu) chưa có bản ghi payment nào. Chúng được xếp vào `unknown`
thay vì bị loại, nếu không tổng doanh thu của mart sẽ thấp hơn OLTP.

## Đối soát OLTP ↔ mart

5 nhóm đối soát, 15 phép kiểm tra, sai lệch cho phép = 0: **15/15 PASS**.

| Nhóm | Nội dung | OLTP | Mart |
|---|---|---:|---:|
| 1. Số lượng | Item / order / customer / product | 12,717 / 5,000 / 994 / 500 | bằng nhau |
| 2. Khóa dimension | Thiếu khóa, trỏ sai dòng nguồn | 0 | 0 |
| 3. Giá trị | Net của mọi đơn | 61,706,432,000 | 61,706,432,000 |
| 3. Giá trị | Item lệch quantity / unit_price / discount / net | 0 | 0 |
| 4. Theo tháng | Revenue completed | 48,077,944,000 | 48,077,944,000 |
| 5. Category | Số category lệch hạng hoặc revenue | 0 | 0 |

Nhóm 3 và 4 lấy phía OLTP từ `orders.order_total`, phía mart từ từng item, nên hai số được tính theo hai đường khác nhau.

## Kiểm tra refresh

Đã thử trên một database tạm dựng từ script và seed (đã xóa sau khi thử):

| Tình huống | Kết quả |
|---|---|
| Chạy lại khi nguồn không đổi | 0 dòng bị ghi, fact giữ nguyên |
| Đổi city, tên category, trạng thái đơn; thêm payment mới; xóa 1 item | Mart cập nhật đúng, 14/14 PASS (trước khi thêm `unit_price`) |
| Đơn có ngày ngoài `dim_date` | Load dừng với lỗi, fact giữ nguyên |
| `order_total` ở nguồn sai 1 đồng | 3 phép kiểm tra FAIL, exit code khác 0 |
| Sửa `product_sk` của 1 dòng fact | Đối soát nhóm 2 phát hiện, FAIL |
| Tăng `unit_price` của 1 item ở nguồn (kèm `order_total`) | Dòng fact cập nhật giá và gross mới, 15/15 PASS |
| Mart cũ chưa có cột `unit_price` | Script xóa và tạo lại `fact_sales`, dimension giữ nguyên, 15/15 PASS |
