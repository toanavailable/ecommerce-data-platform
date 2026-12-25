"""Row-level rules (Lab 7 bước 3 + 5): kiểm tra từng dòng theo Data Contract và duplicate PK trong batch.

Quyết định cho từng loại lỗi (slide "Fix / Reject / Quarantine / Fail"):
- FIX (normalize Buổi 5): lỗi format xác định được, ví dụ khoảng trắng thừa, 'ACTIVE' -> 'active',
  'Bank Transfer' -> 'bank_transfer', email viết hoa, ngày không có offset (hiểu theo giờ VN).
- REJECT dòng: vi phạm rule mà không có cách sửa chắc chắn ('done', 'paid', email 'not-an-email',
  giá âm, quantity 0, ngày 'bad-date'...). Không đoán 'paid' = 'success': đoán sai còn tệ hơn reject.
- QUARANTINE duplicate PK: hai dòng cùng PK nhưng nội dung khác -> không biết dòng nào đúng,
  reject CẢ HAI (DUPLICATE_ID). Hai dòng giống hệt nhau thì không mơ hồ: giữ dòng đầu,
  các dòng thừa reject DUPLICATE_ROW để vẫn giữ Input = Valid + Rejected.

Trả về (valid_df, reject_df):
- valid_df: các dòng hợp lệ ĐÃ normalize (sẵn sàng cho integrity check và upsert).
- reject_df: các dòng lỗi với GIÁ TRỊ GỐC + error_code (mã nối bằng ';') + error_message.
Index của input được giữ nguyên ở cả hai để truy về dòng nguồn.
"""
import pandas as pd

from ..transform import (DATETIME_COLUMNS, INTEGER_COLUMNS, MONEY_COLUMNS, _clean_text, normalize,
                         normalize_column_name)
from .common import ErrorCollector, text_of
from .schema_validator import REQUIRED

PRIMARY_KEYS = {
    'customers': 'customer_id', 'products': 'product_id', 'orders': 'order_id',
    'order_items': 'order_item_id', 'payments': 'payment_id',
}

# Cột NOT NULL không có DEFAULT trong core (ngoài REQUIRED): nếu file có cột này thì từng dòng phải có giá trị.
NOT_NULL_EXTRA = {
    'customers': ['customer_segment'],
    'products': ['cost_price'],
    'orders': ['channel'],
    'order_items': [],
    'payments': ['payment_method'],
}

ID_PATTERNS = {
    'customer_id': r'^CUS\d{6}$', 'product_id': r'^PRD\d{6}$', 'order_id': r'^ORD\d{6}$',
    'order_item_id': r'^ITM\d{8}$', 'payment_id': r'^PAY\d{6}$', 'category_id': r'^CAT\d{3}$',
}
EMAIL_PATTERN = r'^[^@\s]+@[^@\s]+\.[^@\s]+$'          # giống CHECK ck_customers_email_format

# (dataset, cột) -> (danh sách hợp lệ, error_code); khớp CHECK trong sql/student/01_create_oltp.sql
ENUMS = {
    ('customers', 'status'): ({'active', 'inactive'}, 'INVALID_STATUS'),
    ('products', 'status'): ({'active', 'inactive', 'discontinued'}, 'INVALID_STATUS'),
    ('orders', 'status'): ({'pending', 'confirmed', 'shipped', 'completed', 'cancelled'}, 'INVALID_STATUS'),
    ('orders', 'channel'): ({'web', 'mobile_app', 'social'}, 'INVALID_CHANNEL'),
    ('payments', 'payment_status'): ({'pending', 'success', 'failed', 'refunded'}, 'INVALID_STATUS'),
    ('payments', 'payment_method'): ({'cash', 'bank_transfer', 'card', 'e_wallet'}, 'INVALID_PAYMENT_METHOD'),
}

NON_NEGATIVE = {                     # cột tiền -> mã lỗi khi < 0
    'unit_price': 'NEGATIVE_PRICE', 'cost_price': 'NEGATIVE_PRICE',
    'order_total': 'NEGATIVE_AMOUNT', 'amount': 'NEGATIVE_AMOUNT',
    'discount_amount': 'NEGATIVE_DISCOUNT',
}

MAX_LENGTH = {                       # VARCHAR(n) trong core
    'full_name': 150, 'email': 200, 'phone': 20, 'city': 100, 'customer_segment': 30,
    'product_name': 200, 'shipping_city': 100, 'source_system': 50,
}


def _num(value):
    return f'{value:,.2f}' if pd.notna(value) else 'NA'


