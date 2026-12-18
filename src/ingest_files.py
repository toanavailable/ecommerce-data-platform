"""Buổi 5 – xử lý một batch file: đọc -> profile -> normalize -> ghi STAGING -> log/report.

    python -m src.ingest_files                                    # batch mặc định
    python -m src.ingest_files --input data/incremental/day_2026-07-01

Kết quả:
    data/staging/<dataset>_clean.csv        file đã normalize (không commit)
    reports/session05_profile.csv           profile RAW và STAGING của từng dataset
    logs/pipeline.log                       log có timestamp, level, component
File nguồn chỉ được đọc: hash SHA-256 trước và sau khi chạy phải giống nhau.
Exit code 0 = thành công, 1 = lỗi (đã log kèm ngữ cảnh).
"""
from pathlib import Path
import argparse
import hashlib
import sys
import time
import uuid

import pandas as pd

from .config import SETTINGS
from .extract_files import PRIMARY_KEYS, SUPPORTED, profile, read_folder
from .logger import get_logger
from .transform import normalize, parse_failures

log = get_logger('ingest')
DEFAULT_INPUT = SETTINGS.incremental_dir / 'day_2026-07-01'


def _hash_files(folder: Path) -> dict:
    return {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(folder.iterdir()) if p.suffix.lower() in SUPPORTED}


def run(input_dir: Path = DEFAULT_INPUT) -> pd.DataFrame:
    input_dir = Path(input_dir).resolve()
    SETTINGS.ensure_dirs()
    run_id = time.strftime('%Y%m%dT%H%M%S') + '-' + uuid.uuid4().hex[:6]
    started = time.perf_counter()
    shown = input_dir.relative_to(SETTINGS.root).as_posix() if input_dir.is_relative_to(SETTINGS.root) else input_dir
    log.info('run %s start: input=%s', run_id, shown)
    if not input_dir.is_dir():
        raise FileNotFoundError(f'không tìm thấy thư mục batch: {shown}')

    hashes_before = _hash_files(input_dir)
    datasets = read_folder(input_dir)

    rows = []
    for name, raw in datasets.items():
        key = PRIMARY_KEYS[name]
        raw_profile = profile(raw, key=key)
        clean = normalize(raw)
        clean_profile = profile(clean, key=key)
        failures = parse_failures(raw, clean)

        out_path = SETTINGS.staging_dir / f'{name}_clean.csv'
        clean.to_csv(out_path, index=False, float_format='%.2f', date_format='%Y-%m-%dT%H:%M:%S%z')

        log.info('%s: rows_in=%d rows_out=%d columns=%d missing=%d duplicate_rows=%d duplicate_keys=%d -> %s',
                 name, raw_profile['rows'], clean_profile['rows'], raw_profile['column_count'],
                 raw_profile['missing_total'], raw_profile['duplicate_rows'], raw_profile['duplicate_keys'],
                 out_path.relative_to(SETTINGS.root).as_posix())
        if failures:
            log.warning('%s: parse failures (giá trị thành NaN/NaT) %s', name, failures)
        if clean_profile['missing_total'] != raw_profile['missing_total']:
            log.info('%s: missing sau normalize = %d (null token / parse failure)', name, clean_profile['missing_total'])

        for stage, prof in (('raw', raw_profile), ('staging', clean_profile)):
            rows.append({
                'run_id': run_id, 'dataset': name, 'stage': stage,
                'rows': prof['rows'], 'columns': prof['column_count'],
                'missing_total': prof['missing_total'], 'duplicate_rows': prof['duplicate_rows'],
                'duplicate_keys': prof['duplicate_keys'],
                'parse_failures': sum(failures.values()) if stage == 'staging' else 0,
                'missing_by_column': ';'.join(f'{c}={n}' for c, n in prof['missing'].items() if n) or '-',
            })

    if _hash_files(input_dir) != hashes_before:
        raise RuntimeError('file nguồn bị thay đổi trong lúc chạy')
    log.info('source files unchanged: %d file(s), sha256 khớp trước/sau', len(hashes_before))

    report = pd.DataFrame(rows)
    report_path = SETTINGS.report_dir / 'session05_profile.csv'
    report.to_csv(report_path, index=False)
    log.info('run %s done in %.2fs: %d dataset(s), report=%s', run_id, time.perf_counter() - started,
             len(datasets), report_path.relative_to(SETTINGS.root).as_posix())
    return report


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description='Đọc, profile, normalize một batch file vào data/staging')
    parser.add_argument('--input', type=Path, default=DEFAULT_INPUT, help='thư mục batch (mặc định: %(default)s)')
    args = parser.parse_args(argv)
    try:
        report = run(args.input)
    except FileNotFoundError as exc:
        log.error('missing input: %s', exc)
        return 1
    except ValueError as exc:
        log.error('bad input: %s', exc)
        return 1
    except Exception:
        log.exception('run failed')
        return 1
    with pd.option_context('display.width', 200, 'display.max_columns', 20):
        print(report.drop(columns=['run_id', 'missing_by_column']).to_string(index=False))
    return 0


if __name__ == '__main__':
    sys.exit(main())
