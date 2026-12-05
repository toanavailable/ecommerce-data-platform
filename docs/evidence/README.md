# Minh chứng Session 01

| Task | Minh chứng | File |
|---|---|---|
| 1.1 Setup | `docker compose ps` thấy container `ecommerce-postgres` Up (healthy) | `01-docker-ps.png`, bản text: `01-docker-ps.txt` |
| 1.1 Setup | DBeaver kết nối thành công, thấy database `ecommerce` | `01-dbeaver.png` |
| 1.1 Setup | Output `SELECT version();` + `SELECT current_database();` | `01-verify-db.txt` |
| 1.2 Schema | ERD 7 bảng + đường quan hệ | `01-erd.png` |
| 1.2 Schema | DDL hoàn chỉnh | [`sql/student/01_create_oltp.sql`](../../sql/student/01_create_oltp.sql) |
| 1.2 Schema | Log chạy DDL trên DB trống: `CREATE TABLE` x7, không `ERROR` | `01-ddl-log.txt` |
| 1.2 Schema | Kiểm tra PK / FK / CHECK sau khi tạo (thêm) | `01-verify-schema.txt` |
| 1.3 Git | `git log --oneline` thấy `session-01: initial schema design` | `01-git-log.png`, bản text: `01-git-log.txt` |
| 1.4 Reflection | Bài viết 150–200 từ | [`docs/reflection_01.md`](../reflection_01.md) |
| Bonus 2.1 | Insert vi phạm bị chặn (`violates check constraint`) | `01-bonus-constraint-test.txt` |
| Bonus 2.2 | Hướng dẫn chạy scripts + comment quan hệ trong SQL | [`sql/README.md`](../../sql/README.md) |

## ERD

- Ảnh: `01-erd.png` (sinh từ schema thật trong database, khớp `01_create_oltp.sql`)
- Nguồn DBML: [`database/ecommerce_oltp.dbml`](../../database/ecommerce_oltp.dbml)
- Link dbdiagram.io: <DÁN_LINK_DBDIAGRAM_VÀO_ĐÂY>

## Link repo GitHub

https://github.com/toanavailable/ecommerce-data-platform
