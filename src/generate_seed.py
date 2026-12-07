"""Sinh dataset seed cho Session 02 (SQL thực chiến cho phân tích kinh doanh).

Quy mô theo slide "Dataset seed":
    1,000 customers · 500 products · 5,000 orders · 12,717 order_items · 4,517 payments
(+ 10 categories).

- Chỉ dùng thư viện chuẩn Python, random seed cố định -> chạy lại luôn ra cùng 1 bộ dữ liệu.
- Tuân thủ docs/data_contract.md và mọi constraint trong sql/student/01_create_oltp.sql.
- Có sẵn "tình huống" cho bài SQL: customer chưa mua hàng, product chưa bán,
  order không có payment, cột NULL (phone/city/segment), discount, nhiều trạng thái.

Chạy:  python src/generate_seed.py            (ghi ra data/seed/*.csv)
"""

from __future__ import annotations

import csv
import random
from collections import Counter
from datetime import datetime, timedelta, timezone
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path

SEED = 20260502
N_CUSTOMERS = 1_000
N_PRODUCTS = 500
N_ORDERS = 5_000
N_ORDER_ITEMS = 12_717
N_PAYMENTS = 4_517
MAX_ITEMS_PER_ORDER = 8
SOURCE_SYSTEM = "seed_csv"

TZ = timezone(timedelta(hours=7))  # Asia/Ho_Chi_Minh
CUSTOMER_FROM = datetime(2025, 6, 1, tzinfo=TZ)
CUSTOMER_TO = datetime(2026, 5, 31, 23, 59, tzinfo=TZ)
ORDER_FROM = datetime(2026, 1, 1, tzinfo=TZ)
ORDER_TO = datetime(2026, 6, 30, 23, 59, tzinfo=TZ)

# Số order theo trạng thái (tổng = 5,000). Payment: mỗi order tối đa 1 payment.
ORDER_STATUS_COUNTS = {
    "completed": 3_600,
    "shipped": 400,
    "confirmed": 300,
    "cancelled": 400,
    "pending": 300,
}
# pending: chưa thanh toán (300 không có payment);
# cancelled: 183 không có payment + 217 có payment failed/refunded  -> 483 order thiếu payment
CANCELLED_WITHOUT_PAYMENT = 183
CANCELLED_REFUNDED = 67  # còn lại (217 - 67 = 150) là failed

OUT_DIR = Path(__file__).resolve().parents[1] / "data" / "seed"

CATEGORIES = [
    # (tên, giá min, giá max) - VND
    ("Electronics", 1_500_000, 35_000_000),
    ("Fashion", 150_000, 2_500_000),
    ("Home & Kitchen", 100_000, 8_000_000),
    ("Beauty", 80_000, 1_500_000),
    ("Sports & Outdoors", 120_000, 6_000_000),
    ("Books", 50_000, 500_000),
    ("Toys & Kids", 80_000, 2_000_000),
    ("Grocery", 20_000, 600_000),
    ("Health", 60_000, 1_800_000),
    ("Computers & Accessories", 200_000, 45_000_000),
]
PRODUCT_WORDS = {
    "Electronics": (["Smartphone", "Tablet", "Smartwatch", "Earbuds", "Speaker", "Smart TV", "Camera"],
                    ["Nova", "Aero", "Pulse", "Zen", "Volt", "Orbit"]),
    "Fashion": (["T-Shirt", "Jeans", "Sneakers", "Jacket", "Dress", "Backpack", "Cap"],
                ["Urban", "Classic", "Street", "Basic", "Linen", "Denim"]),
    "Home & Kitchen": (["Rice Cooker", "Air Fryer", "Blender", "Pan Set", "Kettle", "Vacuum", "Lamp"],
                       ["Home", "Chef", "Pure", "Cozy", "Smart", "Eco"]),
    "Beauty": (["Serum", "Sunscreen", "Cleanser", "Lipstick", "Toner", "Mask", "Moisturizer"],
               ["Glow", "Aqua", "Rose", "Velvet", "Fresh", "Silk"]),
    "Sports & Outdoors": (["Yoga Mat", "Dumbbell", "Running Shoes", "Tent", "Bicycle Helmet", "Jersey"],
                          ["Pro", "Active", "Trail", "Peak", "Flex", "Sprint"]),
    "Books": (["Novel", "Cookbook", "Comic", "Textbook", "Self-help Book", "Dictionary"],
              ["Edition", "Collection", "Vol.", "Series", "Classic", "Pocket"]),
    "Toys & Kids": (["Lego Set", "Puzzle", "Doll", "RC Car", "Board Game", "Baby Bottle"],
                    ["Mini", "Happy", "Little", "Super", "Smart", "Fun"]),
    "Grocery": (["Coffee", "Green Tea", "Rice", "Fish Sauce", "Cashew", "Instant Noodles", "Honey"],
                ["Organic", "Premium", "Daily", "Family", "Farm", "Gold"]),
    "Health": (["Vitamin C", "Omega 3", "Thermometer", "Face Mask Box", "Protein", "Massage Gun"],
               ["Care", "Plus", "Vital", "Daily", "Max", "Life"]),
    "Computers & Accessories": (["Laptop", "Mouse", "Keyboard", "Monitor", "SSD", "Router", "Webcam"],
                                ["X", "Pro", "Air", "Ultra", "Lite", "Gaming"]),
}

