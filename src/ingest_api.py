"""Buổi 6 – ingest REST API -> RAW -> normalize -> upsert CORE -> watermark.

    python -m src.ingest_api                          # full: lấy toàn bộ 5 resource
    python -m src.ingest_api --incremental            # chỉ lấy updated_at > watermark trong metadata/pipeline_state.json
    python -m src.ingest_api --from-raw <run_id>      # nạp lại đúng payload RAW của một run cũ (kiểm tra idempotency)
    python -m src.ingest_api --no-load                # chỉ gọi API và lưu RAW

Thứ tự:
1. Gọi API từng resource (cha trước con), MỖI TRANG lưu ngay nguyên văn vào data/raw/<run_id>/<resource>/page_NNNN.json.
   Lưu xong toàn bộ mới làm bước sau, nên lỗi ở normalize/load vẫn còn RAW để điều tra hoặc nạp lại.
2. Đọc lại từ RAW -> DataFrame -> normalize() của Buổi 5.
3. Upsert 5 bảng trong MỘT transaction: lỗi ở bảng nào thì không bảng nào bị ghi dở.
4. Commit xong mới cập nhật watermark.
"""
from datetime import datetime, timedelta, timezone
from pathlib import Path
import argparse
import hashlib
import json
import sys
import time
import uuid

import pandas as pd
from sqlalchemy import text

from .api_client import ApiError, iter_pages
from .config import SETTINGS
from .extract_files import records_to_frame
from .logger import get_logger
from .transform import normalize, parse_failures

log = get_logger('ingest_api')

# dataset (tên bảng core) -> endpoint API
ENDPOINTS = {
    'customers': 'customers', 'products': 'products', 'orders': 'orders',
    'order_items': 'order-items', 'payments': 'payments',
}


def _now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec='seconds')


def new_run_id() -> str:
    return datetime.now().strftime('%Y%m%dT%H%M%S') + '-' + uuid.uuid4().hex[:6]


# ---------------------------------------------------------------- 1. API -> RAW
def capture_raw(run_dir: Path, datasets, cutoffs: dict, page_size: int) -> dict:
    """Gọi API, lưu từng trang vào RAW. Trả manifest (không chứa API key)."""
    manifest = {'run_id': run_dir.name, 'started_at': _now(), 'api_url': SETTINGS.api_url,
                'page_size': page_size, 'resources': {}}
    for name in datasets:
        endpoint = ENDPOINTS[name]
        folder = run_dir / endpoint
        folder.mkdir(parents=True, exist_ok=True)
        files, records, total = [], 0, None
        for payload, body in iter_pages(endpoint, updated_after=cutoffs.get(name), page_size=page_size):
            path = folder / f"page_{payload['page']:04d}.json"
            path.write_text(body, encoding='utf-8')                    # nguyên văn body API trả về
            files.append({'file': path.relative_to(run_dir).as_posix(),
                          'records': len(payload['data']),
                          'sha256': hashlib.sha256(body.encode('utf-8')).hexdigest()})
            records += len(payload['data'])
            total = payload.get('total')
        if total is not None and records != total:
            raise ApiError(f'{endpoint}: lấy {records} record nhưng API báo total={total}')
        manifest['resources'][name] = {'endpoint': endpoint, 'updated_after': cutoffs.get(name),
                                       'pages': len(files), 'records': records, 'total': total, 'files': files}
        log.info('RAW %s: pages=%d records=%d updated_after=%s -> %s', endpoint, len(files), records,
                 cutoffs.get(name), folder.relative_to(SETTINGS.root).as_posix())
    manifest['finished_at'] = _now()
    (run_dir / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding='utf-8')
    return manifest


def read_raw(run_dir: Path, name: str) -> pd.DataFrame:
    """RAW của một resource -> DataFrame chuỗi (giống đọc file ở Buổi 5)."""
    records = []
    for page in sorted((run_dir / ENDPOINTS[name]).glob('page_*.json')):
        records.extend(json.loads(page.read_text(encoding='utf-8'))['data'])
    return records_to_frame(records)


# ---------------------------------------------------------------- 3. upsert CORE
def core_counts(conn, datasets) -> dict:
    return {name: conn.execute(text(f'SELECT count(*) FROM core.{name}')).scalar_one() for name in datasets}


