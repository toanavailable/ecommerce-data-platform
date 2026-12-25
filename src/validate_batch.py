"""Lab 7 – chạy Data Quality cho một batch file: validate -> tách valid/reject -> upsert valid -> DQ report.

    python -m src.validate_batch                                         # batch dirty mặc định
    python -m src.validate_batch --input data/dirty/day_2026-07-02 --no-load   # chỉ validate, không ghi core

Luồng (cha trước con: customers -> products -> orders -> order_items -> payments):
1. Đọc RAW (chỉ đọc; sha256 trước/sau phải giống nhau).
2. Schema: thiếu cột bắt buộc ở BẤT KỲ dataset nào -> dừng cả run, không load gì (contract critical).
3. Row rules + duplicate PK (business_validator), có kiểm tra định dạng ID theo CHECK của core.
4. Cross-table (integrity_validator): FK phải có trong CORE hoặc trong phần VALID của batch;
   payment_date >= order_date; email không trùng với customer khác.
   Dòng con trỏ tới dòng cha bị reject (và cha không có sẵn trong core) cũng bị reject: MISSING_REFERENCE.
5. Reject: data/reject/<run_id>/<dataset>_rejected.csv = giá trị GỐC + error_code + error_message.
6. Upsert phần valid vào core trong MỘT transaction (load_postgres của Lab 6).
7. DQ report: reports/dq/dq_report_<run_id>.csv, kiểm tra Input = Valid + Rejected từng dataset.
Exit code: 0 = run xong (có reject là bình thường), 1 = lỗi run (schema, database...).
"""
from pathlib import Path
import argparse
import hashlib
import sys
import time
import uuid

import pandas as pd
from sqlalchemy import text

from .config import SETTINGS
from .database import engine
from .extract_files import SUPPORTED, read_folder
from .load_postgres import LOAD_ORDER, upsert_dataframe
from .logger import get_logger
from .quality_report import build_report
from .validators.business_validator import PRIMARY_KEYS, split_valid_invalid
from .validators.integrity_validator import split_cross_table_invalid
from .validators.schema_validator import unexpected_columns, validate_schema

log = get_logger('dq')
DEFAULT_INPUT = SETTINGS.root / 'data' / 'dirty' / 'day_2026-07-02'
REPORT_DIR = SETTINGS.report_dir / 'dq'


def _hash_files(folder: Path) -> dict:
    return {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(folder.iterdir()) if p.suffix.lower() in SUPPORTED}


def core_references(conn) -> dict:
    """ID đang có trong CORE (để kiểm tra FK) + order_date và chủ sở hữu email."""
    def ids(sql):
        return set(conn.execute(text(sql)).scalars())
    orders = pd.DataFrame(conn.execute(text('SELECT order_id, order_date FROM core.orders')).all(),
                          columns=['order_id', 'order_date'])
    emails = dict(conn.execute(text('SELECT lower(email), customer_id FROM core.customers')).all())
    return {
        'categories': ids('SELECT category_id FROM core.categories'),
        'customers': ids('SELECT customer_id FROM core.customers'),
        'products': ids('SELECT product_id FROM core.products'),
        'orders': set(orders['order_id']),
        'order_dates': pd.Series(pd.to_datetime(orders['order_date'], utc=True).to_numpy(),
                                 index=orders['order_id'], dtype='datetime64[ns, UTC]'),
        'emails': emails,
    }


def _error_counts(reject: pd.DataFrame) -> dict:
    if reject.empty:
        return {}
    return reject['error_code'].str.split(';').explode().value_counts().to_dict()


def validate_dataset(name, raw, refs, batch_valid):
    """Return (valid đã normalize, reject giá trị gốc + error_code/message)."""
    valid, reject_rows = split_valid_invalid(name, raw, check_id_format=True)

    pk_parent = {k: set(refs[k]) | set(batch_valid.get(k, pd.DataFrame({PRIMARY_KEYS[k]: []}))[PRIMARY_KEYS[k]])
                 for k in ('customers', 'products', 'orders')}
    reference_ids = {'categories': refs['categories'], **pk_parent, 'emails': refs['emails']}
    order_dates = refs['order_dates']
    if 'orders' in batch_valid and len(batch_valid['orders']):
        batch_dates = batch_valid['orders'].set_index('order_id')['order_date']
        order_dates = pd.concat([order_dates[~order_dates.index.isin(batch_dates.index)], batch_dates])
    valid, reject_fk = split_cross_table_invalid(name, valid, reference_ids, order_dates)

    raw_cols = raw.rename(columns=lambda c: str(c).strip().lower().replace(' ', '_'))
    reject_fk = raw_cols.loc[reject_fk.index].assign(error_code=reject_fk['error_code'],
                                                     error_message=reject_fk['error_message'])
    reject = pd.concat([reject_rows, reject_fk]).sort_index()
    reject.insert(0, 'record_no', reject.index + 1)          # thứ tự bản ghi trong file nguồn (1-based)
    return valid, reject