LAST_NAMES = ["Nguyen", "Tran", "Le", "Pham", "Hoang", "Huynh", "Phan", "Vu", "Vo", "Dang",
              "Bui", "Do", "Ho", "Ngo", "Duong", "Ly"]
MIDDLE_NAMES = ["Van", "Thi", "Minh", "Ngoc", "Duc", "Thu", "Gia", "Hoang", "Thanh", "Bao", "Quoc", "Kim"]
FIRST_NAMES = ["An", "Binh", "Chi", "Dung", "Giang", "Ha", "Hai", "Hieu", "Hoa", "Hung", "Huong",
               "Khanh", "Lan", "Linh", "Long", "Mai", "Nam", "Nga", "Phong", "Phuong", "Quan",
               "Quynh", "Son", "Tam", "Thao", "Trang", "Trung", "Tuan", "Uyen", "Viet", "Vy", "Yen"]
CITIES = [("Ha Noi", 30), ("Ho Chi Minh", 32), ("Da Nang", 8), ("Hai Phong", 6), ("Can Tho", 5),
          ("Nha Trang", 4), ("Hue", 4), ("Bien Hoa", 4), ("Vung Tau", 3), ("Quy Nhon", 2), ("Da Lat", 2)]
SEGMENTS = [("regular", 60), ("new", 25), ("vip", 15)]
EMAIL_DOMAINS = ["gmail.com", "yahoo.com", "outlook.com", "example.com"]
CHANNELS = [("web", 45), ("mobile_app", 40), ("social", 15)]
PAYMENT_METHODS = [("card", 30), ("e_wallet", 30), ("bank_transfer", 20), ("cash", 20)]

rng = random.Random(SEED)


def pick(weighted: list[tuple[str, int]]) -> str:
    values, weights = zip(*weighted)
    return rng.choices(values, weights=weights, k=1)[0]


def rand_dt(start: datetime, end: datetime) -> datetime:
    seconds = int((end - start).total_seconds())
    return start + timedelta(seconds=rng.randint(0, seconds))


def ts(dt: datetime) -> str:
    return dt.isoformat(timespec="seconds")  # 2026-01-05T09:12:33+07:00


def money(x: Decimal | int | float) -> str:
    return str(Decimal(x).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))


def round_price(x: float) -> int:
    step = 1_000 if x < 1_000_000 else 10_000
    return max(step, int(round(x / step)) * step)


def write_csv(name: str, header: list[str], rows: list[list]) -> None:
    path = OUT_DIR / name
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)
    print(f"  {name:<18} {len(rows):>6} rows")


# ---------------------------------------------------------------- categories
def gen_categories() -> list[dict]:
    created = datetime(2025, 1, 1, 8, 0, tzinfo=TZ)
    return [
        {"category_id": f"CAT{i:03d}", "category_name": name, "min": lo, "max": hi,
         "created_at": created, "updated_at": created}
        for i, (name, lo, hi) in enumerate(CATEGORIES, start=1)
    ]


