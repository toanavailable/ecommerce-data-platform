# RAW mẫu của run 1 (`20261222T140214-eb295b`)

`data/raw/` nằm trong `.gitignore` theo yêu cầu đề (Lab 1), nên toàn bộ RAW không được đẩy lên Git.
Thư mục này chép **nguyên byte** một số file của run 1 để người chấm xem được RAW thật:

| File | Nội dung |
|---|---|
| [`manifest.json`](manifest.json) | Manifest đầy đủ của run 1: 5 resource, 30 trang, số record và sha256 từng trang (không chứa API key) |
| [`customers/page_0001.json`](customers/page_0001.json) | Trang duy nhất của `/customers` (100 record, `has_next=false`) |
| [`orders/page_0001.json`](orders/page_0001.json) | Trang đầu của `/orders` (`has_next=true`, `total=600`) |
| [`orders/page_0006.json`](orders/page_0006.json) | Trang cuối của `/orders` (`has_next=false`) |

Kiểm tra file không bị sửa: sha256 của 3 trang trùng với giá trị ghi trong `manifest.json`.

```bash
sha256sum customers/page_0001.json orders/page_0001.json orders/page_0006.json
# 5ca68537ec98908e55a0ddb8ec4dc085d2c706c001d7bb004f47614b4de47c10  customers/page_0001.json
# 6ca9dcc629cb5251dc34de4e52138ff21f379945a3518b46b36938f92c9057c6  orders/page_0001.json
# 8b1b0fcfb974913102a4838e321e032d715a9d08c05aab3c486f8d32986cf864  orders/page_0006.json
```
