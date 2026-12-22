"""Extract + profiling file CSV/JSON (Lab 5 bước 1-2).

Đọc mọi cột dưới dạng chuỗi, giữ nguyên giá trị nguồn (ví dụ phone '0955...' không mất số 0 đầu).
Việc ép kiểu số / ngày giờ để cho transform.normalize(), nơi lỗi parse được đếm rõ ràng.
"""
from pathlib import Path
import json

import pandas as pd

from .logger import get_logger

log = get_logger('extract')

# Thứ tự phụ thuộc: bảng cha trước bảng con (dùng lại khi load ở Buổi 6)
DATASETS = ('customers', 'products', 'orders', 'order_items', 'payments')
PRIMARY_KEYS = {
    'customers': 'customer_id', 'products': 'product_id', 'orders': 'order_id',
    'order_items': 'order_item_id', 'payments': 'payment_id',
}
SUPPORTED = ('.csv', '.json')


def dataset_name(path: Path) -> str:
    """customers_daily.csv -> customers"""
    stem = Path(path).stem
    return stem[:-len('_daily')] if stem.endswith('_daily') else stem


def _to_text(value):
    """Giá trị JSON -> chuỗi; null -> NaN; list/dict còn sót -> chuỗi JSON."""
    if value is None or (isinstance(value, float) and value != value):
        return float('nan')
    if isinstance(value, (list, dict)):
        return json.dumps(value, ensure_ascii=False)
    return str(value)


def records_to_frame(records: list) -> pd.DataFrame:
    """List record JSON (file hoặc API) -> DataFrame chuỗi, cùng dạng với CSV để normalize() xử lý giống nhau."""
    df = pd.json_normalize(records) if records else pd.DataFrame()   # JSON lồng nhau -> cột a.b
    return df.astype(object).map(_to_text)


def _read_json_records(path: Path) -> list:
    try:
        data = json.loads(path.read_text(encoding='utf-8-sig'))
    except json.JSONDecodeError as exc:
        raise ValueError(f'{path.name}: JSON không hợp lệ ({exc})') from exc
    if isinstance(data, dict):          # API hay bọc dạng {"data": [...]}
        data = data.get('data', data.get('items'))
    if not isinstance(data, list):
        raise ValueError(f'{path.name}: cần một list record JSON')
    return data


def read_dataset(path: Path) -> pd.DataFrame:
    """Đọc CSV hoặc JSON và trả về DataFrame (mọi giá trị là chuỗi, ô trống = NaN). Không ghi gì vào file nguồn."""
    path = Path(path)
    if not path.is_file():
        raise FileNotFoundError(f'không tìm thấy file: {path}')
    suffix = path.suffix.lower()
    if suffix == '.csv':
        try:
            # keep_default_na=False: chỉ ô trống mới là missing, chuỗi 'NA'/'null' giữ nguyên để profile thấy
            df = pd.read_csv(path, dtype=str, encoding='utf-8-sig', keep_default_na=False, na_values=[''])
        except pd.errors.EmptyDataError as exc:
            raise ValueError(f'{path.name}: file rỗng') from exc
    elif suffix == '.json':
        df = records_to_frame(_read_json_records(path))
    else:
        raise ValueError(f'{path.name}: chỉ hỗ trợ {SUPPORTED}')
    log.info('read %s: rows=%d columns=%d', path.name, len(df), df.shape[1])
    return df


def read_folder(input_dir: Path) -> dict:
    """Đọc đủ 5 dataset trong một batch, theo thứ tự DATASETS. Thiếu dataset nào thì dừng."""
    input_dir = Path(input_dir)
    if not input_dir.is_dir():
        raise FileNotFoundError(f'không tìm thấy thư mục batch: {input_dir}')
    files = {dataset_name(p): p for p in sorted(input_dir.iterdir()) if p.suffix.lower() in SUPPORTED}
    missing = [name for name in DATASETS if name not in files]
    if missing:
        raise FileNotFoundError(f'{input_dir.name}: thiếu dataset {missing}')
    for extra in sorted(set(files) - set(DATASETS)):
        log.warning('bỏ qua file không thuộc 5 dataset: %s', files[extra].name)
    return {name: read_dataset(files[name]) for name in DATASETS}


def profile(df: pd.DataFrame, key: str | None = None) -> dict:
    """Rows, columns, missing theo cột, duplicate rows (và duplicate key nếu truyền tên cột khóa)."""
    missing = {col: int(n) for col, n in df.isna().sum().items()}
    result = {
        'rows': int(len(df)),
        'columns': list(df.columns),
        'column_count': int(df.shape[1]),
        'missing': missing,
        'missing_total': int(sum(missing.values())),
        'duplicate_rows': int(df.duplicated().sum()),
    }
    result['duplicates'] = result['duplicate_rows']   # cùng tên key với đáp án / code tham chiếu Buổi 6-8
    if key is not None:
        result['duplicate_keys'] = int(df[key].dropna().duplicated().sum()) if key in df.columns else None
    return result