# ---------------------------------------------------------------- customers
def gen_customers() -> list[dict]:
    customers, emails = [], set()
    for i in range(1, N_CUSTOMERS + 1):
        last, middle, first = rng.choice(LAST_NAMES), rng.choice(MIDDLE_NAMES), rng.choice(FIRST_NAMES)
        base = f"{first}.{last}".lower()
        email = f"{base}{i:04d}@{rng.choice(EMAIL_DOMAINS)}"
        assert email not in emails
        emails.add(email)
        created = rand_dt(CUSTOMER_FROM, CUSTOMER_TO)
        customers.append({
            "customer_id": f"CUS{i:06d}",
            "full_name": f"{last} {middle} {first}",
            "email": email,
            # ~5% thiếu phone, ~3% thiếu city, ~2% thiếu segment -> luyện IS NULL / COALESCE
            "phone": None if rng.random() < 0.05 else f"0{rng.choice([3, 5, 7, 8, 9])}{rng.randint(10_000_000, 99_999_999)}",
            "city": None if rng.random() < 0.03 else pick(CITIES),
            "customer_segment": None if rng.random() < 0.02 else pick(SEGMENTS),
            "status": "inactive" if rng.random() < 0.05 else "active",
            "created_at": created,
            "updated_at": created + timedelta(days=rng.randint(0, 30)),
        })
    return customers


# ---------------------------------------------------------------- products
def gen_products(categories: list[dict]) -> list[dict]:
    products = []
    for i in range(1, N_PRODUCTS + 1):
        cat = categories[(i - 1) % len(categories)]  # 50 product / category
        nouns, styles = PRODUCT_WORDS[cat["category_name"]]
        # log-uniform: nhiều sản phẩm rẻ, ít sản phẩm đắt
        lo, hi = cat["min"], cat["max"]
        price = round_price(lo * (hi / lo) ** rng.random())
        cost = round_price(price * rng.uniform(0.55, 0.8))
        r = rng.random()
        created = rand_dt(datetime(2025, 1, 1, tzinfo=TZ), datetime(2025, 12, 31, tzinfo=TZ))
        products.append({
            "product_id": f"PRD{i:06d}",
            "category_id": cat["category_id"],
            "product_name": f"{rng.choice(styles)} {rng.choice(nouns)} {rng.randint(1, 99):02d}",
            "unit_price": price,
            "cost_price": min(cost, price),
            "status": "active" if r < 0.90 else ("inactive" if r < 0.96 else "discontinued"),
            "created_at": created,
            "updated_at": created + timedelta(days=rng.randint(0, 60)),
        })
    return products


