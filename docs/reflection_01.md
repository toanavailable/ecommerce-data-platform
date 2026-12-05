# Reflection – Session 01

**1. Khó khăn khi cài Docker/DBeaver.** Lần đầu chạy `docker compose` báo không kết nối được Docker engine vì Docker Desktop chưa bật; mở Docker Desktop rồi kiểm tra bằng `docker info` là xong. Trên Windows, Git Bash tự đổi đường dẫn `/sql/...` thành `C:/Program Files/Git/sql/...`, nên phải thêm `MSYS_NO_PATHCONV=1`. Port 5432 cũng phải trống trước khi kết nối DBeaver.

**2. Chọn data type.** Tiền dùng `NUMERIC(14,2)` vì FLOAT sai số làm tròn: 0.1 + 0.2 không bằng đúng 0.3. Thời gian dùng `TIMESTAMPTZ` để lưu đúng thời điểm dù nguồn khác múi giờ. ID dùng `INTEGER` tự tăng để join nhanh, kèm mã nghiệp vụ `CUS000001` UNIQUE. Ví dụ: `unit_price = 10000000.00` được lưu chính xác.

**3. Quan hệ 1:N customers – orders.** Một khách hàng có nhiều đơn, mỗi đơn chỉ thuộc một khách. FK `orders.customer_id` nằm ở bảng con. Ví dụ: khách `CUS000001` có đơn `ORD000001`, `ORD000002`, `ORD000003`.

**4. Sửa schema sau này.** Khi đã có dữ liệu thì dùng `ALTER TABLE` (`ADD COLUMN`, `DROP/ADD CONSTRAINT`) trong một file script mới có đánh số, không sửa file cũ, chạy thử trên môi trường test trước. Chỉ tạo lại toàn bộ khi database còn trống.