def split_valid_invalid(name, df, check_id_format=False):
    """Áp row-level rules cho một dataset. Return (valid_df đã normalize, reject_df có error_code).

    check_id_format=True: thêm rule định dạng PK theo CHECK của core (CUS + 6 số...). Pipeline thật bật
    rule này để một ID sai định dạng không làm rollback cả batch; tắt mặc định để hàm dùng được với
    dữ liệu ví dụ ngắn gọn ('CUS1', 'P1') như trong test.
    """
    if name not in REQUIRED:
        raise ValueError(f'{name}: dataset không có trong Data Contract')
    raw = df.rename(columns=normalize_column_name)
    clean = normalize(df)
    raw_text = {c: text_of(raw[c]) for c in raw.columns}            # để in giá trị gốc trong message
    present = {c: _clean_text(raw[c].astype('string')).notna() for c in raw.columns}   # rỗng/'null'/'N/A' = thiếu
    text = {c: clean[c].astype('string') for c in clean.columns}
    errors = ErrorCollector(df.index)

    # 1. Completeness: field bắt buộc thiếu (rỗng, 'null', 'N/A' cũng tính là thiếu).
    for col in REQUIRED[name] + NOT_NULL_EXTRA[name]:
        if col in clean.columns:
            errors.add(~present[col], 'MISSING_REQUIRED', f'thiếu {col}')

    # 2. Type: có giá trị ở nguồn nhưng không parse được.
    for col in clean.columns:
        typed = col in MONEY_COLUMNS + INTEGER_COLUMNS + DATETIME_COLUMNS
        if not typed:
            continue
        bad = present[col] & clean[col].isna()
        if col in DATETIME_COLUMNS:
            errors.add(bad, 'BAD_DATE', lambda i, c=col: f'{c}={raw_text[c][i]!r} không parse được ngày giờ')
        elif col in INTEGER_COLUMNS:
            errors.add(bad, 'INVALID_QUANTITY', lambda i, c=col: f'{c}={raw_text[c][i]!r} không phải số nguyên')
        else:
            errors.add(bad, 'BAD_NUMBER', lambda i, c=col: f'{c}={raw_text[c][i]!r} không phải số')

    # 3. Validity: định dạng ID, email, enum, khoảng giá trị.
    pk = PRIMARY_KEYS[name]
    if check_id_format and pk in clean.columns:
        bad_id = clean[pk].notna() & ~text[pk].str.match(ID_PATTERNS[pk]).fillna(False)
        errors.add(bad_id, 'INVALID_ID_FORMAT', lambda i: f'{pk}={raw_text[pk][i]!r} sai định dạng')

    if 'email' in clean.columns:
        bad_email = clean['email'].notna() & ~text['email'].str.match(EMAIL_PATTERN).fillna(False)
        errors.add(bad_email, 'INVALID_EMAIL', lambda i: f'email={raw_text["email"][i]!r} sai định dạng')

    for (dataset, col), (allowed, code) in ENUMS.items():
        if dataset == name and col in clean.columns:
            bad = clean[col].notna() & ~clean[col].isin(allowed)
            errors.add(bad, code, lambda i, c=col, a=allowed:
                       f'{c}={raw_text[c][i]!r} không thuộc {sorted(a)}')

    for col, code in NON_NEGATIVE.items():
        if col in clean.columns:
            errors.add(clean[col] < 0, code, lambda i, c=col: f'{c}={_num(clean[c][i])} < 0')

    if 'quantity' in clean.columns:
        errors.add(clean['quantity'] <= 0, 'INVALID_QUANTITY',
                   lambda i: f'quantity={clean["quantity"][i]} phải > 0')

    if {'discount_amount', 'quantity', 'unit_price'} <= set(clean.columns):
        gross = clean['quantity'].astype('Float64') * clean['unit_price']
        errors.add(clean['discount_amount'] > gross, 'INVALID_DISCOUNT',
                   lambda i: f'discount={_num(clean["discount_amount"][i])} > gross={_num(gross[i])}')

    for col, limit in MAX_LENGTH.items():
        if col in clean.columns:
            errors.add(text[col].str.len() > limit, 'TEXT_TOO_LONG', f'{col} dài quá {limit} ký tự')

    # 4. Consistency trong một dòng.
    if {'created_at', 'updated_at'} <= set(clean.columns):
        errors.add(clean['updated_at'] < clean['created_at'], 'UPDATED_BEFORE_CREATED',
                   'updated_at < created_at')

    # 5. Uniqueness: duplicate PK trong cùng batch.
    if pk in clean.columns:
        keyed = clean[clean[pk].notna()]
        dup = keyed[keyed[pk].duplicated(keep=False)]
        for key, group in dup.groupby(pk, sort=False):
            identical = len(group.astype('string').fillna('<NA>').drop_duplicates()) == 1
            if identical:
                errors.add(clean.index.isin(group.index[1:]), 'DUPLICATE_ROW',
                           f'{pk}={key} lặp lại giống hệt dòng trước, giữ 1 bản')
            else:
                errors.add(clean.index.isin(group.index), 'DUPLICATE_ID',
                           f'{pk}={key} xuất hiện {len(group)} lần với nội dung khác nhau, không tự chọn')

    return errors.split(valid_source=clean, reject_source=raw)