# ---------------------------------------------------------------- orders + items
def gen_orders(customers: list[dict]) -> list[dict]:
    # ~92% customer có mua hàng; phần còn lại chưa từng mua (bài LEFT JOIN)
    buyers = rng.sample(customers, k=int(N_CUSTOMERS * 0.92))
    seg_weight = {"vip": 4.0, "regular": 2.0, "new": 1.0, None: 1.5}
    weights = [seg_weight[c["customer_segment"]] for c in buyers]

    statuses = [s for s, n in ORDER_STATUS_COUNTS.items() for _ in range(n)]
    assert len(statuses) == N_ORDERS

    raw = []
    for _ in range(N_ORDERS):
        cust = rng.choices(buyers, weights=weights, k=1)[0]
        start = max(ORDER_FROM, cust["created_at"])
        raw.append({"customer": cust, "order_date": rand_dt(start, ORDER_TO), "channel": pick(CHANNELS)})

    # đảm bảo mỗi buyer có >= 1 order
    used = {o["customer"]["customer_id"] for o in raw}
    missing = [c for c in buyers if c["customer_id"] not in used]
    heavy = Counter(o["customer"]["customer_id"] for o in raw)
    for cust in missing:
        idx = next(i for i, o in enumerate(raw) if heavy[o["customer"]["customer_id"]] > 2)
        heavy[raw[idx]["customer"]["customer_id"]] -= 1
        raw[idx]["customer"] = cust
        raw[idx]["order_date"] = rand_dt(max(ORDER_FROM, cust["created_at"]), ORDER_TO)

    raw.sort(key=lambda o: o["order_date"])
    # gán status: order gần cuối kỳ có khả năng còn pending/confirmed/shipped cao hơn
    open_status = ["pending"] * ORDER_STATUS_COUNTS["pending"] + ["confirmed"] * ORDER_STATUS_COUNTS["confirmed"] \
        + ["shipped"] * ORDER_STATUS_COUNTS["shipped"]
    closed_status = ["completed"] * ORDER_STATUS_COUNTS["completed"] + ["cancelled"] * ORDER_STATUS_COUNTS["cancelled"]
    rng.shuffle(closed_status)
    rng.shuffle(open_status)
    # open status (pending/confirmed/shipped) rơi vào 2,000 order cuối kỳ; còn lại completed/cancelled
    tail_window = list(range(N_ORDERS - 2_000, N_ORDERS))
    open_idx = set(rng.sample(tail_window, k=len(open_status)))
    orders, it_open, it_closed = [], iter(open_status), iter(closed_status)
    for i, o in enumerate(raw, start=1):
        status = next(it_open) if (i - 1) in open_idx else next(it_closed)
        od = o["order_date"]
        lag = {"pending": rng.randint(0, 120), "confirmed": rng.randint(30, 600),
               "shipped": rng.randint(600, 4_320), "completed": rng.randint(2_880, 10_080),
               "cancelled": rng.randint(30, 2_880)}[status]
        orders.append({
            "order_id": f"ORD{i:06d}",
            "customer_id": o["customer"]["customer_id"],
            "order_date": od,
            "status": status,
            "channel": o["channel"],
            "created_at": od,
            "updated_at": od + timedelta(minutes=lag),
        })
    return orders


def gen_order_items(orders: list[dict], products: list[dict]) -> list[dict]:
    # số item / order: tối thiểu 1, phân bổ phần dư ngẫu nhiên, tối đa 8
    counts = [1] * N_ORDERS
    extra = N_ORDER_ITEMS - N_ORDERS
    while extra:
        k = rng.randrange(N_ORDERS)
        if counts[k] < MAX_ITEMS_PER_ORDER and rng.random() < 0.6:
            counts[k] += 1
            extra -= 1

    # ~25 sản phẩm chưa từng bán (bài LEFT JOIN); sản phẩm discontinued ít bán
    never_sold = set(p["product_id"] for p in rng.sample(products, k=25))
    sellable = [p for p in products if p["product_id"] not in never_sold]
    pop = [(1.0 / (rank + 3)) * (0.3 if p["status"] == "discontinued" else 1.0)
           for rank, p in enumerate(rng.sample(sellable, k=len(sellable)))]
    shuffled = rng.sample(sellable, k=len(sellable))

    items, seq = [], 0
    for order, n in zip(orders, counts):
        chosen: list[dict] = []
        while len(chosen) < n:  # mỗi product xuất hiện tối đa 1 lần / order
            p = rng.choices(shuffled, weights=pop, k=1)[0]
            if p not in chosen:
                chosen.append(p)
        total = Decimal(0)
        for p in chosen:
            seq += 1
            qty = rng.choices([1, 2, 3, 4, 5], weights=[70, 20, 7, 2, 1], k=1)[0]
            gross = qty * p["unit_price"]
            discount = 0
            if rng.random() < 0.25:
                discount = min(gross, round(gross * rng.uniform(0.05, 0.20) / 1_000) * 1_000)
            total += Decimal(gross - discount)
            items.append({
                "order_item_id": f"ITM{seq:08d}",
                "order_id": order["order_id"],
                "product_id": p["product_id"],
                "quantity": qty,
                "unit_price": p["unit_price"],
                "discount_amount": discount,
                "created_at": order["created_at"],
                "updated_at": order["created_at"],
            })
        order["order_total"] = total
    assert len(items) == N_ORDER_ITEMS
    return items


