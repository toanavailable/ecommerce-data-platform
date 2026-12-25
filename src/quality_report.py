"""DQ report (Lab 7 bước 7): số dòng theo dataset cho một run + kiểm tra Input = Valid + Rejected.

stats: list dict (hoặc dict {dataset: dict}), mỗi dataset tối thiểu có input, valid, rejected.
  Tùy chọn: inserted, updated, unchanged, inserted_or_updated, error_counts ({error_code: số dòng}).
Lưu: <out_dir>/dq_report_<run_id>.csv (mỗi run một file) và nối vào <out_dir>/dq_history.csv.
Vi phạm invariant -> ValueError (không ghi report sai).
"""
from pathlib import Path
import time
import uuid

import pandas as pd

COLUMNS = ['run_id', 'dataset', 'input', 'valid', 'rejected', 'valid_rate', 'inserted', 'updated',
           'unchanged', 'inserted_or_updated', 'top_error', 'error_counts', 'invariant_ok']


def _rows(stats):
    if isinstance(stats, dict):
        return [{'dataset': k, **v} for k, v in stats.items()]
    return [dict(s) for s in stats]


def build_report(stats, run_id=None, out_dir='reports'):
    """Return DataFrame report; ghi CSV theo run. Raise ValueError nếu Input != Valid + Rejected."""
    run_id = run_id or time.strftime('%Y%m%dT%H%M%S') + '-' + uuid.uuid4().hex[:6]
    rows = []
    for s in _rows(stats):
        n_in, n_valid, n_rej = int(s['input']), int(s['valid']), int(s['rejected'])
        if n_in != n_valid + n_rej:
            raise ValueError(f"{s.get('dataset')}: Input {n_in} != Valid {n_valid} + Rejected {n_rej}")
        counts = dict(sorted((s.get('error_counts') or {}).items(), key=lambda kv: (-kv[1], kv[0])))
        inserted, updated = s.get('inserted'), s.get('updated')
        written = s.get('inserted_or_updated')
        if written is None and inserted is not None and updated is not None:
            written = int(inserted) + int(updated)
        rows.append({
            'run_id': run_id,
            'dataset': s.get('dataset'),
            'input': n_in,
            'valid': n_valid,
            'rejected': n_rej,
            'valid_rate': round(n_valid / n_in, 4) if n_in else 1.0,
            'inserted': inserted,
            'updated': updated,
            'unchanged': s.get('unchanged'),
            'inserted_or_updated': written,
            'top_error': next(iter(counts), ''),
            'error_counts': ';'.join(f'{k}={v}' for k, v in counts.items()),
            'invariant_ok': True,
        })
    report = pd.DataFrame(rows, columns=COLUMNS)
    for col in ('inserted', 'updated', 'unchanged', 'inserted_or_updated'):
        report[col] = report[col].astype('Int64')

    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    path = out / f'dq_report_{run_id}.csv'
    report.to_csv(path, index=False)
    history = out / 'dq_history.csv'
    report.to_csv(history, mode='a', index=False, header=not history.exists())
    report.attrs['path'] = str(path)
    return report
