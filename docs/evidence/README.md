# Minh chứng Session 01

Repo: https://github.com/toanavailable/ecommerce-data-platform

| Phần | Nội dung | Thư mục |
|---|---|---|
| **Lab 01** (`labs/session_01.md`) | 6 bảng theo data contract, kiểm chứng FK + constraint | [`lab01/`](lab01/README.md) |
| Bài tập MD01-B1 | Thiết kế 7 bảng, setup Docker/DBeaver/Git, reflection | các file `01-*` bên dưới |

---

## Lab 01

Xem chi tiết: [`lab01/README.md`](lab01/README.md)

| Yêu cầu lab | File |
|---|---|
| ERD (DBML) | [`database/ecommerce_oltp.dbml`](../../database/ecommerce_oltp.dbml), ảnh `lab01/lab01-erd.png` |
| SQL | [`sql/student/01_create_oltp.sql`](../../sql/student/01_create_oltp.sql), [`sql/student/01_test_constraints.sql`](../../sql/student/01_test_constraints.sql) |
| Docker + DBeaver | `lab01/lab01-docker-ps.png`, `lab01/lab01-dbeaver.png` |
| Đúng 6 bảng, FK đúng | `lab01/lab01-ddl-run.txt` (+ chạy lại: `lab01/lab01-ddl-rerun.txt`) |
| Bản ghi sai bị từ chối | `lab01/lab01-constraint-test.txt` |

---

## Bài tập MD01-B1 (thiết kế 7 bảng)

Thiết kế 7 bảng (ID INT + bảng `order_status`) của bài tập được giữ ở
`sql/student/homework/` và `database/homework/`; trạng thái repo lúc nộp bài tập
được đánh tag `session-01-homework`. File `sql/student/01_create_oltp.sql` hiện là
bản Lab 01 (6 bảng theo data contract chính thức).

| Task | Minh chứng | File |
|---|---|---|
| 1.1 Setup | `docker compose ps` thấy container `ecommerce-postgres` Up (healthy) | `01-docker-ps.png`, bản text: `01-docker-ps.txt` |
| 1.1 Setup | DBeaver kết nối thành công, thấy database `ecommerce` | `01-dbeaver.png` |
| 1.1 Setup | Output `SELECT version();` + `SELECT current_database();` | `01-verify-db.txt` |
| 1.2 Schema | ERD 7 bảng + đường quan hệ | `01-erd.png`, DBML: [`database/homework/ecommerce_oltp_7tables.dbml`](../../database/homework/ecommerce_oltp_7tables.dbml) |
| 1.2 Schema | DDL hoàn chỉnh | [`sql/student/homework/01_create_oltp_7tables.sql`](../../sql/student/homework/01_create_oltp_7tables.sql) |
| 1.2 Schema | Log chạy DDL trên DB trống: `CREATE TABLE` x7, không `ERROR` | `01-ddl-log.txt` |
| 1.2 Schema | Kiểm tra PK / FK / CHECK sau khi tạo | `01-verify-schema.txt` |
| 1.3 Git | `git log --oneline` thấy `session-01: initial schema design` | `01-git-log.png`, bản text: `01-git-log.txt` |
| 1.4 Reflection | Bài viết 150–200 từ | [`docs/reflection_01.md`](../reflection_01.md) |
| Bonus 2.1 | Insert vi phạm bị chặn (`violates check constraint`) | `01-bonus-constraint-test.txt` |
| Bonus 2.2 | Hướng dẫn chạy scripts + comment quan hệ trong SQL | [`sql/README.md`](../../sql/README.md) |

- Link dbdiagram.io: <DÁN_LINK_DBDIAGRAM_VÀO_ĐÂY>
