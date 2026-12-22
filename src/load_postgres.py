"""Upsert DataFrame đã normalize vào CORE (Lab 6 bước 5-6).

Cách làm cho mỗi bảng:
1. COPY dữ liệu vào bảng tạm có cùng cấu trúc core.<bảng> (Postgres tự ép kiểu, sai kiểu thì báo lỗi ngay).
2. INSERT ... SELECT ... ON CONFLICT (pk) DO UPDATE, chỉ update khi:
   - bản ghi đến KHÔNG cũ hơn bản trong core (updated_at mới hơn hoặc bằng), và
   - có ít nhất một cột thực sự khác (IS DISTINCT FROM).
   Nhờ vậy chạy lại cùng payload: 0 insert, 0 update, số dòng không đổi (idempotent).
3. RETURNING (xmax = 0) để đếm dòng insert mới và dòng update.
"""
import pandas as pd
from sqlalchemy import text

from .database import engine
from .logger import get_logger

log = get_logger('load')

PK = {
    'customers': 'customer_id', 'products': 'product_id', 'orders': 'order_id',
    'order_items': 'order_item_id', 'payments': 'payment_id'
}
LOAD_ORDER = ('customers', 'products', 'orders', 'order_items', 'payments')   # bảng cha trước bảng con
SKIP_COLUMNS = {'ingested_at'}        # do database ghi (thời điểm nạp), không lấy từ nguồn


def _core_columns(conn, table) -> list:
    rows = conn.execute(text("""
        SELECT column_name FROM information_schema.columns
        WHERE table_schema = 'core' AND table_name = :t ORDER BY ordinal_position"""), {'t': table})
    return [r[0] for r in rows]


def _to_copy_value(value):
    """Giá trị pandas -> chuỗi cho COPY; missing -> NULL."""
    if value is None or value is pd.NA or (not isinstance(value, str) and pd.isna(value)):
        return None
    if isinstance(value, pd.Timestamp):
        return value.isoformat()
    if isinstance(value, float):
        return f'{value:.2f}'
    return str(value)


def dedupe_latest(name, df) -> pd.DataFrame:
    """Một PK xuất hiện nhiều lần trong batch thì giữ bản updated_at mới nhất
    (ON CONFLICT không cho update cùng một dòng hai lần trong một câu lệnh)."""
    pk = PK[name]
    ordered = df.sort_values('updated_at', kind='stable') if 'updated_at' in df.columns else df
    out = ordered.drop_duplicates(subset=[pk], keep='last')
    if len(out) < len(df):
        log.warning('%s: bỏ %d dòng trùng %s trong batch, giữ bản mới nhất', name, len(df) - len(out), pk)
    return out


def upsert_dataframe(name, df, conn=None) -> dict:
    """INSERT ... ON CONFLICT ... DO UPDATE. Trả inserted/updated/unchanged stats.

    conn: truyền connection đang mở để nhiều bảng nằm chung một transaction; None thì tự mở transaction.
    """
    if conn is None:
        with engine.begin() as own_conn:
            return upsert_dataframe(name, df, own_conn)

    pk = PK[name]
    table = name
    if df.empty:                       # incremental không có gì mới: không phải lỗi
        log.info('upsert core.%s: 0 dòng mới, bỏ qua', table)
        return {'dataset': name, 'rows_in': 0, 'rows_after_dedupe': 0, 'inserted': 0, 'updated': 0, 'unchanged': 0}
    if pk not in df.columns:
        raise ValueError(f'{name}: thiếu cột khóa {pk}')
    if df[pk].isna().any():
        raise ValueError(f'{name}: có {int(df[pk].isna().sum())} dòng thiếu {pk}')

    core_cols = _core_columns(conn, table)
    cols = [c for c in core_cols if c in df.columns and c not in SKIP_COLUMNS]
    extra = sorted(set(df.columns) - set(core_cols))
    if extra:
        log.warning('%s: bỏ qua cột không có trong core.%s: %s', name, table, extra)
    data = dedupe_latest(name, df)

    staging = f'stg_{table}'
    col_list = ', '.join(cols)
    update_cols = [c for c in cols if c != pk]
    set_clause = ', '.join(f'{c} = EXCLUDED.{c}' for c in update_cols)
    target_tuple = ', '.join(f't.{c}' for c in update_cols)
    excluded_tuple = ', '.join(f'EXCLUDED.{c}' for c in update_cols)
    newer_guard = 't.updated_at <= EXCLUDED.updated_at AND ' if 'updated_at' in cols else ''

    conn.exec_driver_sql(f'DROP TABLE IF EXISTS pg_temp.{staging}')
    conn.exec_driver_sql(f'CREATE TEMP TABLE {staging} (LIKE core.{table} INCLUDING DEFAULTS) ON COMMIT DROP')
    raw_conn = conn.connection.driver_connection          # psycopg connection, để dùng COPY
    with raw_conn.cursor() as cur:
        with cur.copy(f'COPY {staging} ({col_list}) FROM STDIN') as copy:
            for row in data[cols].itertuples(index=False, name=None):
                copy.write_row([_to_copy_value(v) for v in row])

    result = conn.exec_driver_sql(f"""
        INSERT INTO core.{table} AS t ({col_list}, ingested_at)
        SELECT {col_list}, now() FROM {staging}
        ON CONFLICT ({pk}) DO UPDATE
        SET {set_clause}, ingested_at = EXCLUDED.ingested_at
        WHERE {newer_guard}({target_tuple}) IS DISTINCT FROM ({excluded_tuple})
        RETURNING (xmax = 0) AS inserted""")
    flags = [r[0] for r in result]
    stats = {
        'dataset': name,
        'rows_in': int(len(df)),
        'rows_after_dedupe': int(len(data)),
        'inserted': int(sum(flags)),
        'updated': int(len(flags) - sum(flags)),
    }
    stats['unchanged'] = stats['rows_after_dedupe'] - stats['inserted'] - stats['updated']
    log.info('upsert core.%s: in=%d inserted=%d updated=%d unchanged=%d', table,
             stats['rows_in'], stats['inserted'], stats['updated'], stats['unchanged'])
    return stats
