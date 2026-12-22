"""Checkpoint / watermark (Lab 6 bước 7) lưu ở metadata/pipeline_state.json.

Cấu trúc:
{
  "version": 1,
  "resources": {
    "orders": {
      "watermark_updated_at": "2026-07-01T16:59:00+00:00",   # max(updated_at) đã nạp THÀNH CÔNG vào core
      "last_run_id": "...", "last_success_at": "...", "records_last_run": 600
    }, ...
  }
}
Quy tắc:
- Chỉ ghi sau khi transaction upsert đã COMMIT. Run lỗi thì không đụng tới state, lần sau lấy lại từ watermark cũ.
- Watermark chỉ tăng, không lùi (run replay dữ liệu cũ không kéo watermark về sau).
- Ghi ra file tạm rồi os.replace: không bao giờ để lại file JSON ghi dở.
Orchestration đầy đủ (run_id, retry cả run, lịch chạy) hoàn thiện ở Buổi 8.
"""
import json
import os

import pandas as pd

from .config import SETTINGS

STATE_FILE = SETTINGS.metadata_dir / 'pipeline_state.json'


def load_state(path=STATE_FILE) -> dict:
    if not path.exists():
        return {'version': 1, 'resources': {}}
    return json.loads(path.read_text(encoding='utf-8'))


def get_watermark(resource, state=None):
    state = state if state is not None else load_state()
    return state.get('resources', {}).get(resource, {}).get('watermark_updated_at')


def save_state(state, path=STATE_FILE) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix('.json.tmp')
    tmp.write_text(json.dumps(state, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    os.replace(tmp, path)


def advance(state, resource, max_updated_at, run_id, records, finished_at) -> dict:
    """Cập nhật state của một resource; watermark = max(cũ, mới)."""
    entry = state.setdefault('resources', {}).setdefault(resource, {})
    old = entry.get('watermark_updated_at')
    if max_updated_at is not None and pd.notna(max_updated_at):
        new = pd.Timestamp(max_updated_at).tz_convert('UTC')
        if old is None or new > pd.Timestamp(old):
            entry['watermark_updated_at'] = new.isoformat()
    entry.update({'last_run_id': run_id, 'last_success_at': finished_at, 'records_last_run': int(records)})
    return state