# ---------------------------------------------------------------- payments
def gen_payments(orders: list[dict]) -> list[dict]:
    cancelled = [o for o in orders if o["status"] == "cancelled"]
    no_pay = set(o["order_id"] for o in rng.sample(cancelled, k=CANCELLED_WITHOUT_PAYMENT))
    paid_cancelled = [o for o in cancelled if o["order_id"] not in no_pay]
    refunded = set(o["order_id"] for o in rng.sample(paid_cancelled, k=CANCELLED_REFUNDED))

    payments, seq = [], 0
    for o in orders:
        if o["status"] == "pending" or o["order_id"] in no_pay:
            continue
        method = pick(PAYMENT_METHODS)
        od = o["order_date"]
        if o["status"] == "cancelled":
            p_status = "refunded" if o["order_id"] in refunded else "failed"
        elif o["status"] == "shipped" and method == "cash":
            p_status = "pending"  # COD chưa thu tiền
        elif o["status"] == "confirmed" and method == "bank_transfer" and rng.random() < 0.3:
            p_status = "pending"  # chờ chuyển khoản
        else:
            p_status = "success"
        if method == "cash" and o["status"] == "completed":
            pay_date = od + timedelta(minutes=rng.randint(2_880, 7_200))  # thu khi giao hàng
        else:
            pay_date = od + timedelta(minutes=rng.randint(1, 90))
        updated = pay_date if p_status != "refunded" else pay_date + timedelta(days=rng.randint(1, 5))
        seq += 1
        payments.append({
            "payment_id": f"PAY{seq:06d}",
            "order_id": o["order_id"],
            "payment_date": pay_date,
            "payment_method": method,
            "payment_status": p_status,
            "amount": o["order_total"],
            "created_at": pay_date,
            "updated_at": updated,
        })
    assert len(payments) == N_PAYMENTS, len(payments)
    return payments


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    categories = gen_categories()
    customers = gen_customers()
    products = gen_products(categories)
    orders = gen_orders(customers)
    items = gen_order_items(orders, products)
    payments = gen_payments(orders)

    print(f"Ghi seed vào {OUT_DIR}")
    write_csv("categories.csv",
              ["category_id", "category_name", "source_system", "created_at", "updated_at"],
              [[c["category_id"], c["category_name"], SOURCE_SYSTEM, ts(c["created_at"]), ts(c["updated_at"])]
               for c in categories])
    write_csv("customers.csv",
              ["customer_id", "full_name", "email", "phone", "city", "customer_segment", "status",
               "source_system", "created_at", "updated_at"],
              [[c["customer_id"], c["full_name"], c["email"], c["phone"], c["city"], c["customer_segment"],
                c["status"], SOURCE_SYSTEM, ts(c["created_at"]), ts(c["updated_at"])] for c in customers])
    write_csv("products.csv",
              ["product_id", "category_id", "product_name", "unit_price", "cost_price", "status",
               "source_system", "created_at", "updated_at"],
              [[p["product_id"], p["category_id"], p["product_name"], money(p["unit_price"]),
                money(p["cost_price"]), p["status"], SOURCE_SYSTEM, ts(p["created_at"]), ts(p["updated_at"])]
               for p in products])
    write_csv("orders.csv",
              ["order_id", "customer_id", "order_date", "status", "channel", "order_total",
               "source_system", "created_at", "updated_at"],
              [[o["order_id"], o["customer_id"], ts(o["order_date"]), o["status"], o["channel"],
                money(o["order_total"]), SOURCE_SYSTEM, ts(o["created_at"]), ts(o["updated_at"])]
               for o in orders])
    write_csv("order_items.csv",
              ["order_item_id", "order_id", "product_id", "quantity", "unit_price", "discount_amount",
               "source_system", "created_at", "updated_at"],
              [[i["order_item_id"], i["order_id"], i["product_id"], i["quantity"], money(i["unit_price"]),
                money(i["discount_amount"]), SOURCE_SYSTEM, ts(i["created_at"]), ts(i["updated_at"])]
               for i in items])
    write_csv("payments.csv",
              ["payment_id", "order_id", "payment_date", "payment_method", "payment_status", "amount",
               "source_system", "created_at", "updated_at"],
              [[p["payment_id"], p["order_id"], ts(p["payment_date"]), p["payment_method"], p["payment_status"],
                money(p["amount"]), SOURCE_SYSTEM, ts(p["created_at"]), ts(p["updated_at"])] for p in payments])


if __name__ == "__main__":
    main()
