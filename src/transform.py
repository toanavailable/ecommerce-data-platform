"""Normalize kỹ thuật (Lab 5 bước 3): tên cột, text, email/enum, numeric, datetime.

normalize() là function thuần: nhận DataFrame, trả DataFrame MỚI, không sửa input và không đụng file.
Giá trị không parse được thành NaN/NaT (errors='coerce') và được đếm bằng parse_failures(),
không bị đoán hay sửa ngầm. Kiểm tra nghiệp vụ (email hợp lệ, enum đúng danh sách...) để Buổi 7.
"""
import re

import pandas as pd

from .config import SETTINGS

NULL_TOKENS = {'', 'null', 'none', 'nan', 'n/a', 'na'}

ID_COLUMNS = ('customer_id', 'product_id', 'category_id', 'order_id', 'order_item_id', 'payment_id')
ENUM_COLUMNS = ('status', 'payment_status', 'payment_method', 'channel', 'source_system')
TITLE_COLUMNS = ('customer_segment',)     # core lưu dạng 'Gold', 'Platinum'...
MONEY_COLUMNS = ('unit_price', 'cost_price', 'order_total', 'amount', 'discount_amount')
INTEGER_COLUMNS = ('quantity',)
DATETIME_COLUMNS = ('order_date', 'payment_date', 'created_at', 'updated_at')

_HAS_OFFSET = re.compile(r'(?:Z|[+-]\d{2}:?\d{2})$', re.IGNORECASE)


def normalize_column_name(name) -> str:
    """' Order Date ' -> 'order_date'"""
    return re.sub(r'[\s\-]+', '_', str(name).strip().lower())


def _clean_text(series: pd.Series) -> pd.Series:
    """Trim + gộp khoảng trắng thừa; chuỗi rỗng / 'null' / 'N/A' -> NA."""
    text = series.astype('string').str.strip().str.replace(r'\s+', ' ', regex=True)
    return text.mask(text.str.lower().isin(NULL_TOKENS))


def _to_enum(series: pd.Series) -> pd.Series:
    """' Bank Transfer ' -> 'bank_transfer'"""
    return series.str.lower().str.replace(r'[\s\-]+', '_', regex=True)


def _to_money(series: pd.Series) -> pd.Series:
    return pd.to_numeric(series, errors='coerce').round(2).astype('Float64')


def _to_integer(series: pd.Series) -> pd.Series:
    number = pd.to_numeric(series, errors='coerce')
    number = number.where(number.isna() | (number % 1 == 0))    # 1.5 sản phẩm -> lỗi parse, không làm tròn
    return number.astype('Int64')


def _to_utc(series: pd.Series) -> pd.Series:
    """Có offset (+07:00, Z) -> đổi về UTC; không có offset -> hiểu theo SETTINGS.source_timezone rồi đổi về UTC."""
    result = pd.Series(pd.NaT, index=series.index, dtype='datetime64[ns, UTC]')
    present = series.notna()
    has_offset = present & series.str.contains(_HAS_OFFSET, na=False)
    naive = present & ~has_offset
    if has_offset.any():
        result[has_offset] = pd.to_datetime(series[has_offset], errors='coerce', utc=True, format='ISO8601')
    if naive.any():
        local = pd.to_datetime(series[naive], errors='coerce', format='ISO8601')
        result[naive] = local.dt.tz_localize(SETTINGS.source_timezone, ambiguous='NaT',
                                             nonexistent='NaT').dt.tz_convert('UTC')
    return result


def normalize(df: pd.DataFrame) -> pd.DataFrame:
    """Normalize column names, strings, email/enums, numerics, datetime. Trả về bản sao."""
    out = df.copy()
    out.columns = [normalize_column_name(c) for c in out.columns]

    for col in out.columns:
        if out[col].dtype == object or pd.api.types.is_string_dtype(out[col]):
            out[col] = _clean_text(out[col])

    for col in out.columns:
        if col in ID_COLUMNS:
            out[col] = out[col].str.upper()
        elif col == 'email':
            out[col] = out[col].str.lower()
        elif col == 'phone':
            out[col] = out[col].str.replace(r'[\s.\-()]', '', regex=True)
        elif col in ENUM_COLUMNS:
            out[col] = _to_enum(out[col])
        elif col in TITLE_COLUMNS:
            out[col] = out[col].str.title()
        elif col in MONEY_COLUMNS:
            out[col] = _to_money(out[col])
        elif col in INTEGER_COLUMNS:
            out[col] = _to_integer(out[col])
        elif col in DATETIME_COLUMNS:
            out[col] = _to_utc(out[col])
    return out


def parse_failures(raw: pd.DataFrame, clean: pd.DataFrame) -> dict:
    """Số ô có giá trị ở RAW nhưng thành NaN/NaT sau normalize, chỉ tính cột numeric/datetime."""
    raw = raw.rename(columns=normalize_column_name)
    typed = MONEY_COLUMNS + INTEGER_COLUMNS + DATETIME_COLUMNS
    failures = {}
    for col in clean.columns:
        if col in typed and col in raw.columns:
            raw_present = _clean_text(raw[col]).notna()
            failed = int((raw_present & clean[col].isna()).sum())
            if failed:
                failures[col] = failed
    return failures