def load_run(run_dir: Path, datasets) -> tuple:
    from .database import engine                   # import muộn: --no-load không cần database
    from .load_postgres import upsert_dataframe

    frames = {}
    for name in datasets:
        raw = read_raw(run_dir, name)
        clean = normalize(raw)
        failures = parse_failures(raw, clean)
        if failures:
            raise ValueError(f'{name}: giá trị không parse được {failures}; kiểm tra RAW {run_dir.name}')
        frames[name] = clean

    stats = []
    with engine.begin() as conn:                   # một transaction cho cả 5 bảng
        before = core_counts(conn, datasets)
        for name in datasets:
            stats.append(upsert_dataframe(name, frames[name], conn))
        after = core_counts(conn, datasets)
    for s in stats:
        s['core_before'], s['core_after'] = before[s['dataset']], after[s['dataset']]
    return stats, frames


# ---------------------------------------------------------------- main
def run(incremental=False, from_raw=None, load=True, page_size=100, lookback_minutes=0) -> list:
    from .state import advance, get_watermark, load_state, save_state

    SETTINGS.ensure_dirs()
    datasets = list(ENDPOINTS)
    started = time.perf_counter()

    if from_raw:
        run_dir = SETTINGS.raw_dir / from_raw
        if not (run_dir / 'manifest.json').exists():
            raise FileNotFoundError(f'không có RAW của run {from_raw}')
        run_id = f'{new_run_id()}-replay'
        log.info('run %s: replay RAW %s (không gọi API)', run_id, from_raw)
    else:
        run_id = new_run_id()
        run_dir = SETTINGS.raw_dir / run_id
        state = load_state()
        cutoffs = {}
        if incremental:
            for name in datasets:
                wm = get_watermark(name, state)
                if wm:
                    cutoffs[name] = (pd.Timestamp(wm) - timedelta(minutes=lookback_minutes)).isoformat()
        log.info('run %s start: mode=%s page_size=%d', run_id, 'incremental' if incremental else 'full', page_size)
        capture_raw(run_dir, datasets, cutoffs, page_size)

    if not load:
        log.info('run %s: --no-load, dừng sau RAW', run_id)
        return []

    stats, frames = load_run(run_dir, datasets)

    if not from_raw:                               # replay dữ liệu cũ không đẩy watermark
        state = load_state()
        finished = _now()
        for name in datasets:
            col = frames[name]['updated_at'] if len(frames[name]) else pd.Series(dtype='datetime64[ns, UTC]')
            advance(state, name, col.max() if len(col) else None, run_id, len(frames[name]), finished)
        save_state(state)
        log.info('checkpoint saved: %s', (SETTINGS.metadata_dir / 'pipeline_state.json').relative_to(SETTINGS.root).as_posix())

    for s in stats:
        s['run_id'] = run_id
    log.info('run %s done in %.2fs', run_id, time.perf_counter() - started)
    return stats


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description='Ingest mock REST API vào core')
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--incremental', action='store_true', help='chỉ lấy record có updated_at > watermark')
    mode.add_argument('--from-raw', metavar='RUN_ID', help='nạp lại RAW của run cũ, không gọi API')
    parser.add_argument('--no-load', action='store_true', help='chỉ gọi API và lưu RAW')
    parser.add_argument('--page-size', type=int, default=100)
    parser.add_argument('--lookback-minutes', type=int, default=0,
                        help='lùi watermark N phút để bắt record đến muộn (upsert idempotent nên trùng không sao)')
    args = parser.parse_args(argv)
    try:
        stats = run(args.incremental, args.from_raw, not args.no_load, args.page_size, args.lookback_minutes)
    except ApiError as exc:
        log.error('API error: %s', exc)
        return 1
    except FileNotFoundError as exc:
        log.error('missing input: %s', exc)
        return 1
    except ValueError as exc:
        log.error('bad data: %s', exc)
        return 1
    except Exception:
        log.exception('run failed (transaction đã rollback, watermark giữ nguyên)')
        return 1
    if stats:
        cols = ['dataset', 'rows_in', 'inserted', 'updated', 'unchanged', 'core_before', 'core_after']
        print(pd.DataFrame(stats)[cols].to_string(index=False))
    return 0


if __name__ == '__main__':
    sys.exit(main())
