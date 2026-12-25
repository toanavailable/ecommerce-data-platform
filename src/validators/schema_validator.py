"""Schema validation (Lab 7 bước 2): file có đủ cột bắt buộc theo Data Contract không.

Chính sách: thiếu cột bắt buộc là lỗi CONTRACT CRITICAL -> raise ValueError, pipeline dừng
trước khi load bất cứ gì (không thể kiểm tra/nạp từng dòng khi cả cột không tồn tại).
Tên cột được so sau khi chuẩn hóa nhẹ (' Customer ID ' -> 'customer_id'), giống normalize() Buổi 5;
ngoài ra KHÔNG tự đổi tên kiểu 'cust_id' -> 'customer_id' (không rename "tự phát").
Cột lạ (không có trong contract) chỉ được báo lại, không làm fail.
"""
from ..transform import normalize_column_name

REQUIRED = {
    'customers':['customer_id','full_name','email','status'],
    'products':['product_id','category_id','product_name','unit_price','status'],
    'orders':['order_id','customer_id','order_date','status','order_total'],
    'order_items':['order_item_id','order_id','product_id','quantity','unit_price','discount_amount'],
    'payments':['payment_id','order_id','payment_date','payment_status','amount'],
}

# Toàn bộ cột theo contract (core.<bảng> trừ ingested_at do database ghi).
CONTRACT_COLUMNS = {
    'customers': ['customer_id', 'full_name', 'email', 'phone', 'city', 'customer_segment', 'status',
                  'source_system', 'created_at', 'updated_at'],
    'products': ['product_id', 'category_id', 'product_name', 'unit_price', 'cost_price', 'status',
                 'source_system', 'created_at', 'updated_at'],
    'orders': ['order_id', 'customer_id', 'order_date', 'status', 'shipping_city', 'channel', 'order_total',
               'source_system', 'created_at', 'updated_at'],
    'order_items': ['order_item_id', 'order_id', 'product_id', 'quantity', 'unit_price', 'discount_amount',
                    'source_system', 'created_at', 'updated_at'],
    'payments': ['payment_id', 'order_id', 'payment_date', 'payment_method', 'payment_status', 'amount',
                 'source_system', 'created_at', 'updated_at'],
}


def unexpected_columns(name, df) -> list:
    """Cột có trong file nhưng không có trong contract (chỉ để cảnh báo)."""
    known = set(CONTRACT_COLUMNS.get(name, [])) | set(REQUIRED.get(name, []))
    return sorted({normalize_column_name(c) for c in df.columns} - known)


def validate_schema(name, df):
    """Thiếu cột bắt buộc -> ValueError ghi rõ dataset và cột thiếu. Đủ cột -> True."""
    if name not in REQUIRED:
        raise ValueError(f'{name}: dataset không có trong Data Contract (biết: {", ".join(REQUIRED)})')
    columns = [normalize_column_name(c) for c in df.columns]
    dup_cols = sorted({c for c in columns if columns.count(c) > 1})
    if dup_cols:
        raise ValueError(f'{name}: trùng tên cột {dup_cols}')
    missing = [c for c in REQUIRED[name] if c not in columns]
    if missing:
        raise ValueError(f'{name}: thiếu cột bắt buộc {missing} (có: {columns})')
    return True