def run(input_dir=DEFAULT_INPUT, load=True) -> pd.DataFrame:
    input_dir = Path(input_dir).resolve()
    SETTINGS.ensure_dirs()
    run_id = time.strftime('%Y%m%dT%H%M%S') + '-' + uuid.uuid4().hex[:6]
    started = time.perf_counter()
    shown = input_dir.relative_to(SETTINGS.root).as_posix() if input_dir.is_relative_to(SETTINGS.root) else input_dir
    log.info('run %s start: input=%s load=%s', run_id, shown, load)
    if not input_dir.is_dir():
        raise FileNotFoundError(f'không tìm thấy thư mục batch: {shown}')

    hashes_before = _hash_files(input_dir)
    datasets = read_folder(input_dir)
    order = [n for n in LOAD_ORDER if n in datasets]

    # Schema trước tiên, cho cả batch: lỗi contract thì không load dataset nào.
    problems = []
    for name in order:
        try:
            validate_schema(name, datasets[name])
        except ValueError as exc:
            problems.append(str(exc))
        extra = unexpected_columns(name, datasets[name])
        if extra:
            log.warning('%s: cột ngoài contract (bỏ qua khi load): %s', name, extra)
    if problems:
        raise ValueError('schema không đạt, dừng run trước khi load: ' + ' | '.join(problems))

    reject_dir = SETTINGS.reject_dir / run_id
    reject_dir.mkdir(parents=True, exist_ok=True)
    with engine.connect() as conn:
        refs = core_references(conn)

    valid, stats = {}, []
    for name in order:
        raw = datasets[name]
        valid[name], reject = validate_dataset(name, raw, refs, valid)
        reject.to_csv(reject_dir / f'{name}_rejected.csv', index=False)
        counts = _error_counts(reject)
        stats.append({'dataset': name, 'input': len(raw), 'valid': len(valid[name]), 'rejected': len(reject),
                      'error_counts': counts})
        log.info('%s: input=%d valid=%d rejected=%d errors=%s', name, len(raw), len(valid[name]),
                 len(reject), counts or '-')

    if load:
        with engine.begin() as conn:                         # một transaction cho cả batch
            for s in stats:
                result = upsert_dataframe(s['dataset'], valid[s['dataset']], conn)
                s.update({k: result[k] for k in ('inserted', 'updated', 'unchanged')})
    else:
        log.info('run %s: --no-load, không ghi core', run_id)

    report = build_report(stats, run_id=run_id, out_dir=REPORT_DIR)

    if _hash_files(input_dir) != hashes_before:
        raise RuntimeError('file RAW bị thay đổi trong lúc chạy')
    log.info('run %s done in %.2fs: reject -> %s, report -> %s', run_id, time.perf_counter() - started,
             reject_dir.relative_to(SETTINGS.root).as_posix(),
             Path(report.attrs['path']).resolve().relative_to(SETTINGS.root).as_posix())
    return report


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description='Lab 7: validate batch, quarantine reject, upsert valid, DQ report')
    parser.add_argument('--input', default=str(DEFAULT_INPUT), help='thư mục batch')
    parser.add_argument('--no-load', action='store_true', help='chỉ validate + report, không ghi core')
    args = parser.parse_args(argv)
    try:
        report = run(args.input, load=not args.no_load)
    except Exception as exc:                                 # noqa: BLE001 - log rồi trả exit code
        log.error('run thất bại: %s: %s', type(exc).__name__, exc)
        return 1
    with pd.option_context('display.width', 200, 'display.max_columns', 20):
        print(report.drop(columns=['run_id']).to_string(index=False))
    return 0


if __name__ == '__main__':
    sys.exit(main())
