"""Cross-table integrity (Lab 7 bước 4): khóa ngoại tồn tại + payment chronology + email unique.

Chạy SAU business rules, trên các dòng đã hợp lệ và đã normalize.
reference_ids: tập ID "đã tồn tại" mà dòng con được phép trỏ tới = ID trong CORE ∪ ID hợp lệ của batch.
  Pipeline tự tính; khi gọi tay có thể truyền:
    dict theo dataset cha  {'customers': {...}, 'orders': {...}, 'products': {...}, 'categories': {...}}
    hoặc theo tên cột FK   {'customer_id': {...}, 'order_id': {...}, ...}
    hoặc một set/list duy nhất nếu dataset chỉ có 1 khóa ngoại (products, orders, payments).
  Dataset cha không có trong reference_ids -> bỏ qua rule đó (không có dữ liệu để kiểm tra).
  Riêng customers: reference_ids['emails'] = {email: customer_id} của CORE để chặn trùng email
  (core có UNIQUE(email); nếu không chặn ở đây thì một dòng làm rollback cả batch).
order_dates: order_id -> order_date (dict, Series, hoặc DataFrame có cột order_id/order_date).

DB FK vẫn là lớp bảo vệ cuối; kiểm tra ở pipeline để có error_code dễ hiểu và không crash cả batch.
"""
import pandas as pd

from ..transform import _to_utc
from .common import ErrorCollector

FOREIGN_KEYS = {
    'customers': [],
    'products': [('category_id', 'categories')],
    'orders': [('customer_id', 'customers')],
    'order_items': [('order_id', 'orders'), ('product_id', 'products')],
    'payments': [('order_id', 'orders')],
}


def _reference_set(reference_ids, column, parent, n_fk):
    if reference_ids is None:
        return None
    if isinstance(reference_ids, dict):
        refs = reference_ids.get(parent, reference_ids.get(column))
    elif n_fk == 1:
        refs = reference_ids
    else:
        raise TypeError('dataset có nhiều khóa ngoại: truyền reference_ids dạng dict theo dataset cha')
    if refs is None:
        return None
    return {str(v).strip().upper() for v in refs if pd.notna(v)}


def _to_utc_series(values) -> pd.Series:
    s = pd.Series(values)
    if pd.api.types.is_datetime64_any_dtype(s):
        return s.dt.tz_localize('UTC') if s.dt.tz is None else s.dt.tz_convert('UTC')
    return _to_utc(s.astype('string').str.strip())


def _order_date_lookup(order_dates) -> pd.Series:
    if isinstance(order_dates, pd.DataFrame):
        order_dates = order_dates.set_index('order_id')['order_date']
    s = pd.Series(order_dates, dtype=object) if isinstance(order_dates, dict) else pd.Series(order_dates)
    s.index = s.index.astype(str).str.strip().str.upper()
    return _to_utc_series(s)


def split_cross_table_invalid(name, df, reference_ids=None, order_dates=None):
    """Return (valid_df, reject_df có error_code/error_message). Index giữ nguyên."""
    if name not in FOREIGN_KEYS:
        raise ValueError(f'{name}: dataset không có trong Data Contract')
    errors = ErrorCollector(df.index)
    fks = FOREIGN_KEYS[name]

    for column, parent in fks:
        refs = _reference_set(reference_ids, column, parent, len(fks))
        if refs is None or column not in df.columns:
            continue
        keys = df[column].astype('string').str.strip().str.upper()
        missing = keys.notna() & ~keys.isin(refs)
        errors.add(missing, 'MISSING_REFERENCE',
                   lambda i, c=column, p=parent: f'{c}={df[c][i]} không có trong {p}')

    if name == 'payments' and order_dates is not None and {'order_id', 'payment_date'} <= set(df.columns):
        lookup = _order_date_lookup(order_dates)
        order_date = df['order_id'].astype('string').str.strip().str.upper().map(lookup)
        payment_date = _to_utc_series(df['payment_date'])
        before = order_date.notna() & payment_date.notna() & (payment_date < order_date)
        errors.add(before, 'PAYMENT_BEFORE_ORDER',
                   lambda i: f'payment_date={payment_date[i].isoformat()} < order_date={order_date[i].isoformat()}')

    if name == 'customers' and 'email' in df.columns:
        email = df['email'].astype('string').str.strip().str.lower()
        ids = df['customer_id'].astype('string').str.strip().str.upper()
        in_batch = pd.DataFrame({'email': email, 'customer_id': ids}).dropna()
        shared = in_batch.groupby('email')['customer_id'].nunique()
        shared = set(shared[shared > 1].index)
        errors.add(email.isin(shared), 'DUPLICATE_EMAIL',
                   lambda i: f'email={email[i]} dùng cho nhiều customer_id trong batch')
        owners = reference_ids.get('emails') if isinstance(reference_ids, dict) else None
        if owners:
            owners = {str(k).strip().lower(): str(v).strip().upper() for k, v in owners.items()}
            owner = email.map(owners)
            taken = owner.notna() & (owner != ids)
            errors.add(taken, 'DUPLICATE_EMAIL',
                       lambda i: f'email={email[i]} đã thuộc {owner[i]} trong core')

    return errors.split(valid_source=df, reject_source=df)
