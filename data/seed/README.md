# Dataset seed (Session 02)

Sinh bằng [`src/generate_seed.py`](../../src/generate_seed.py) — chỉ dùng thư viện chuẩn Python,
random seed cố định nên chạy lại luôn ra **đúng cùng một bộ dữ liệu**.

| File | Số dòng | Ghi chú |
|---|---:|---|
| `categories.csv` | 10 | `CAT001`–`CAT010` |
| `customers.csv` | 1,000 | email unique; ~5% thiếu phone, ~3% thiếu city, ~2% thiếu segment |
| `products.csv` | 500 | 50 sản phẩm / category, giá VND log-uniform theo category |
| `orders.csv` | 5,000 | 01/01/2026 – 30/06/2026 (+07:00), có `order_total` |
| `order_items.csv` | 12,717 | 1–8 item / order, ~25% item có discount |
| `payments.csv` | 4,517 | tối đa 1 payment / order, `amount = order_total` |

Quy tắc dữ liệu (khớp `docs/business_requirements.md` + constraint của `core`):
- `order_total = SUM(quantity * unit_price - discount_amount)` của order đó.
- `payment_date >= order_date`; `order_date >= customers.created_at`.
- Order `pending` (300) chưa có payment; 183 order `cancelled` không có payment
  → **483 order thiếu payment** (5,000 − 4,517).
- Order `cancelled` có payment → `failed` / `refunded`; COD (`cash`) của order `shipped`
  và một phần `bank_transfer` của order `confirmed` → payment `pending`.
- 80 customer chưa mua hàng, 28 product chưa bán → dùng cho bài LEFT JOIN.

Sinh lại:

```bash
python src/generate_seed.py
```

Nạp vào PostgreSQL: xem [`sql/README.md`](../../sql/README.md#session-02--nạp-dataset-seed).
